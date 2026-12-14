import Foundation
import ScreenCaptureKit
import CoreGraphics
#if canImport(CUDPBroadcaster)
import CUDPBroadcaster
#endif

@MainActor
public final class DexDockServer: ObservableObject, VideoEncoderDelegate, TCPInputServerDelegate, ScreenCaptureBroadcasterDelegate
{
    public static let shared = DexDockServer()

    @Published public private(set) var isRunning: Bool = false
    @Published public private(set) var localIPAddress: String = "127.0.0.1"
    @Published public private(set) var udpVideoPort: UInt16 = 8554
    @Published public private(set) var tcpInputPort: UInt16 = 5901
    @Published public private(set) var connectedClientsCount: Int = 0
    @Published public private(set) var currentFPS: Double = 0.0
    @Published public private(set) var bandwidthMbps: Double = 0.0
    @Published public private(set) var isAccessibilityGranted: Bool = false
    @Published public private(set) var availableDisplays: [SCDisplay] = []
    @Published public var selectedDisplayIndex: Int = 0

    private var broadcasterHandle: UDPBroadcasterHandle?
    private var videoEncoder: VideoToolboxEncoder?
    private var captureBroadcaster: ScreenCaptureBroadcaster?
    private var tcpInputServer: TCPInputServer?

    // Telemetry accumulators
    private var frameCountAcc: Int = 0
    private var bytesCountAcc: Int = 0
    private var telemetryTimer: Timer?

    public init()
    {
        self.localIPAddress = DexDockServer.resolveLocalIP()
        self.isAccessibilityGranted = InputInjector.checkAccessibilityPermissions()
        refreshDisplays()
    }

    public func refreshAccessibility()
    {
        self.isAccessibilityGranted = InputInjector.checkAccessibilityPermissions()
    }

    public func requestAccessibility()
    {
        InputInjector.requestAccessibilityPermissions()
        self.refreshAccessibility()
    }

    public func openAccessibilitySettings()
    {
        InputInjector.openAccessibilitySettings()
    }

    public func refreshDisplays()
    {
        Task
        { @MainActor in
            do
            {
                let displays = try await ScreenCaptureBroadcaster.getAvailableDisplays()
                self.availableDisplays = displays
                if self.selectedDisplayIndex >= displays.count
                {
                    self.selectedDisplayIndex = 0
                }
            }
            catch
            {
                print("[DexDockServer] Failed to query displays: \(error)")
            }
        }
    }

    public func toggleServer()
    {
        if isRunning
        {
            stopServer()
        }
        else
        {
            startServer()
        }
    }

    public func startServer()
    {
        guard !isRunning else
        {
            return
        }

        refreshAccessibility()
        localIPAddress = DexDockServer.resolveLocalIP()

        // 1. Initialize C++ UDP Broadcaster
        let handle = UDPBroadcaster_Create()
        self.broadcasterHandle = handle

        // Broadcast to 255.255.255.255 or local subnet
        let broadcastTarget = "255.255.255.255"
        guard UDPBroadcaster_Start(handle, broadcastTarget, udpVideoPort) else
        {
            print("[DexDockServer] Failed to bind UDP broadcast socket on port \(udpVideoPort)")
            stopServer()
            return
        }

        // 2. Determine target display
        let targetDisplay = availableDisplays.indices.contains(selectedDisplayIndex)
            ? availableDisplays[selectedDisplayIndex]
            : nil

        let width = targetDisplay.map
        {
            Int32($0.width)
        } ?? 1920

        let height = targetDisplay.map
        {
            Int32($0.height)
        } ?? 1080

        if let display = targetDisplay
        {
            InputInjector.shared.setTargetDisplay(displayID: display.displayID)
        }

        // 3. Initialize M4 Hardware HEVC Encoder
        let encoder = VideoToolboxEncoder(
            width: width,
            height: height,
            bitrate: 15_000_000,
            broadcaster: handle
        )
        encoder.delegate = self
        guard encoder.setupSession() else
        {
            print("[DexDockServer] Failed to initialize hardware HEVC encoder")
            stopServer()
            return
        }
        self.videoEncoder = encoder

        // 4. Start ScreenCaptureKit Broadcaster
        let capture = ScreenCaptureBroadcaster(encoder: encoder)
        capture.delegate = self
        self.captureBroadcaster = capture

        if let display = targetDisplay
        {
            Task
            { @MainActor in
                do
                {
                    try await capture.startCapture(display: display)
                }
                catch
                {
                    print("[DexDockServer] Screen capture failed to start: \(error)")
                    self.stopServer()
                }
            }
        }

        // 5. Start TCP KVM Input Listener
        let tcpServer = TCPInputServer(port: tcpInputPort, inputInjector: .shared)
        tcpServer.delegate = self
        do
        {
            try tcpServer.start()
            self.tcpInputServer = tcpServer
        }
        catch
        {
            print("[DexDockServer] Failed to start TCP input listener: \(error)")
        }

        // 6. Start telemetry reporting timer (1Hz)
        startTelemetryTimer()
        self.isRunning = true
    }

