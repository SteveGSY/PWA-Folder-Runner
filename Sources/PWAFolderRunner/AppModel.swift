import AppKit
import Foundation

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
    @Published var reloadToken = UUID()

    private let server = LocalServer()
    private var scopedURL: URL?
    private let bookmarkKey = "rootFolderBookmark"

    init() {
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
        do {
            let port = try server.start(root: app.folder)
            runningApp = app
            serverURL = URL(string: "http://127.0.0.1:\(port)/")
            status = "Running \(app.name) at \(serverURL!.absoluteString)"
            reloadToken = UUID()
        } catch {
            status = "Could not start local server: \(error.localizedDescription)"
        }
    }

    func stop() {
        server.stop()
        runningApp = nil
        serverURL = nil
        status = "Stopped."
    }

    func reload() { reloadToken = UUID() }

    func openInBrowser() {
        guard let serverURL else { return }
        NSWorkspace.shared.open(serverURL)
    }

    func reveal(_ app: PWAApp) {
        NSWorkspace.shared.activateFileViewerSelecting([app.folder])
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
        if isPWA(root) { found.append(makeApp(root)) }

        let fm = FileManager.default
        if let children = try? fm.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            for child in children.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                let isDir = (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                if isDir && isPWA(child) { found.append(makeApp(child)) }
            }
        }

        apps = found
        status = found.isEmpty
            ? "No PWAs found. A PWA folder needs an index.html file."
            : "Found \(found.count) app\(found.count == 1 ? "" : "s") in \(root.lastPathComponent)."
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
