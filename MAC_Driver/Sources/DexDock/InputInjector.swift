import Foundation
import CoreGraphics
import AppKit

public final class InputInjector
{
    public static let shared = InputInjector()

    private var targetDisplayID: CGDirectDisplayID
    private var isDragging: Bool = false

    public init(displayID: CGDirectDisplayID = CGMainDisplayID())
    {
        self.targetDisplayID = displayID
    }

    public func setTargetDisplay(displayID: CGDirectDisplayID)
    {
        self.targetDisplayID = displayID
    }

    // Check if process has macOS Accessibility permissions for CGEvent injection
    public static func checkAccessibilityPermissions() -> Bool
    {
        return AXIsProcessTrusted()
    }

    // Prompt user for accessibility permissions with system dialog
    public static func requestAccessibilityPermissions()
    {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    // Deep link directly into Privacy & Security -> Accessibility in macOS System Settings
    public static func openAccessibilitySettings()
    {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        {
            NSWorkspace.shared.open(url)
        }
    }

    // Map client coordinates to absolute display coordinates
    public func mapCoordinates(x: Double, y: Double, isNormalized: Bool? = nil) -> CGPoint
    {
        let bounds = CGDisplayBounds(targetDisplayID)

        // ponytail: auto-detect 0.0-1.0 as normalized touch coords unless specified
        let normalized = isNormalized ?? (x >= 0.0 && x <= 1.0 && y >= 0.0 && y <= 1.0)

        if normalized
        {
            let pixelX = bounds.origin.x + (x * bounds.width)
            let pixelY = bounds.origin.y + (y * bounds.height)
            return CGPoint(x: pixelX, y: pixelY)
        }
        else
        {
            let clampedX = min(max(bounds.origin.x, bounds.origin.x + CGFloat(x)), bounds.origin.x + bounds.width)
            let clampedY = min(max(bounds.origin.y, bounds.origin.y + CGFloat(y)), bounds.origin.y + bounds.height)
            return CGPoint(x: clampedX, y: clampedY)
        }
    }

    // Inject mouse cursor movement
    public func injectMouseMove(x: Double, y: Double)
    {
        let point = mapCoordinates(x: x, y: y)
        let eventType: CGEventType = isDragging ? .leftMouseDragged : .mouseMoved

        if let event = CGEvent(
            mouseEventSource: nil,
            mouseType: eventType,
            mouseCursorPosition: point,
            mouseButton: .left
        )
        {
            event.post(tap: .cghidEventTap)
        }
    }

    // Inject mouse button click (down/up)
    public func injectMouseButton(button: String, action: String, x: Double? = nil, y: Double? = nil)
    {
        let point: CGPoint
        if let x = x, let y = y
        {
            point = mapCoordinates(x: x, y: y)
        }
        else
        {
            // Use current mouse position if coordinates omitted
            point = CGEvent(source: nil)?.location ?? .zero
        }

        let isDown = action.uppercased() == "DOWN"
        let btn = button.uppercased()

        let eventType: CGEventType
        let mouseButton: CGMouseButton

        if btn == "LEFT"
        {
            eventType = isDown ? .leftMouseDown : .leftMouseUp
            mouseButton = .left
            isDragging = isDown
        }
        else if btn == "RIGHT"
        {
            eventType = isDown ? .rightMouseDown : .rightMouseUp
            mouseButton = .right
        }
        else
        {
            eventType = isDown ? .otherMouseDown : .otherMouseUp
            mouseButton = .center
        }

        if let event = CGEvent(
            mouseEventSource: nil,
            mouseType: eventType,
            mouseCursorPosition: point,
            mouseButton: mouseButton
        )
        {
            event.post(tap: .cghidEventTap)
        }
    }

    // Inject mouse scroll wheel event
    public func injectScroll(deltaX: Int32, deltaY: Int32)
    {
        if let event = CGEvent(
            scrollWheelEvent2Source: nil,
            units: .pixel,
            wheelCount: 2,
            wheel1: deltaY,
            wheel2: deltaX,
            wheel3: 0
        )
        {
            event.post(tap: .cghidEventTap)
        }
    }

    // Inject keyboard event with virtual key code and modifier flags
    public func injectKey(keyCode: CGKeyCode, isDown: Bool, modifiers: [String] = [])
    {
        if let event = CGEvent(
            keyboardEventSource: nil,
            virtualKey: keyCode,
            keyDown: isDown
        )
        {
            var flags: CGEventFlags = []
            for mod in modifiers
            {
                switch mod.uppercased()
                {
                    case "CMD", "COMMAND":
                        flags.insert(.maskCommand)
                    case "SHIFT":
                        flags.insert(.maskShift)
                    case "OPT", "OPTION", "ALT":
                        flags.insert(.maskAlternate)
                    case "CTRL", "CONTROL":
                        flags.insert(.maskControl)
                    default:
                        break
                }
            }

            if !flags.isEmpty
            {
                event.flags = flags
            }

            event.post(tap: .cghidEventTap)
        }
    }
}

