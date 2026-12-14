import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../services/usb_connection_manager.dart';
import '../services/input_controller.dart';
import 'metrics_overlay.dart';

class ViewerScreen extends StatefulWidget
{
    const ViewerScreen(
    {
        super.key,
    });

    @override
    State<ViewerScreen> createState()
    {
        return _ViewerScreenState();
    }
}

class _ViewerScreenState extends State<ViewerScreen> with WindowListener
{
    final USBConnectionManager _usbManager = USBConnectionManager.instance;
    final InputController _inputController = InputController.instance;
    final FocusNode _focusNode = FocusNode();

    bool _isFullscreen = false;
    bool _showControlsOnHover = false;

    @override
    void initState()
    {
        super.initState();
        windowManager.addListener(this);
        _usbManager.addListener(_onUsbStateChanged);
        HardwareKeyboard.instance.addHandler(_handleKeyEvent);
    }

    @override
    void dispose()
    {
        HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
        _usbManager.removeListener(_onUsbStateChanged);
        windowManager.removeListener(this);
        _focusNode.dispose();
        super.dispose();
    }

    void _onUsbStateChanged()
    {
        if (_usbManager.isConnected && !_isFullscreen)
        {
            _enterBorderlessFullscreen();
        }
        else if (!_usbManager.isConnected && _isFullscreen)
        {
            _exitBorderlessFullscreen();
        }
        setState(
        ()
        {
        });
    }

    Future<void> _enterBorderlessFullscreen() async
    {
        await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
        await windowManager.setFullScreen(true);
        setState(
        ()
        {
            _isFullscreen = true;
        });
        _focusNode.requestFocus();
    }

    Future<void> _exitBorderlessFullscreen() async
    {
        await windowManager.setFullScreen(false);
        await windowManager.setTitleBarStyle(TitleBarStyle.normal);
        setState(
        ()
        {
            _isFullscreen = false;
        });
    }

