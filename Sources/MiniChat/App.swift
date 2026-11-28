import SwiftUI
import AppKit
import Carbon.HIToolbox
import ServiceManagement

@main
struct MiniChatApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @AppStorage("showInMenuBar") private var showInMenuBar = true

    var body: some Scene {
        MenuBarExtra(isInserted: $showInMenuBar) {
            MenuContent()
        } label: {
            MenuBarIcon(state: AppState.shared)
        }
    }
}

/// Menu bar icon: the ⌥ symbol. Without animation, its color shows the state:
/// orange while an answer is being written, green when an answer finished while
/// the window was hidden, and the normal menu bar color otherwise.
@MainActor
struct MenuBarIcon: View {
    let state: AppState

    private static let idle = makeImage(color: nil)
    private static let writing = makeImage(color: NSColor(srgbRed: 0.94, green: 0.64, blue: 0.23, alpha: 1))
    private static let done = makeImage(color: NSColor(srgbRed: 0.27, green: 0.72, blue: 0.47, alpha: 1))

    var body: some View {
        Image(nsImage: image)
    }

    private var image: NSImage {
        guard state.menuPulse else { return Self.idle }
        if state.anyBusy { return Self.writing }
        if state.unseenCount > 0 { return Self.done }
        return Self.idle
    }

    private static func makeImage(color: NSColor?) -> NSImage {
        let base = NSImage(systemSymbolName: "option", accessibilityDescription: "Mini Chat") ?? NSImage()
        var config = NSImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
        if let color { config = config.applying(NSImage.SymbolConfiguration(paletteColors: [color])) }
        let image = base.withSymbolConfiguration(config) ?? base
        image.isTemplate = color == nil // the plain icon follows light and dark menu bars
        return image
    }
}

@MainActor
struct MenuContent: View {
    var body: some View {
        Button("Vis Mini Chat   \(AppState.shared.shortcut.display)") { PanelController.shared.show() }
        let bookmarks = AppState.shared.bookmarks
        if !bookmarks.isEmpty {
            Menu("Bokmerker") {
                ForEach(bookmarks) { entry in
                    Button(entry.displayTitle) {
                        AppState.shared.open(entry)
                        PanelController.shared.show(full: true)
                    }
                }
            }
        }
        Divider()
        ForEach(Service.allCases) { service in
            Button("Åpne \(service.title)") {
                AppState.shared.switchTo(service)
                PanelController.shared.show()
            }
        }
        Divider()
        Button("Innstillinger …") { SettingsWindowController.shared.show() }
            .keyboardShortcut(",")
        Button("Avslutt Mini Chat") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppState.shared.applyDockVisibility()
        Notifier.setup()

        // Load both services in the background so switching is instant.
        for service in Service.allCases {
            _ = WebManager.shared.webView(for: service)
        }

        // The shortcut (⌥Space by default) and its peek variant with ⇧ added.
        let registered = HotKeyController.shared.register()

        let firstLaunch = !UserDefaults.standard.bool(forKey: "launchedBefore")
        UserDefaults.standard.set(true, forKey: "launchedBefore")
        if firstLaunch || !registered {
            PanelController.shared.show(full: true)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        UsageTracker.shared.update(visible: false, service: AppState.shared.active)
    }

    /// Clicking the Dock icon shows the window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        PanelController.shared.show()
        return false
    }

    /// Keep the app running when the window is hidden.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
