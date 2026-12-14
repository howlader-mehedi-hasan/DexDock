import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import '../native/dexdock_bindings.dart';

class TouchCalibrationKnobs
{
    double gainX;
    double gainY;
    double offsetX;
    double offsetY;

    TouchCalibrationKnobs(
    {
        this.gainX = 1.0,
        this.gainY = 1.0,
        this.offsetX = 0.0,
        this.offsetY = 0.0,
    });
}

class InputController
{
    static final InputController instance = InputController._internal();

    final TouchCalibrationKnobs calibration = TouchCalibrationKnobs();
    double macScreenWidth = 1920.0;
    double macScreenHeight = 1080.0;

    // Track active modifier keys
    bool _isCmdDown = false;
    bool _isShiftDown = false;
    bool _isOptDown = false;
    bool _isCtrlDown = false;

    InputController._internal()
    {
    }

    // Translates X390 local touch/pointer coordinates to Mac screen coordinates
    Offset translateCoordinates(
        Offset localPos,
        Size viewportSize,
    )
    {
        if (viewportSize.width <= 0 || viewportSize.height <= 0)
        {
            return Offset.zero;
        }

        // 1. Calculate normalized unit coordinates [0.0, 1.0]
        double normX = localPos.dx / viewportSize.width;
        double normY = localPos.dy / viewportSize.height;

        // 2. Apply ThinkPad X390 hardware calibration knobs
        double calibX = (normX - calibration.offsetX) * calibration.gainX;
        double calibY = (normY - calibration.offsetY) * calibration.gainY;

        // 3. Clamp to display viewport bounds
        double clampedX = calibX.clamp(0.0, 1.0);
        double clampedY = calibY.clamp(0.0, 1.0);

        return Offset(clampedX, clampedY);
    }

    void handlePointerHover(
        PointerHoverEvent event,
        Size viewportSize,
    )
    {
        final norm = translateCoordinates(event.localPosition, viewportSize);
        final cmd = 'MOVE ' + norm.dx.toStringAsFixed(4) + ' ' + norm.dy.toStringAsFixed(4);
        DexDockBindings.instance.sendCommand(cmd);
    }

    void handlePointerMove(
        PointerMoveEvent event,
        Size viewportSize,
    )
    {
        final norm = translateCoordinates(event.localPosition, viewportSize);
        final cmd = 'MOVE ' + norm.dx.toStringAsFixed(4) + ' ' + norm.dy.toStringAsFixed(4);
        DexDockBindings.instance.sendCommand(cmd);
    }

    void handlePointerDown(
        PointerDownEvent event,
        Size viewportSize,
    )
    {
        final norm = translateCoordinates(event.localPosition, viewportSize);
        String button = 'LEFT';

        if (event.buttons & kSecondaryMouseButton != 0 || event.kind == PointerDeviceKind.stylus && (event.buttons & kSecondaryMouseButton != 0))
        {
            button = 'RIGHT';
        }
        else if (event.buttons & kMiddleMouseButton != 0)
        {
            button = 'MIDDLE';
        }

        final cmd = 'CLICK ' + button + ' DOWN ' + norm.dx.toStringAsFixed(4) + ' ' + norm.dy.toStringAsFixed(4);
        DexDockBindings.instance.sendCommand(cmd);
    }

    void handlePointerUp(
        PointerUpEvent event,
        Size viewportSize,
    )
    {
        final norm = translateCoordinates(event.localPosition, viewportSize);
        String button = 'LEFT';

        if (event.kind == PointerDeviceKind.stylus && (event.buttons & kSecondaryMouseButton != 0))
        {
            button = 'RIGHT';
        }

        final cmd = 'CLICK ' + button + ' UP ' + norm.dx.toStringAsFixed(4) + ' ' + norm.dy.toStringAsFixed(4);
        DexDockBindings.instance.sendCommand(cmd);
    }

