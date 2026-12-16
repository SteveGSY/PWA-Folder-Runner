import AppKit
import Foundation
import SwiftUI

struct PWAApp: Identifiable, Hashable {
    let id: URL
    let name: String
    let folder: URL
    let detail: String
}

@MainActor
final class AppModel: ObservableObject {
    @Published var rootFolder: URL?
    @Published var apps: [PWAApp] = []
    @Published var runningApp: PWAApp?
    @Published var serverURL: URL?
    @Published var status = "Choose a folder containing one or more PWAs."
    @Published var reloadTokens: [Int: UUID] = [1: UUID(), 2: UUID()]
    @Published var clearDataTokens: [Int: UUID] = [1: UUID(), 2: UUID()]
    @Published var secondDeviceEnabled = false
    @Published var clearDevice = 1
    // Confirmation-dialog flags live here rather than as @State in the view:
    // Stephen's Command Line Tools SDK is missing the SwiftUI @State macro
    // plugin, so @State fails to compile there.
    @Published var showClearAppData = false
    @Published var showClearSimulatedDrive = false
    @Published var simulateDrive = false {
        didSet {
            UserDefaults.standard.set(simulateDrive, forKey: simulateDriveKey)
            if runningApp != nil {
                status = simulateDrive
                    ? "Simulated Google Drive on. The app has reloaded with a fake Google sign-in and local Drive files."
                    : "Simulated Google Drive off. The app has reloaded without the fake Drive."
            }
        }
    }
    @Published var simulateDexcom = false {
        didSet {
            UserDefaults.standard.set(simulateDexcom, forKey: simulateDexcomKey)
            if runningApp != nil {
                status = simulateDexcom
                    ? "Simulated Dexcom on. The app has reloaded with fake Dexcom Share readings; no real Dexcom account is contacted."
                    : "Simulated Dexcom off. The app has reloaded without fake Dexcom readings."
            }
        }
    }
    @Published var viewportMode = "mobile" {
        didSet {
            UserDefaults.standard.set(viewportMode, forKey: viewportModeKey)
            resizePreviewWindow()
            if runningApp != nil {
                status = "Browser view set to \(viewportMode). The preview window has resized and reloaded at that size."
            }
        }
    }

    private let server = LocalServer()
    private var previewWindows: [Int: NSWindow] = [:]
    private var scopedURL: URL?
    private let bookmarkKey = "rootFolderBookmark"
    private let portsKey = "appPorts"
    private let simulateDriveKey = "simulateDrive"
    private let simulateDexcomKey = "simulateDexcom"
    private let viewportModeKey = "viewportMode"

    init() {
        simulateDrive = UserDefaults.standard.bool(forKey: simulateDriveKey)
        simulateDexcom = UserDefaults.standard.bool(forKey: simulateDexcomKey)
        // Always start in the standard iPhone preview size Stephen asked for.
        viewportMode = "mobile"
        restoreBookmark()
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.title = "Choose a folder containing PWAs"
        panel.prompt = "Choose"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = rootFolder
        guard panel.runModal() == .OK, let url = panel.url else { return }
        saveBookmark(for: url)
        setRoot(url)
    }

    func rescan() {
        guard let rootFolder else { return }
        scan(rootFolder)
    }

    func run(_ app: PWAApp) {
        // Keep each app on the same 127.0.0.1 port every time. The port is
        // part of the web origin, so a stable port means the app keeps its
        // localStorage, IndexedDB and service worker between launches.
        let preferredPort = stablePort(for: app.folder)
        var lastError: Error?

        for offset in 0..<20 {
            let candidate = preferredPort + offset
            guard candidate <= 65_535 else { break }
            do {
                let port = try server.start(root: app.folder, port: UInt16(candidate))
                savePort(Int(port), for: app.folder)
                runningApp = app
                serverURL = URL(string: "http://127.0.0.1:\(port)/")
                status = "Running \(app.name) at \(serverURL!.absoluteString)"
                reloadTokens[1] = UUID()
                openPreviewWindow(device: 1)
                if secondDeviceEnabled { openPreviewWindow(device: 2) }
                return
            } catch {
                lastError = error
            }
        }

        status = "Could not start local server: \(lastError?.localizedDescription ?? "no free local port")"
    }

