import SwiftUI
import WebKit

struct ContentView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: 12) {
                Text("PWA Folder Runner 1.3")
                    .font(.headline)
                Button {
                    model.chooseFolder()
                } label: {
                    Label("Choose Folder…", systemImage: "folder")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                VStack(alignment: .leading, spacing: 6) {
                    Toggle("Simulate Google Drive", isOn: $model.simulateDrive)
                        .toggleStyle(.switch)
                    Text("Fake Google sign-in, Picker and Drive files stored locally in the runner for sync testing. No real Google account is used.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if model.simulateDrive {
                        Button("Clear Simulated Drive…", role: .destructive) {
                            model.showClearSimulatedDrive = true
                        }
                        .buttonStyle(.borderless)
                    }
                }
                .padding(10)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))

                if let root = model.rootFolder {
                    HStack {
                        Text(root.path)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .truncationMode(.middle)
                        Spacer()
                        Button("Rescan") { model.rescan() }
                            .buttonStyle(.borderless)
                    }
                }

                List(model.apps) { app in
                    HStack(spacing: 10) {
                        Image(systemName: model.runningApp == app ? "play.circle.fill" : "app.dashed")
                            .foregroundStyle(model.runningApp == app ? .green : .secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(app.name).fontWeight(.medium)
                            Text(app.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Run") { model.run(app) }
                            .buttonStyle(.bordered)
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { model.run(app) }
                    .contextMenu {
                        Button("Run") { model.run(app) }
                        Button("Show in Finder") { model.reveal(app) }
                    }
                }
                .overlay {
                    if model.apps.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "tray")
                                .font(.largeTitle)
                                .foregroundStyle(.secondary)
                            Text("No apps yet")
                                .font(.headline)
                            Text("Pick a folder whose subfolders\ncontain index.html files.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                    }
                }

                .frame(minHeight: 240)

                Text(model.status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding()
            .frame(width: 330)

            Group {
            if let url = model.serverURL, let app = model.runningApp {
                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        Text(app.name).font(.headline)
                        Text(url.absoluteString)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                        Spacer()
                        if model.simulateDrive {
                            Text("Simulated Drive")
                                .font(.caption.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(.green.opacity(0.18), in: Capsule())
                        }
                        Button("Reload") { model.reload() }
                        Button("Clear App Data…", role: .destructive) {
                            model.showClearAppData = true
                        }
                        Button("Open in Browser") { model.openInBrowser() }
                        Button("Stop") { model.stop() }
                    }
                    .padding(10)
                    Divider()
                    WebView(
                        url: url,
                        reloadToken: model.reloadToken,
                        clearDataToken: model.clearDataToken,
                        simulateDrive: model.simulateDrive
                    )
                    .id("\(app.id.path)|\(model.simulateDrive)")
                }
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "macwindow")
                        .font(.system(size: 52))
                        .foregroundStyle(.secondary)
                    Text("PWA Folder Runner")
                        .font(.title2.bold())
                    Text("Choose a folder, then press Run next to an app.\nIt is served locally at 127.0.0.1 so service workers work.")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Choose Folder…") { model.chooseFolder() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            }
            .frame(minWidth: 560, maxWidth: .infinity, maxHeight: .infinity)
        }
        .confirmationDialog(
            "Clear this app’s local data?",
            isPresented: $model.showClearAppData,
            titleVisibility: .visible
        ) {
            Button("Clear App Data and Reload", role: .destructive) {
                model.clearRunningAppData()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This clears local storage, IndexedDB, cache and the service worker for the running app, then reloads it for a fresh test. Simulated Drive files are kept.")
        }
        .confirmationDialog(
            "Clear simulated Google Drive?",
            isPresented: $model.showClearSimulatedDrive,
            titleVisibility: .visible
        ) {
            Button("Clear Simulated Drive", role: .destructive) {
                model.clearSimulatedDrive()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes only the fake Drive files stored locally in PWA Folder Runner. Real Google Drive is not touched.")
        }
    }
}

struct WebView: NSViewRepresentable {
    let url: URL
    let reloadToken: UUID
    let clearDataToken: UUID
    let simulateDrive: Bool

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        if simulateDrive {
            config.userContentController.addScriptMessageHandler(
                SimulatedDriveStore.shared,
                contentWorld: .page,
                name: "simulatedDrive"
            )
            config.userContentController.addUserScript(
                WKUserScript(
                    source: SimulatedDriveScript.source,
                    injectionTime: .atDocumentStart,
                    forMainFrameOnly: true
                )
            )
        }
        let view = WKWebView(frame: .zero, configuration: config)
        view.allowsBackForwardNavigationGestures = true
        context.coordinator.lastURL = url
        context.coordinator.lastToken = reloadToken
        context.coordinator.lastClearDataToken = clearDataToken
        view.load(URLRequest(url: url))
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        if context.coordinator.lastClearDataToken != clearDataToken {
            context.coordinator.lastClearDataToken = clearDataToken
            context.coordinator.lastURL = url
            context.coordinator.lastToken = reloadToken
            clearAppData(in: view)
        } else if context.coordinator.lastURL != url {
            context.coordinator.lastURL = url
            context.coordinator.lastToken = reloadToken
            view.load(URLRequest(url: url))
        } else if context.coordinator.lastToken != reloadToken {
            context.coordinator.lastToken = reloadToken
            view.reload()
        }
    }

    private func clearAppData(in view: WKWebView) {
        let script = """
        try { localStorage.clear(); } catch (e) {}
        try { sessionStorage.clear(); } catch (e) {}
        if (window.indexedDB && indexedDB.databases) {
          const databases = await indexedDB.databases();
          await Promise.all(databases.map((database) => new Promise((resolve) => {
            if (!database.name) { resolve(); return; }
            const request = indexedDB.deleteDatabase(database.name);
            request.onsuccess = request.onerror = request.onblocked = () => resolve();
          })));
        }
        if (window.caches) {
          const keys = await caches.keys();
          await Promise.all(keys.map((key) => caches.delete(key)));
        }
        if (navigator.serviceWorker) {
          const registrations = await navigator.serviceWorker.getRegistrations();
          await Promise.all(registrations.map((registration) => registration.unregister()));
        }
        return true;
        """
        view.callAsyncJavaScript(script, arguments: [:], in: nil, in: .page) { _ in
            view.load(URLRequest(url: url))
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var lastURL: URL?
        var lastToken: UUID?
        var lastClearDataToken: UUID?
    }
}
