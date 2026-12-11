import Cocoa
import SwiftUI
import ScreenSaver

@main
final class SettingsAppDelegate: NSObject, NSApplicationDelegate {

    static func main() {
        let app = NSApplication.shared
        let delegate = SettingsAppDelegate()
        app.delegate = delegate
        app.run()
    }

    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        let prefs = JohnnyPrefs()
        let view = JohnnyConfigView(
            prefs: prefs,
            showStory: false,
            onCancel: { NSApp.terminate(nil) },
            onSave: {
                prefs.save()
                Self.restartSaverHost()
                NSApp.terminate(nil)
            }
        )
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(x: 0, y: 0, width: 560, height: 574)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 574),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Johnny Castaway – Einstellungen"
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = window
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    private static func restartSaverHost() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        task.arguments = ["legacyScreenSaver"]
        task.standardError = FileHandle.nullDevice
        try? task.run()
    }
}