    void handlePointerScroll(
        PointerScrollEvent event,
        Size viewportSize,
    )
    {
        int dx = event.scrollDelta.dx.toInt();
        int dy = event.scrollDelta.dy.toInt();
        final cmd = 'SCROLL ' + dx.toString() + ' ' + dy.toString();
        DexDockBindings.instance.sendCommand(cmd);
    }

    // Raw keyboard interceptor translating Windows keys to macOS keys
    bool handleKeyEvent(KeyEvent event)
    {
        final isDown = event is KeyDownEvent || event is KeyRepeatEvent;
        final key = event.logicalKey;

        // Update modifiers
        if (key == LogicalKeyboardKey.metaLeft || key == LogicalKeyboardKey.metaRight)
        {
            _isCmdDown = isDown;
        }
        else if (key == LogicalKeyboardKey.shiftLeft || key == LogicalKeyboardKey.shiftRight)
        {
            _isShiftDown = isDown;
        }
        else if (key == LogicalKeyboardKey.altLeft || key == LogicalKeyboardKey.altRight)
        {
            _isOptDown = isDown;
        }
        else if (key == LogicalKeyboardKey.controlLeft || key == LogicalKeyboardKey.controlRight)
        {
            _isCtrlDown = isDown;
        }

        final macKeyCode = mapToMacCGKeyCode(key);
        if (macKeyCode == null)
        {
            return false;
        }

        List<String> mods = [];
        if (_isCmdDown)
        {
            mods.add('CMD');
        }
        if (_isShiftDown)
        {
            mods.add('SHIFT');
        }
        if (_isOptDown)
        {
            mods.add('OPT');
        }
        if (_isCtrlDown)
        {
            mods.add('CTRL');
        }

        String modString = mods.join(',');
        String cmd = 'KEY ' + (isDown ? 'DOWN' : 'UP') + ' ' + macKeyCode.toString();
        if (modString.isNotEmpty)
        {
            cmd = cmd + ' ' + modString;
        }

        DexDockBindings.instance.sendCommand(cmd);
        return true;
    }

    // Mapping Windows LogicalKeyboardKey to macOS Carbon CGKeyCode
    static int? mapToMacCGKeyCode(LogicalKeyboardKey key)
    {
        // Windows Key (Meta) -> Mac Command
        if (key == LogicalKeyboardKey.metaLeft || key == LogicalKeyboardKey.metaRight)
        {
            return 55;
        }
        // Control -> Mac Control
        if (key == LogicalKeyboardKey.controlLeft || key == LogicalKeyboardKey.controlRight)
        {
            return 59;
        }
        // Alt -> Mac Option
        if (key == LogicalKeyboardKey.altLeft || key == LogicalKeyboardKey.altRight)
        {
            return 58;
        }
        // Shift -> Mac Shift
        if (key == LogicalKeyboardKey.shiftLeft || key == LogicalKeyboardKey.shiftRight)
        {
            return 56;
        }

        // Special system keys
        if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter)
        {
            return 36;
        }
        if (key == LogicalKeyboardKey.tab)
        {
            return 48;
        }
        if (key == LogicalKeyboardKey.space)
        {
            return 49;
        }
        if (key == LogicalKeyboardKey.backspace)
        {
            return 51;
        }
        if (key == LogicalKeyboardKey.escape)
        {
            return 53;
        }
        if (key == LogicalKeyboardKey.capsLock)
        {
            return 57;
        }

        // Arrow keys
        if (key == LogicalKeyboardKey.arrowLeft)
        {
            return 123;
        }
        if (key == LogicalKeyboardKey.arrowRight)
        {
            return 124;
        }
        if (key == LogicalKeyboardKey.arrowDown)
        {
            return 125;
        }
        if (key == LogicalKeyboardKey.arrowUp)
        {
            return 126;
        }

