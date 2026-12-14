import SwiftUI
import ScreenCaptureKit

public struct DexDockConsoleView: View
{
    @ObservedObject var server = DexDockServer.shared

    public init()
    {
    }

    public var body: some View
    {
        VStack(spacing: 20)
        {
            // Header
            headerView

            Divider()

            // Server Master Control & Display Selector
            controlCard

            // Network Configuration
            networkCard

            // Real-Time Telemetry
            telemetryCard

            // Permissions Status
            permissionCard

            Spacer()
        }
        .padding(24)
        .frame(minWidth: 480, minHeight: 620)
        .onAppear
        {
            server.refreshAccessibility()
            server.refreshDisplays()
        }
    }

    // MARK: - Subviews

    private var headerView: some View
    {
        HStack
        {
            VStack(alignment: .leading, spacing: 4)
            {
                HStack(spacing: 8)
                {
                    Text("DexDock")
                        .font(.system(size: 24, weight: .bold))
                    Text("driver console")
                        .font(.system(size: 20, weight: .light))
                        .foregroundColor(.secondary)
                }

                Text("Apple Silicon M4 Media Engine HEVC Broadcaster & KVM")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            statusBadge
        }
    }

    private var statusBadge: some View
    {
        HStack(spacing: 6)
        {
            Circle()
                .fill(server.isRunning ? Color.green : Color.gray)
                .frame(width: 10, height: 10)

            Text(server.isRunning ? "BROADCASTING" : "STOPPED")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundColor(server.isRunning ? .green : .secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(server.isRunning ? Color.green.opacity(0.12) : Color.gray.opacity(0.12))
        )
    }

    private var controlCard: some View
    {
        VStack(alignment: .leading, spacing: 14)
        {
            HStack
            {
                Button(action:
                {
                    server.toggleServer()
                })
                {
                    HStack(spacing: 8)
                    {
                        Image(systemName: server.isRunning ? "stop.fill" : "play.fill")
                        Text(server.isRunning ? "Stop Server" : "Start Server")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .tint(server.isRunning ? .red : .accentColor)
                .controlSize(.large)
            }

            if !server.availableDisplays.isEmpty
            {
                HStack
                {
                    Text("Capture Target:")
                        .font(.subheadline)
                        .foregroundColor(.secondary)

                    Spacer()

                    Picker("", selection: $server.selectedDisplayIndex)
                    {
                        ForEach(server.availableDisplays.indices, id: \.self)
                        { index in
                            let display = server.availableDisplays[index]
                            Text("Display \(index + 1) (\(display.width)x\(display.height))")
                                .tag(index)
                        }
                    }
                    .labelsHidden()
                    .disabled(server.isRunning)
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }

    private var networkCard: some View
    {
        VStack(alignment: .leading, spacing: 10)
        {
            Text("NETWORK ENDPOINTS")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.secondary)

            HStack(spacing: 16)
            {
                VStack(alignment: .leading, spacing: 2)
                {
                    Text("Host IP")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Text(server.localIPAddress)
                        .font(.system(size: 14, weight: .medium, design: .monospaced))
                }

                Spacer()

                VStack(alignment: .leading, spacing: 2)
                {
                    Text("UDP Video (HEVC)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Text(":\(String(server.udpVideoPort))")
                        .font(.system(size: 14, weight: .medium, design: .monospaced))
                }

                Spacer()

                VStack(alignment: .leading, spacing: 2)
                {
                    Text("TCP Input (KVM)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Text(":\(String(server.tcpInputPort))")
                        .font(.system(size: 14, weight: .medium, design: .monospaced))
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }

    private var telemetryCard: some View
    {
        VStack(alignment: .leading, spacing: 10)
        {
            Text("LIVE TELEMETRY")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.secondary)

            HStack(spacing: 16)
            {
                metricItem(
                    title: "CONNECTED CLIENTS",
                    value: "\(server.connectedClientsCount)",
                    symbol: "person.2.fill"
                )

                Divider()

                metricItem(
                    title: "CURRENT FPS",
                    value: String(format: "%.1f", server.currentFPS),
                    symbol: "speedometer"
                )

                Divider()

                metricItem(
                    title: "BANDWIDTH",
                    value: String(format: "%.2f Mbps", server.bandwidthMbps),
                    symbol: "network"
                )
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }

    private func metricItem(title: String, value: String, symbol: String) -> some View
    {
        VStack(alignment: .leading, spacing: 4)
        {
            HStack(spacing: 4)
            {
                Image(systemName: symbol)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.secondary)
            }

            Text(value)
                .font(.system(size: 18, weight: .semibold, design: .monospaced))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var permissionCard: some View
    {
        VStack(alignment: .leading, spacing: 10)
        {
            Text("SYSTEM PERMISSIONS")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.secondary)

            HStack
            {
                Image(systemName: server.isAccessibilityGranted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundColor(server.isAccessibilityGranted ? .green : .yellow)

                VStack(alignment: .leading, spacing: 2)
                {
                    Text("Accessibility (KVM Input Injection)")
                        .font(.subheadline)
                        .fontWeight(.medium)
                    Text(server.isAccessibilityGranted ? "Granted and ready" : "Required to inject mouse and keyboard events")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                if !server.isAccessibilityGranted
                {
                    Button("Grant Access")
                    {
                        server.openAccessibilitySettings()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }
}

