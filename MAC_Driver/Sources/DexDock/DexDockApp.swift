import SwiftUI

@main
struct DexDockApp: App
{
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene
    {
        WindowGroup("DexDock driver console")
        {
            DexDockConsoleView()
        }
        .windowResizability(.contentSize)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate
{
    func applicationDidFinishLaunching(_ notification: Notification)
    {
        // Prompt for accessibility if missing on launch
        if !InputInjector.checkAccessibilityPermissions()
        {
            InputInjector.requestAccessibilityPermissions()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool
    {
        return true
    }
}