    func openPreviewWindow(device: Int = 1) {
        let size = previewContentSize()
        if let previewWindow = previewWindows[device] {
            previewWindow.setContentSize(size)
            if let visible = NSScreen.main?.visibleFrame {
                let x = visible.midX - size.width / 2 + (device == 2 ? size.width + 16 : 0)
                let y = visible.maxY - size.height
                previewWindow.setFrameOrigin(NSPoint(x: x, y: max(visible.minY, y)))
            }
            previewWindow.title = runningApp.map { "Device \(device) — \($0.name)" } ?? "Device \(device) Preview"
            previewWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: size.width, height: size.height),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = runningApp.map { "Device \(device) — \($0.name)" } ?? "Device \(device) Preview"
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: PreviewView(device: device).environmentObject(self))
        window.setContentSize(size)
        if let visible = NSScreen.main?.visibleFrame {
            let x = visible.midX - size.width / 2 + (device == 2 ? size.width + 16 : 0)
            let y = visible.maxY - size.height
            window.setFrameOrigin(NSPoint(x: x, y: max(visible.minY, y)))
        } else {
            window.center()
        }
        previewWindows[device] = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func previewContentSize() -> NSSize {
        let visible = NSScreen.main?.visibleFrame.size ?? NSSize(width: 1440, height: 900)
        let maxWidth = max(320, visible.width - 24)
        let maxHeight = max(480, visible.height - 16)
        switch viewportMode {
        case "desktop":
            return NSSize(width: min(1280, maxWidth), height: min(860, maxHeight))
        case "tablet":
            return NSSize(width: min(820, maxWidth), height: min(1000, maxHeight))
        default:
            // Standard iPhone width (390 points). Height is 844 for the
            // page plus a compact header, capped to the Mac screen so
            // the bottom of the preview is never cut off.
            return NSSize(width: min(390, maxWidth), height: min(888, maxHeight))
        }
    }

    private func resizePreviewWindow() {
        for window in previewWindows.values {
            window.setContentSize(previewContentSize())
        }
    }

    func stop() {
        server.stop()
        runningApp = nil
        serverURL = nil
        status = "Stopped."
    }

    func reload(device: Int = 1) { reloadTokens[device] = UUID() }

    func addSecondDevice() {
        secondDeviceEnabled = true
        status = "Device 2 added. It has separate storage and logins; simulated Drive is shared so sync can be tested between devices."
        if runningApp != nil { openPreviewWindow(device: 2) }
    }

    func removeSecondDevice() {
        secondDeviceEnabled = false
        previewWindows[2]?.close()
        previewWindows[2] = nil
        status = "Device 2 removed. Its separate storage is kept for next time."
    }

    func deviceDataStoreID(_ device: Int) -> UUID {
        let key = "deviceDataStoreID\(device)"
        if let saved = UserDefaults.standard.string(forKey: key), let id = UUID(uuidString: saved) {
            return id
        }
        let id = UUID()
        UserDefaults.standard.set(id.uuidString, forKey: key)
        return id
    }

    func clearRunningAppData(device: Int = 1) {
        guard let runningApp else { return }
        clearDataTokens[device] = UUID()
        status = "Cleared Device \(device) local storage, IndexedDB, cache and service worker for \(runningApp.name), then reloaded it. Simulated Drive files were kept."
    }

    func clearSimulatedDrive() {
        SimulatedDriveStore.shared.clear()
        status = "Simulated Google Drive cleared. Real Google Drive was not touched."
        if runningApp != nil {
            reloadTokens[1] = UUID()
            reloadTokens[2] = UUID()
        }
    }

    func openInBrowser() {
        guard let serverURL else { return }
        NSWorkspace.shared.open(serverURL)
    }

