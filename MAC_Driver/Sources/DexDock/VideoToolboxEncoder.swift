import Foundation
import VideoToolbox
import CoreMedia
import CoreVideo
#if canImport(CUDPBroadcaster)
import CUDPBroadcaster
#endif

public protocol VideoEncoderDelegate: AnyObject
{
    func didEncodeFrame(sizeInBytes: Int, isKeyframe: Bool)
}

public final class VideoToolboxEncoder
{
    private var compressionSession: VTCompressionSession?
    private var broadcasterHandle: UDPBroadcasterHandle?
    private var frameCounter: UInt32 = 0
    private let width: Int32
    private let height: Int32
    private let targetBitrate: Int32

    public weak var delegate: VideoEncoderDelegate?

    public init(
        width: Int32 = 1920,
        height: Int32 = 1080,
        bitrate: Int32 = 15_000_000,
        broadcaster: UDPBroadcasterHandle? = nil
    )
    {
        self.width = width
        self.height = height
        self.targetBitrate = bitrate
        self.broadcasterHandle = broadcaster
    }

    public func setBroadcaster(handle: UDPBroadcasterHandle?)
    {
        self.broadcasterHandle = handle
    }

    public func setupSession() -> Bool
    {
        teardownSession()

        // Configure M4 Media Engine hardware accelerated HEVC encoding
        let encoderSpecs: [CFString: Any] =
        [
            kVTVideoEncoderSpecification_EnableHardwareAcceleratedVideoEncoder: kCFBooleanTrue as Any,
            kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder: kCFBooleanTrue as Any
        ]

        var session: VTCompressionSession?
        let status = VTCompressionSessionCreate(
            allocator: kCFAllocatorDefault,
            width: width,
            height: height,
            codecType: kCMVideoCodecType_HEVC,
            encoderSpecification: encoderSpecs as CFDictionary,
            imageBufferAttributes: nil,
            compressedDataAllocator: nil,
            outputCallback:
            { refCon, _, status, flags, sampleBuffer in
                guard let refCon = refCon else
                {
                    return
                }
                let encoder = Unmanaged<VideoToolboxEncoder>.fromOpaque(refCon).takeUnretainedValue()
                encoder.handleEncodedFrame(status: status, flags: flags, sampleBuffer: sampleBuffer)
            },
            refcon: Unmanaged.passUnretained(self).toOpaque(),
            compressionSessionOut: &session
        )

        guard status == noErr, let session = session else
        {
            print("[VideoToolboxEncoder] Failed to create compression session: \(status)")
            return false
        }

        self.compressionSession = session

        // Low-latency real-time properties optimized for Apple Silicon
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_ProfileLevel, value: kVTProfileLevel_HEVC_Main_AutoLevel)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_ExpectedFrameRate, value: 60 as CFNumber)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AverageBitRate, value: targetBitrate as CFNumber)

        let dataLimits: [Int64] = [Int64(Double(targetBitrate) / 8.0 * 1.5), 1]
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_DataRateLimits, value: dataLimits as CFArray)

        // 60-frame GOP = 1 keyframe per second at 60 FPS for rapid remote client recovery
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_MaxKeyFrameInterval, value: 60 as CFNumber)

        // No frame reordering = 0 B-frame latency for interactive KVM
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse)

        let prepareStatus = VTCompressionSessionPrepareToEncodeFrames(session)
        if prepareStatus != noErr
        {
            print("[VideoToolboxEncoder] Warning: PrepareToEncodeFrames returned \(prepareStatus)")
        }

        return true
    }

    public func encode(pixelBuffer: CVPixelBuffer, presentationTime: CMTime, duration: CMTime)
    {
        guard let session = compressionSession else
        {
            return
        }

        let status = VTCompressionSessionEncodeFrame(
            session,
            imageBuffer: pixelBuffer,
            presentationTimeStamp: presentationTime,
            duration: duration,
            frameProperties: nil,
            sourceFrameRefcon: nil,
            infoFlagsOut: nil
        )

        if status != noErr
        {
            print("[VideoToolboxEncoder] Error encoding frame: \(status)")
        }
    }

    public func teardownSession()
    {
        if let session = compressionSession
        {
            VTCompressionSessionInvalidate(session)
            self.compressionSession = nil
        }
    }

    deinit
    {
        teardownSession()
    }

    // Handles encoded CMSampleBuffer and extracts Annex B HEVC NALUs
    private func handleEncodedFrame(status: OSStatus, flags: VTEncodeInfoFlags, sampleBuffer: CMSampleBuffer?)
    {
        guard status == noErr, let sampleBuffer = sampleBuffer else
        {
            return
        }

        // Verify frame sync status
        let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[CFString: Any]]
        let isNotSync = attachments?.first?[kCMSampleAttachmentKey_NotSync] as? Bool ?? false
        let isKeyframe = !isNotSync

        var frameData = Data()
        let startCode: [UInt8] = [0x00, 0x00, 0x00, 0x01]

        // Prepend VPS, SPS, PPS on keyframes for self-contained decoding
        if isKeyframe, let formatDesc = CMSampleBufferGetFormatDescription(sampleBuffer)
        {
            var parameterSetCount: Int = 0
            CMVideoFormatDescriptionGetHEVCParameterSetAtIndex(
                formatDesc,
                parameterSetIndex: 0,
                parameterSetPointerOut: nil,
                parameterSetSizeOut: nil,
                parameterSetCountOut: &parameterSetCount,
                nalUnitHeaderLengthOut: nil
            )

            for index in 0..<parameterSetCount
            {
                var ptr: UnsafePointer<UInt8>?
                var size: Int = 0
                let paramStatus = CMVideoFormatDescriptionGetHEVCParameterSetAtIndex(
                    formatDesc,
                    parameterSetIndex: index,
                    parameterSetPointerOut: &ptr,
                    parameterSetSizeOut: &size,
                    parameterSetCountOut: nil,
                    nalUnitHeaderLengthOut: nil
                )

                if paramStatus == noErr, let ptr = ptr
                {
                    frameData.append(contentsOf: startCode)
                    frameData.append(ptr, count: size)
                }
            }
        }

        // Extract slice NAL units from CMBlockBuffer
        guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else
        {
            return
        }

        var totalLength: Int = 0
        var rawDataPointer: UnsafeMutablePointer<Int8>?
        let blockStatus = CMBlockBufferGetDataPointer(
            blockBuffer,
            atOffset: 0,
            lengthAtOffsetOut: nil,
            totalLengthOut: &totalLength,
            dataPointerOut: &rawDataPointer
        )

        guard blockStatus == noErr, let rawDataPointer = rawDataPointer else
        {
            return
        }

        var offset = 0
        while offset < totalLength - 4
        {
            var naluLen: UInt32 = 0
            memcpy(&naluLen, rawDataPointer.advanced(by: offset), 4)
            naluLen = CFSwapInt32BigToHost(naluLen)
            offset += 4

            if offset + Int(naluLen) <= totalLength
            {
                frameData.append(contentsOf: startCode)
                let uint8Pointer = UnsafeRawPointer(rawDataPointer.advanced(by: offset)).assumingMemoryBound(to: UInt8.self)
                frameData.append(uint8Pointer, count: Int(naluLen))
                offset += Int(naluLen)
            }
            else
            {
                break
            }
        }

        frameCounter &+= 1

        // Send via C++ UDP socket transmitter
        if let handle = broadcasterHandle, !frameData.isEmpty
        {
            frameData.withUnsafeBytes
            { rawBuffer in
                guard let baseAddress = rawBuffer.baseAddress?.assumingMemoryBound(to: UInt8.self) else
                {
                    return
                }
                _ = UDPBroadcaster_SendChunkedFrame(
                    handle,
                    frameCounter,
                    isKeyframe,
                    baseAddress,
                    rawBuffer.count
                )
            }
        }

        delegate?.didEncodeFrame(sizeInBytes: frameData.count, isKeyframe: isKeyframe)
    }
}
