import AppKit
import Sparkle
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var updaterController: SPUStandardUpdaterController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let hideDockIcon = UserDefaults.standard.bool(forKey: "hideDockIcon")
        NSApp.setActivationPolicy(hideDockIcon ? .accessory : .regular)
        if !hideDockIcon {
            NSApp.activate(ignoringOtherApps: true)
        }

        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        updaterController = SPUStandardUpdaterController(
            startingUpdater: true,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )
    }

    func checkForUpdates() {
        updaterController?.checkForUpdates(nil)
    }
}

@main
@MainActor
struct SkylightBridgeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    // SwiftUI may reconstruct App before installing @State, so startup and the scenes share one store.
    private static let sharedStore = AppStore()
    private let store: AppStore

    init() {
        // First, so a crash anywhere in startup is caught.
        CrashReporting.start()
        #if DEBUG
        if CrashReporting.runDebugTestIfRequested() { exit(0) }
        #endif
        let store = Self.sharedStore
        self.store = store
        Task { await store.start() }
    }

    var body: some Scene {
        WindowGroup("Skylight Bridge", id: "main") {
            ContentView(store: store)
                .frame(minWidth: 720, minHeight: 520)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1_040, height: 700)
        .commands {
            AppCommands(
                store: store,
                onCheckForUpdates: appDelegate.checkForUpdates
            )
        }

        MenuBarExtra {
            MenuBarView(
                store: store,
                onCheckForUpdates: appDelegate.checkForUpdates
            )
        } label: {
            Image(systemName: store.lastSyncFailed && !store.isSyncing
                ? "exclamationmark.arrow.trianglehead.2.clockwise.rotate.90"
                : "rectangle.2.swap")
                .symbolEffect(.pulse, options: .repeating, isActive: store.isSyncing)
                .accessibilityLabel(menuBarAccessibilityLabel)
        }
    }

    private var menuBarAccessibilityLabel: String {
        if store.isSyncing { return "Skylight Bridge, syncing" }
        if store.lastSyncFailed { return "Skylight Bridge, last sync failed" }
        return "Skylight Bridge"
    }
}

private struct AppCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    let store: AppStore
    let onCheckForUpdates: () -> Void

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Account & Settings…") {
                store.selection = .account
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
            }
            .keyboardShortcut(",", modifiers: .command)
        }

        CommandGroup(after: .appInfo) {
            Button("Check for Updates…", action: onCheckForUpdates)
        }

        CommandMenu("Sync") {
            Button(store.configuration.dryRun ? "Preview Sync" : "Sync Now") {
                Task { await store.syncNow() }
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
            .disabled(!store.canSyncNow)
        }
    }
}
