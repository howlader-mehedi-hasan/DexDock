import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:ffi/ffi.dart';
import '../native/dexdock_bindings.dart';

enum USBStatus
{
    disconnected,
    scanning,
    connected,
    error,
}

class USBConnectionManager extends ChangeNotifier
{
    static final USBConnectionManager instance = USBConnectionManager._internal();

    USBStatus _status = USBStatus.disconnected;
    String _localIP = '';
    String _macIP = '';
    TelemetryData _telemetry = TelemetryData.empty;
    Timer? _pollTimer;

    USBStatus get status => _status;
    String get localIP => _localIP;
    String get macIP => _macIP;
    TelemetryData get telemetry => _telemetry;
    bool get isConnected => _status == USBStatus.connected;

    USBConnectionManager._internal()
    {
    }

    void connectViaUSB(
    {
        String preferredSubnet = '',
        int udpPort = 8554,
        int tcpPort = 5901,
    })
    {
        final bindings = DexDockBindings.instance;
        final subnetPtr = preferredSubnet.toNativeUtf8();
        try
        {
            bindings.startUSB(subnetPtr, udpPort, tcpPort);
        }
        finally
        {
            malloc.free(subnetPtr);
        }

        _status = USBStatus.scanning;
        notifyListeners();

        _pollTimer?.cancel();
        _pollTimer = Timer.periodic(
            const Duration(milliseconds: 250),
            (_)
            {
                _pollNativeStatus();
            },
        );
    }

    void disconnectUSB()
    {
        _pollTimer?.cancel();
        _pollTimer = null;

        DexDockBindings.instance.stopUSB();
        _status = USBStatus.disconnected;
        _localIP = '';
        _macIP = '';
        _telemetry = TelemetryData.empty;
        notifyListeners();
    }

    void _pollNativeStatus()
    {
        final bindings = DexDockBindings.instance;
        final rawState = bindings.getConnectionState();

        USBStatus nextStatus;
        switch (rawState)
        {
            case 1:
                nextStatus = USBStatus.scanning;
                break;
            case 2:
                nextStatus = USBStatus.connected;
                break;
            case 3:
                nextStatus = USBStatus.error;
                break;
            default:
                nextStatus = USBStatus.disconnected;
                break;
        }

        bool stateChanged = false;
        if (nextStatus != _status)
        {
            _status = nextStatus;
            stateChanged = true;
        }

        if (_status == USBStatus.connected || _status == USBStatus.scanning)
        {
            final currentLocal = bindings.getLocalIP();
            final currentMac = bindings.getMacIP();
            if (currentLocal != _localIP || currentMac != _macIP)
            {
                _localIP = currentLocal;
                _macIP = currentMac;
                stateChanged = true;
            }

            _telemetry = bindings.fetchTelemetry();
            stateChanged = true;
        }

        if (stateChanged)
        {
            notifyListeners();
        }
    }

    @override
    void dispose()
    {
        _pollTimer?.cancel();
        super.dispose();
    }
}

