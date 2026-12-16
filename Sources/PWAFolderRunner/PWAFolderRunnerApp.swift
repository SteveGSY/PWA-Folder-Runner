import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: nil,
            queue: .main
        ) { note in
            guard let window = note.object as? NSWindow else { return }
            // Closing the main settings window with the red X quits the
            // whole app, including any Device preview windows.
            if window.title == "PWA Folder Runner" {
                NSApp.terminate(nil)
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct PWAFolderRunnerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup("PWA Folder Runner") {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 920, minHeight: 720)
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1120, height: 860)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Choose Folder…") { model.chooseFolder() }
                    .keyboardShortcut("o", modifiers: [.command])
            }
            CommandMenu("App") {
                Button("Open Device 1") { model.openPreviewWindow(device: 1) }
                Button(model.secondDeviceEnabled ? "Open Device 2" : "Add Device 2") {
                    if model.secondDeviceEnabled { model.openPreviewWindow(device: 2) } else { model.addSecondDevice() }
                }
                    .disabled(model.runningApp == nil)
                Button("Reload") { model.reload() }
                    .keyboardShortcut("r", modifiers: [.command])
                    .disabled(model.runningApp == nil)
                Button("Stop") { model.stop() }
                    .keyboardShortcut(".", modifiers: [.command])
                    .disabled(model.runningApp == nil)
                Button("Clear App Data and Reload") { model.clearRunningAppData() }
                    .disabled(model.runningApp == nil)
                Divider()
                Toggle("Simulate Google Drive", isOn: $model.simulateDrive)
                Toggle("Simulate Dexcom", isOn: $model.simulateDexcom)
                Picker("Browser view", selection: $model.viewportMode) {
                    Text("Desktop").tag("desktop")
                    Text("Mobile").tag("mobile")
                    Text("Tablet").tag("tablet")
                }
                Button("Clear Simulated Drive") { model.clearSimulatedDrive() }
                    .disabled(!model.simulateDrive)
                Divider()
                Button("Open in Browser") { model.openInBrowser() }
                    .disabled(model.serverURL == nil)
            }
        }
    }
}
