import Foundation
import ScreenCaptureKit
import CoreMedia
import CoreVideo

public protocol ScreenCaptureBroadcasterDelegate: AnyObject
{
    func captureDidFail(error: Error)
}

public final class ScreenCaptureBroadcaster: NSObject, SCStreamOutput, SCStreamDelegate
{
    private var stream: SCStream?
    private let captureQueue = DispatchQueue(label: "com.dexdock.screencapture", qos: .userInteractive)
    private var encoder: VideoToolboxEncoder?
    private var isCapturing = false

    public weak var delegate: ScreenCaptureBroadcasterDelegate?

    public init(encoder: VideoToolboxEncoder?)
    {
        self.encoder = encoder
        super.init()
    }

    public func setEncoder(_ encoder: VideoToolboxEncoder?)
    {
        self.encoder = encoder
    }

    // List available displays (detecting Primary & HDMI dummy plugs)
    public static func getAvailableDisplays() async throws -> [SCDisplay]
    {
        let content = try await SCShareableContent.current
        return content.displays
    }

    public func startCapture(display: SCDisplay) async throws
    {
        stopCapture()

        let filter = SCContentFilter(display: display, excludingWindows: [])

        let config = SCStreamConfiguration()
        config.width = display.width
        config.height = display.height
        config.minimumFrameInterval = CMTime(value: 1, timescale: 60) // 60 FPS target
        // Native NV12 format for direct zero-copy DMA into M4 HEVC encoder
        config.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        config.showsCursor = true
        config.queueDepth = 3

        let scStream = SCStream(filter: filter, configuration: config, delegate: self)
        try scStream.addStreamOutput(self, type: .screen, sampleHandlerQueue: captureQueue)

        try await scStream.startCapture()
        self.stream = scStream
        self.isCapturing = true
    }

    public func stopCapture()
    {
        if let stream = stream
        {
            stream.stopCapture
            { _ in
            }
            self.stream = nil
        }
        self.isCapturing = false
    }

    // SCStreamOutput delegate callback
    public func stream(
        _ stream: SCStream,
        didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
        of type: SCStreamOutputType
    )
    {
        guard type == .screen else
        {
            return
        }

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else
        {
            return
        }

        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let duration = CMSampleBufferGetDuration(sampleBuffer)

        encoder?.encode(pixelBuffer: pixelBuffer, presentationTime: pts, duration: duration)
    }

    // SCStreamDelegate callback
    public func stream(_ stream: SCStream, didStopWithError error: Error)
    {
        print("[ScreenCaptureBroadcaster] Stream stopped with error: \(error)")
        self.isCapturing = false
        delegate?.captureDidFail(error: error)
    }
}