    public func stopServer()
    {
        stopTelemetryTimer()

        captureBroadcaster?.stopCapture()
        captureBroadcaster = nil

        videoEncoder?.teardownSession()
        videoEncoder = nil

        if let handle = broadcasterHandle
        {
            UDPBroadcaster_Stop(handle)
            UDPBroadcaster_Destroy(handle)
            self.broadcasterHandle = nil
        }

        tcpInputServer?.stop()
        tcpInputServer = nil

        self.isRunning = false
        self.currentFPS = 0.0
        self.bandwidthMbps = 0.0
        self.connectedClientsCount = 0
    }

    // VideoEncoderDelegate
    nonisolated public func didEncodeFrame(sizeInBytes: Int, isKeyframe: Bool)
    {
        Task
        { @MainActor in
            self.frameCountAcc += 1
            self.bytesCountAcc += sizeInBytes
        }
    }

    // TCPInputServerDelegate
    nonisolated public func clientCountChanged(count: Int)
    {
        Task
        { @MainActor in
            self.connectedClientsCount = count
        }
    }

    // ScreenCaptureBroadcasterDelegate
    nonisolated public func captureDidFail(error: Error)
    {
        Task
        { @MainActor in
            self.stopServer()
        }
    }

    private func startTelemetryTimer()
    {
        frameCountAcc = 0
        bytesCountAcc = 0
        telemetryTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true)
        { [weak self] _ in
            guard let self = self else
            {
                return
            }
            Task
            { @MainActor in
                self.currentFPS = Double(self.frameCountAcc)
                self.bandwidthMbps = (Double(self.bytesCountAcc) * 8.0) / 1_000_000.0
                self.frameCountAcc = 0
                self.bytesCountAcc = 0
                self.refreshAccessibility()
            }
        }
    }

    private func stopTelemetryTimer()
    {
        telemetryTimer?.invalidate()
        telemetryTimer = nil
    }

    // Resolves primary local IPv4 address using standard POSIX getifaddrs
    private static func resolveLocalIP() -> String
    {
        var address = "127.0.0.1"
        var ifaddr: UnsafeMutablePointer<ifaddrs>?

        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else
        {
            return address
        }
        defer
        {
            freeifaddrs(ifaddr)
        }

        for ptr in sequence(first: firstAddr, next:
        {
            $0.pointee.ifa_next
        })
        {
            let interface = ptr.pointee
            let addrFamily = interface.ifa_addr.pointee.sa_family

            if addrFamily == UInt8(AF_INET)
            {
                let name = String(cString: interface.ifa_name)
                let flags = Int32(interface.ifa_flags)

                if (flags & IFF_UP) != 0 && (flags & IFF_LOOPBACK) == 0
                {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    getnameinfo(
                        interface.ifa_addr,
                        socklen_t(interface.ifa_addr.pointee.sa_len),
                        &hostname,
                        socklen_t(hostname.count),
                        nil,
                        0,
                        NI_NUMERICHOST
                    )
                    address = String(cString: hostname)
                    if name == "en0"
                    {
                        break
                    }
                }
            }
        }
        return address
    }
}