    bool _handleKeyEvent(KeyEvent event)
    {
        if (_usbManager.isConnected)
        {
            // Allow Escape key to toggle out of full-screen if needed
            if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape && HardwareKeyboard.instance.isAltPressed)
            {
                _exitBorderlessFullscreen();
                return true;
            }

            return _inputController.handleKeyEvent(event);
        }
        return false;
    }

    @override
    Widget build(BuildContext context)
    {
        if (_usbManager.isConnected)
        {
            return _buildActiveViewer(context);
        }
        return _buildConnectingDashboard(context);
    }

    Widget _buildActiveViewer(BuildContext context)
    {
        return Focus(
            focusNode: _focusNode,
            autofocus: true,
            child: Scaffold(
                backgroundColor: Colors.black,
                body: LayoutBuilder(
                    builder: (context, constraints)
                    {
                        final viewportSize = Size(constraints.maxWidth, constraints.maxHeight);

                        return MouseRegion(
                            cursor: SystemMouseCursors.none,
                            onHover: (event)
                            {
                                _inputController.handlePointerHover(event, viewportSize);
                            },
                            child: Listener(
                                onPointerDown: (event)
                                {
                                    _inputController.handlePointerDown(event, viewportSize);
                                },
                                onPointerMove: (event)
                                {
                                    _inputController.handlePointerMove(event, viewportSize);
                                },
                                onPointerUp: (event)
                                {
                                    _inputController.handlePointerUp(event, viewportSize);
                                },
                                onPointerSignal: (event)
                                {
                                    if (event is PointerScrollEvent)
                                    {
                                        _inputController.handlePointerScroll(event, viewportSize);
                                    }
                                },
                                child: Stack(
                                    children:
                                    [
                                        // Video stream viewport (ThinkPad X390 1920x1080 display surface)
                                        Positioned.fill(
                                            child: Container(
                                                color: Colors.black,
                                                child: Center(
                                                    child: AspectRatio(
                                                        aspectRatio: 16 / 9,
                                                        child: Container(
                                                            color: const Color(0xFF11141A),
                                                            child: const Center(
                                                                child: Text(
                                                                    'DexDock Video Surface Active (60 FPS)',
                                                                    style: TextStyle(
                                                                        color: Colors.white24,
                                                                        fontSize: 14,
                                                                        fontFamily: 'monospace',
                                                                    ),
                                                                ),
                                                            ),
                                                        ),
                                                    ),
                                                ),
                                            ),
                                        ),

                                        // Transparent HUD metrics overlay in the top-right corner
                                        Positioned(
                                            top: 16,
                                            right: 16,
                                            child: MouseRegion(
                                                onEnter: (_) => setState(
                                                ()
                                                {
                                                    _showControlsOnHover = true;
                                                }),
                                                onExit: (_) => setState(
                                                ()
                                                {
                                                    _showControlsOnHover = false;
                                                }),
                                                child: Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children:
                                                    [
                                                        MetricsOverlay(
                                                            telemetry: _usbManager.telemetry,
                                                            status: _usbManager.status,
                                                        ),
                                                        if (_showControlsOnHover) ...[
                                                            const SizedBox(width: 8),
                                                            IconButton(
                                                                icon: const Icon(Icons.fullscreen_exit, color: Colors.white70),
                                                                tooltip: 'Exit Fullscreen',
                                                                onPressed: _exitBorderlessFullscreen,
                                                            ),
                                                            IconButton(
                                                                icon: const Icon(Icons.power_settings_new, color: Colors.redAccent),
                                                                tooltip: 'Disconnect USB',
                                                                onPressed: ()
                                                                {
                                                                    _usbManager.disconnectUSB();
                                                                },
                                                            ),
                                                        ],
                                                    ],
                                                ),
                                            ),
                                        ),
                                    ],
                                ),
                            ),
                        );
                    },
                ),
            ),
        );
    }

    Widget _buildConnectingDashboard(BuildContext context)
    {
        final status = _usbManager.status;
        final isScanning = status == USBStatus.scanning;

        return Scaffold(
            backgroundColor: const Color(0xFF0F1117),
            body: Center(
                child: Container(
                    width: 520,
                    padding: const EdgeInsets.all(32),
                    decoration: BoxDecoration(
                        color: const Color(0xFF161922),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                            color: Colors.white.withOpacity(0.08),
                            width: 1,
                        ),
                        boxShadow:
                        [
                            BoxShadow(
                                color: Colors.black.withOpacity(0.4),
                                blurRadius: 24,
                                offset: const Offset(0, 8),
                            ),
                        ],
                    ),
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children:
                        [
                            // App Branding & Title
                            Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children:
                                [
                                    Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                            color: const Color(0xFF2979FF).withOpacity(0.15),
                                            borderRadius: BorderRadius.circular(12),
                                        ),
                                        child: const Icon(
                                            Icons.usb,
                                            color: Color(0xFF2979FF),
                                            size: 28,
                                        ),
                                    ),
                                    const SizedBox(width: 14),
                                    const Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children:
                                        [
                                            Text(
                                                'DexDock Viewer',
                                                style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 22,
                                                    fontWeight: FontWeight.bold,
                                                    letterSpacing: 0.5,
                                                ),
                                            ),
                                            Text(
                                                'Windows Client - ThinkPad X390',
                                                style: TextStyle(
                                                    color: Color(0xFF90A4AE),
                                                    fontSize: 12,
                                                ),
                                            ),
                                        ],
                                    ),
                                ],
                            ),

                            const SizedBox(height: 32),

                            // Visual USB Status Indicator
                            _buildStatusBadge(status),

                            const SizedBox(height: 20),

                            // IP Discovery Details
                            if (_usbManager.localIP.isNotEmpty || _usbManager.macIP.isNotEmpty) ...[
                                Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                    decoration: BoxDecoration(
                                        color: Colors.black.withOpacity(0.25),
                                        borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children:
                                        [
                                            Text(
                                                'Local USB IP: ' + (_usbManager.localIP.isEmpty ? 'Scanning...' : _usbManager.localIP),
                                                style: const TextStyle(
                                                    color: Color(0xFFB0BEC5),
                                                    fontSize: 12,
                                                    fontFamily: 'monospace',
                                                ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                                'Mac Mini IP: ' + (_usbManager.macIP.isEmpty ? 'Awaiting Broadcast...' : _usbManager.macIP),
                                                style: const TextStyle(
                                                    color: Color(0xFF00E676),
                                                    fontSize: 12,
                                                    fontFamily: 'monospace',
                                                    fontWeight: FontWeight.w600,
                                                ),
                                            ),
                                        ],
                                    ),
                                ),
                                const SizedBox(height: 24),
                            ],

                            // Primary Action: Connect via USB Button
                            SizedBox(
                                width: double.infinity,
                                height: 48,
                                child: ElevatedButton.icon(
                                    onPressed: isScanning
                                        ? () => _usbManager.disconnectUSB()
                                        : () => _usbManager.connectViaUSB(),
                                    style: ElevatedButton.styleFrom(
                                        backgroundColor: isScanning
                                            ? const Color(0xFF37474F)
                                            : const Color(0xFF2979FF),
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(10),
                                        ),
                                        elevation: 2,
                                    ),
                                    icon: isScanning
                                        ? const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                valueColor: AlwaysStoppedAnimation<Color>(Colors.white70),
                                            ),
                                        )
                                        : const Icon(Icons.cable, size: 20),
                                    label: Text(
                                        isScanning ? 'Cancel USB Scan' : 'Connect via USB',
                                        style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                        ),
                                    ),
                                ),
                            ),
                        ],
                    ),
                ),
            ),
        );
    }

    Widget _buildStatusBadge(USBStatus status)
    {
        Color badgeColor;
        String label;
        IconData icon;

        switch (status)
        {
            case USBStatus.connected:
                badgeColor = const Color(0xFF00E676);
                label = 'USB Cable Connected';
                icon = Icons.check_circle_outline;
                break;
            case USBStatus.scanning:
                badgeColor = const Color(0xFFFFD600);
                label = 'Scanning USB Interface...';
                icon = Icons.search;
                break;
            case USBStatus.error:
                badgeColor = const Color(0xFFFF5252);
                label = 'USB Connection Error';
                icon = Icons.error_outline;
                break;
            case USBStatus.disconnected:
            default:
                badgeColor = const Color(0xFF78909C);
                label = 'USB Data Cable Disconnected';
                icon = Icons.link_off;
                break;
        }

        return Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
                color: badgeColor.withOpacity(0.12),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: badgeColor.withOpacity(0.4)),
            ),
            child: Row(
                mainAxisSize: MainAxisSize.min,
                children:
                [
                    Icon(icon, size: 16, color: badgeColor),
                    const SizedBox(width: 8),
                    Text(
                        label,
                        style: TextStyle(
                            color: badgeColor,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                        ),
                    ),
                ],
            ),
        );
    }
}