        // Alphabet
        if (key == LogicalKeyboardKey.keyA)
        {
            return 0;
        }
        if (key == LogicalKeyboardKey.keyS)
        {
            return 1;
        }
        if (key == LogicalKeyboardKey.keyD)
        {
            return 2;
        }
        if (key == LogicalKeyboardKey.keyF)
        {
            return 3;
        }
        if (key == LogicalKeyboardKey.keyH)
        {
            return 4;
        }
        if (key == LogicalKeyboardKey.keyG)
        {
            return 5;
        }
        if (key == LogicalKeyboardKey.keyZ)
        {
            return 6;
        }
        if (key == LogicalKeyboardKey.keyX)
        {
            return 7;
        }
        if (key == LogicalKeyboardKey.keyC)
        {
            return 8;
        }
        if (key == LogicalKeyboardKey.keyV)
        {
            return 9;
        }
        if (key == LogicalKeyboardKey.keyB)
        {
            return 11;
        }
        if (key == LogicalKeyboardKey.keyQ)
        {
            return 12;
        }
        if (key == LogicalKeyboardKey.keyW)
        {
            return 13;
        }
        if (key == LogicalKeyboardKey.keyE)
        {
            return 14;
        }
        if (key == LogicalKeyboardKey.keyR)
        {
            return 15;
        }
        if (key == LogicalKeyboardKey.keyY)
        {
            return 16;
        }
        if (key == LogicalKeyboardKey.keyT)
        {
            return 17;
        }
        if (key == LogicalKeyboardKey.keyO)
        {
            return 31;
        }
        if (key == LogicalKeyboardKey.keyU)
        {
            return 32;
        }
        if (key == LogicalKeyboardKey.keyI)
        {
            return 34;
        }
        if (key == LogicalKeyboardKey.keyP)
        {
            return 35;
        }
        if (key == LogicalKeyboardKey.keyL)
        {
            return 37;
        }
        if (key == LogicalKeyboardKey.keyJ)
        {
            return 38;
        }
        if (key == LogicalKeyboardKey.keyK)
        {
            return 40;
        }
        if (key == LogicalKeyboardKey.keyN)
        {
            return 45;
        }
        if (key == LogicalKeyboardKey.keyM)
        {
            return 46;
        }

        // Numbers
        if (key == LogicalKeyboardKey.digit1)
        {
            return 18;
        }
        if (key == LogicalKeyboardKey.digit2)
        {
            return 19;
        }
        if (key == LogicalKeyboardKey.digit3)
        {
            return 20;
        }
        if (key == LogicalKeyboardKey.digit4)
        {
            return 21;
        }
        if (key == LogicalKeyboardKey.digit5)
        {
            return 23;
        }
        if (key == LogicalKeyboardKey.digit6)
        {
            return 22;
        }
        if (key == LogicalKeyboardKey.digit7)
        {
            return 26;
        }
        if (key == LogicalKeyboardKey.digit8)
        {
            return 28;
        }
        if (key == LogicalKeyboardKey.digit9)
        {
            return 25;
        }
        if (key == LogicalKeyboardKey.digit0)
        {
            return 29;
        }

        // Punctuation
        if (key == LogicalKeyboardKey.equal)
        {
            return 24;
        }
        if (key == LogicalKeyboardKey.minus)
        {
            return 27;
        }
        if (key == LogicalKeyboardKey.bracketRight)
        {
            return 30;
        }
        if (key == LogicalKeyboardKey.bracketLeft)
        {
            return 33;
        }
        if (key == LogicalKeyboardKey.quote)
        {
            return 39;
        }
        if (key == LogicalKeyboardKey.semicolon)
        {
            return 41;
        }
        if (key == LogicalKeyboardKey.backslash)
        {
            return 42;
        }
        if (key == LogicalKeyboardKey.comma)
        {
            return 43;
        }
        if (key == LogicalKeyboardKey.slash)
        {
            return 44;
        }
        if (key == LogicalKeyboardKey.period)
        {
            return 47;
        }

        return null;
    }
}

