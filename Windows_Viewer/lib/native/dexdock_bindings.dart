import 'dart:ffi';
import 'dart:io';
import 'package:ffi/ffi.dart';

// Native Telemetry Struct
final class NativeTelemetry extends Struct
{
    @Double()
    external double currentFPS;

    @Double()
    external double latencyMs;

    @Double()
    external double bandwidthMbps;

    @Double()
    external double packetLossPercent;

    @Uint32()
    external int frameWidth;

    @Uint32()
    external int frameHeight;

    @Uint32()
    external int totalFramesReceived;

    @Uint32()
    external int droppedFramesCount;
}

// Native Calibration Struct
final class NativeCalibration extends Struct
{
    @Float()
    external double scaleX;

    @Float()
    external double scaleY;

    @Float()
    external double offsetX;

    @Float()
    external double offsetY;
}

// Dart Models
class TelemetryData
{
    final double fps;
    final double latencyMs;
    final double bandwidthMbps;
    final double packetLossPercent;
    final int width;
    final int height;
    final int totalFrames;
    final int droppedFrames;

    const TelemetryData(
    {
        required this.fps,
        required this.latencyMs,
        required this.bandwidthMbps,
        required this.packetLossPercent,
        required this.width,
        required this.height,
        required this.totalFrames,
        required this.droppedFrames,
    });

    static const TelemetryData empty = TelemetryData(
        fps: 0.0,
        latencyMs: 0.0,
        bandwidthMbps: 0.0,
        packetLossPercent: 0.0,
        width: 1920,
        height: 1080,
        totalFrames: 0,
        droppedFrames: 0,
    );
}

class CalibrationData
{
    final double scaleX;
    final double scaleY;
    final double offsetX;
    final double offsetY;

    const CalibrationData(
    {
        this.scaleX = 1.0,
        this.scaleY = 1.0,
        this.offsetX = 0.0,
        this.offsetY = 0.0,
    });
}

// FFI Typedefs
typedef _c_init = Bool Function();
typedef _dart_init = bool Function();

typedef _c_shutdown = Void Function();
typedef _dart_shutdown = void Function();

typedef _c_start_usb = Bool Function(Pointer<Utf8>, Uint16, Uint16);
typedef _dart_start_usb = bool Function(Pointer<Utf8>, int, int);

typedef _c_stop_usb = Void Function();
typedef _dart_stop_usb = void Function();

typedef _c_get_state = Int32 Function();
typedef _dart_get_state = int Function();

typedef _c_get_ip = Void Function(Pointer<Utf8>, Uint32);
typedef _dart_get_ip = void Function(Pointer<Utf8>, int);

typedef _c_get_telemetry = Void Function(Pointer<NativeTelemetry>);
typedef _dart_get_telemetry = void Function(Pointer<NativeTelemetry>);

typedef _c_send_input = Bool Function(Pointer<Utf8>);
typedef _dart_send_input = bool Function(Pointer<Utf8>);

typedef _c_set_calibration = Void Function(Float, Float, Float, Float);
typedef _dart_set_calibration = void Function(double, double, double, double);

typedef _c_get_calibration = Void Function(Pointer<NativeCalibration>);
typedef _dart_get_calibration = void Function(Pointer<NativeCalibration>);

typedef _c_is_new_frame = Bool Function();
typedef _dart_is_new_frame = bool Function();

typedef _c_copy_frame = Bool Function(Pointer<Uint8>, Uint32, Pointer<Uint32>, Pointer<Uint32>);
typedef _dart_copy_frame = bool Function(Pointer<Uint8>, int, Pointer<Uint32>, Pointer<Uint32>);

class DexDockBindings
{
    static DexDockBindings? _instance;
    late final DynamicLibrary _lib;

    late final _dart_init init;
    late final _dart_shutdown shutdown;
    late final _dart_start_usb startUSB;
    late final _dart_stop_usb stopUSB;
    late final _dart_get_state getConnectionState;
    late final _dart_get_ip getDetectedUSBIP;
    late final _dart_get_ip getDetectedMacIP;
    late final _dart_get_telemetry getTelemetryNative;
    late final _dart_send_input sendInputCommand;
    late final _dart_set_calibration setCalibration;
    late final _dart_get_calibration getCalibration;
    late final _dart_is_new_frame isNewFrameAvailable;
    late final _dart_copy_frame copyLatestFrame;