    func reveal(_ app: PWAApp) {
        NSWorkspace.shared.activateFileViewerSelecting([app.folder])
    }

    private func stablePort(for folder: URL) -> Int {
        let key = folder.standardizedFileURL.path
        var ports = UserDefaults.standard.dictionary(forKey: portsKey) as? [String: Int] ?? [:]
        if let saved = ports[key], (1_024...65_535).contains(saved) {
            return saved
        }

        var candidate = deterministicPort(for: key)
        while ports.values.contains(candidate) {
            candidate = candidate >= 44_999 ? 20_000 : candidate + 1
        }
        ports[key] = candidate
        UserDefaults.standard.set(ports, forKey: portsKey)
        return candidate
    }

    private func savePort(_ port: Int, for folder: URL) {
        let key = folder.standardizedFileURL.path
        var ports = UserDefaults.standard.dictionary(forKey: portsKey) as? [String: Int] ?? [:]
        ports[key] = port
        UserDefaults.standard.set(ports, forKey: portsKey)
    }

    private func deterministicPort(for path: String) -> Int {
        // FNV-1a hash, mapped into a quiet high port range.
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in path.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return 20_000 + Int(hash % 25_000)
    }

    private func setRoot(_ url: URL) {
        scopedURL?.stopAccessingSecurityScopedResource()
        scopedURL = url
        _ = url.startAccessingSecurityScopedResource()
        rootFolder = url
        scan(url)
    }

    private func scan(_ root: URL) {
        var found: [PWAApp] = []
        var scanError: Error?

        // Search the chosen folder and up to three levels below it, so
        // picking Desktop, Pipsteady, or Pipsteady-repo all find the app.
        // Once a folder is recognised as a PWA we do not descend into it,
        // which avoids listing nested test/demo pages inside an app.
        func visit(_ folder: URL, depth: Int) {
            if isPWA(folder) {
                found.append(makeApp(folder))
                return
            }
            guard depth < 3 else { return }

            let children: [URL]
            do {
                children = try FileManager.default.contentsOfDirectory(
                    at: folder,
                    includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
                    options: [.skipsHiddenFiles]
                )
            } catch {
                if scanError == nil { scanError = error }
                return
            }

            for child in children.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                let values = try? child.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
                let isDir = values?.isDirectory ?? false
                let isPackage = values?.isPackage ?? false
                let name = child.lastPathComponent
                if isDir && !isPackage && name != "node_modules" && name != ".build" {
                    visit(child, depth: depth + 1)
                }
            }
        }

        visit(root, depth: 0)
        apps = found.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

        if !apps.isEmpty {
            status = "Found \(apps.count) app\(apps.count == 1 ? "" : "s") under \(root.path)."
        } else if let scanError {
            status = "Could not read \(root.path): \(scanError.localizedDescription)"
        } else {
            status = "No PWAs found under \(root.path). A PWA folder needs an index.html file."
        }
    }

    private func isPWA(_ folder: URL) -> Bool {
        FileManager.default.fileExists(atPath: folder.appendingPathComponent("index.html").path)
    }

    private func makeApp(_ folder: URL) -> PWAApp {
        let manifestNames = ["manifest.webmanifest", "manifest.json"]
        for name in manifestNames {
            let url = folder.appendingPathComponent(name)
            if let data = try? Data(contentsOf: url),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                let display = (obj["short_name"] as? String) ?? (obj["name"] as? String)
                if let display, !display.isEmpty {
                    return PWAApp(id: folder, name: display, folder: folder, detail: folder.lastPathComponent)
                }
            }
        }
        return PWAApp(id: folder, name: folder.lastPathComponent, folder: folder, detail: "index.html")
    }

    private func saveBookmark(for url: URL) {
        if let data = try? url.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) {
            UserDefaults.standard.set(data, forKey: bookmarkKey)
        }
    }

    private func restoreBookmark() {
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else { return }
        var stale = false
        if let url = try? URL(
            resolvingBookmarkData: data,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        ) {
            setRoot(url)
            if stale { saveBookmark(for: url) }
        }
    }
}
