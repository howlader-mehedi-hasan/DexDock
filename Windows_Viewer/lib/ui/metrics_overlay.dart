import 'package:flutter/material.dart';
import '../services/usb_connection_manager.dart';

class MetricsOverlay extends StatelessWidget
{
    final TelemetryData telemetry;
    final USBStatus status;

    const MetricsOverlay(
    {
        super.key,
        required this.telemetry,
        required this.status,
    });

    @override
    Widget build(BuildContext context)
    {
        final isConnected = status == USBStatus.connected;
        final statusColor = isConnected
            ? const Color(0xFF00E676)
            : (status == USBStatus.scanning ? const Color(0xFFFFD600) : const Color(0xFFFF5252));

        return Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.55),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: Colors.white.withOpacity(0.12),
                    width: 1,
                ),
            ),
            child: Row(
                mainAxisSize: MainAxisSize.min,
                children:
                [
                    Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: statusColor,
                            boxShadow:
                            [
                                BoxShadow(
                                    color: statusColor.withOpacity(0.6),
                                    blurRadius: 6,
                                    spreadRadius: 2,
                                ),
                            ],
                        ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                        'FPS: ' + telemetry.fps.toStringAsFixed(1),
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            fontFamily: 'monospace',
                        ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                        'RTT: ' + telemetry.latencyMs.toStringAsFixed(1) + ' ms',
                        style: TextStyle(
                            color: telemetry.latencyMs < 5.0 ? const Color(0xFF00E676) : Colors.orangeAccent,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            fontFamily: 'monospace',
                        ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                        telemetry.bandwidthMbps.toStringAsFixed(1) + ' Mbps',
                        style: const TextStyle(
                            color: Color(0xFFB0BEC5),
                            fontSize: 12,
                            fontFamily: 'monospace',
                        ),
                    ),
                    if (telemetry.packetLossPercent > 0.0) ...[
                        const SizedBox(width: 12),
                        Text(
                            'Loss: ' + telemetry.packetLossPercent.toStringAsFixed(1) + '%',
                            style: const TextStyle(
                                color: Color(0xFFFF5252),
                                fontSize: 12,
                                fontFamily: 'monospace',
                            ),
                        ),
                    ],
                ],
            ),
        );
    }
}