    static DexDockBindings get instance
    {
        _instance ??= DexDockBindings._internal();
        return _instance!;
    }

    DexDockBindings._internal()
    {
        if (Platform.isWindows)
        {
            _lib = DynamicLibrary.open('dexdock_native.dll');
        }
        else
        {
            // Fallback for development / mock environments
            try
            {
                _lib = DynamicLibrary.process();
            }
            catch (_)
            {
                _lib = DynamicLibrary.executable();
            }
        }

        init = _lib.lookupFunction<_c_init, _dart_init>('DexDock_Init');
        shutdown = _lib.lookupFunction<_c_shutdown, _dart_shutdown>('DexDock_Shutdown');
        startUSB = _lib.lookupFunction<_c_start_usb, _dart_start_usb>('DexDock_StartUSB');
        stopUSB = _lib.lookupFunction<_c_stop_usb, _dart_stop_usb>('DexDock_StopUSB');
        getConnectionState = _lib.lookupFunction<_c_get_state, _dart_get_state>('DexDock_GetConnectionState');
        getDetectedUSBIP = _lib.lookupFunction<_c_get_ip, _dart_get_ip>('DexDock_GetDetectedUSBIP');
        getDetectedMacIP = _lib.lookupFunction<_c_get_ip, _dart_get_ip>('DexDock_GetDetectedMacIP');
        getTelemetryNative = _lib.lookupFunction<_c_get_telemetry, _dart_get_telemetry>('DexDock_GetTelemetry');
        sendInputCommand = _lib.lookupFunction<_c_send_input, _dart_send_input>('DexDock_SendInputCommand');
        setCalibration = _lib.lookupFunction<_c_set_calibration, _dart_set_calibration>('DexDock_SetCalibration');
        getCalibration = _lib.lookupFunction<_c_get_calibration, _dart_get_calibration>('DexDock_GetCalibration');
        isNewFrameAvailable = _lib.lookupFunction<_c_is_new_frame, _dart_is_new_frame>('DexDock_IsNewFrameAvailable');
        copyLatestFrame = _lib.lookupFunction<_c_copy_frame, _dart_copy_frame>('DexDock_CopyLatestFrame');

        init();
    }

    bool sendCommand(String command)
    {
        final nativeString = command.toNativeUtf8();
        try
        {
            return sendInputCommand(nativeString);
        }
        finally
        {
            malloc.free(nativeString);
        }
    }

    String getLocalIP()
    {
        final buffer = malloc<Uint8>(64);
        try
        {
            getDetectedUSBIP(buffer.cast<Utf8>(), 64);
            return buffer.cast<Utf8>().toDartString();
        }
        finally
        {
            malloc.free(buffer);
        }
    }

    String getMacIP()
    {
        final buffer = malloc<Uint8>(64);
        try
        {
            getDetectedMacIP(buffer.cast<Utf8>(), 64);
            return buffer.cast<Utf8>().toDartString();
        }
        finally
        {
            malloc.free(buffer);
        }
    }

    TelemetryData fetchTelemetry()
    {
        final nativeTel = malloc<NativeTelemetry>();
        try
        {
            getTelemetryNative(nativeTel);
            return TelemetryData(
                fps: nativeTel.ref.currentFPS,
                latencyMs: nativeTel.ref.latencyMs,
                bandwidthMbps: nativeTel.ref.bandwidthMbps,
                packetLossPercent: nativeTel.ref.packetLossPercent,
                width: nativeTel.ref.frameWidth,
                height: nativeTel.ref.frameHeight,
                totalFrames: nativeTel.ref.totalFramesReceived,
                droppedFrames: nativeTel.ref.droppedFramesCount,
            );
        }
        finally
        {
            malloc.free(nativeTel);
        }
    }
}

