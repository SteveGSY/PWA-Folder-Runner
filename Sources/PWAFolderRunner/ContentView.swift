import SwiftUI
import WebKit

struct ContentView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        HSplitView {
            ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("PWA Folder Runner 1.9")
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

                VStack(alignment: .leading, spacing: 6) {
                    Toggle("Simulate Dexcom", isOn: $model.simulateDexcom)
                        .toggleStyle(.switch)
                    Text("Fake Dexcom Share sign-in and glucose readings generated locally in the runner. Any login details are accepted for testing; no real Dexcom account is contacted.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))

                VStack(alignment: .leading, spacing: 6) {
                    Text("Devices")
                        .font(.subheadline.bold())
                    Text("Device 1 is the main preview. Add Device 2 to test sync side by side. Each device has its own ID, storage and logins; simulated Drive is shared between them.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if model.secondDeviceEnabled {
                        Button("Open Device 2") { model.openPreviewWindow(device: 2) }
                        Button("Remove Device 2", role: .destructive) { model.removeSecondDevice() }
                    } else {
                        Button("Add Device 2") { model.addSecondDevice() }
                    }
                }
                .padding(10)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))

                VStack(alignment: .leading, spacing: 6) {
                    Text("Browser view")
                        .font(.subheadline.bold())
                    Picker("Browser view", selection: $model.viewportMode) {
                        Text("Desktop").tag("desktop")
                        Text("Mobile").tag("mobile")
                        Text("Tablet").tag("tablet")
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    Text("Mobile uses a 390-point phone width and iPhone browser identity. Tablet uses 820 points. Desktop fills the window.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))

                if let root = model.rootFolder {
                    HStack {
                        Text(root.path)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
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

                .frame(height: 180)

                Text(model.status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 4)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minWidth: 260, idealWidth: 330, maxWidth: 380, maxHeight: .infinity)

            Group {
            if let url = model.serverURL, let app = model.runningApp {
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Text(app.name)
                                .font(.headline)
                                .fixedSize(horizontal: false, vertical: true)
                            if model.simulateDrive {
                                Text("Simulated Drive")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(.green.opacity(0.18), in: Capsule())
                            }
                            if model.simulateDexcom {
                                Text("Simulated Dexcom")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(.blue.opacity(0.18), in: Capsule())
                            }
                            Spacer(minLength: 0)
                        }
                        Text(url.absoluteString)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(model.status)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 10) {
                            Button("Reload") { model.reload() }
                            Button("Clear App Data…", role: .destructive) {
                                model.clearDevice = 1
                                model.showClearAppData = true
                            }
                            Button("Open in Browser") { model.openInBrowser() }
                            Button("Stop") { model.stop() }
                            Spacer(minLength: 0)
                        }
                    }
                    .padding(10)
                    Divider()
                    VStack(spacing: 12) {
                        Image(systemName: "iphone")
                            .font(.system(size: 52))
                            .foregroundStyle(.secondary)
                        Text("Preview opens in its own window")
                            .font(.title3.bold())
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Settings stay in this window. The preview starts at standard iPhone size (390 × 844) so the PWA displays correctly.")
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 10) {
                            Button("Open Device 1") { model.openPreviewWindow(device: 1) }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.large)
                            if model.secondDeviceEnabled {
                                Button("Open Device 2") { model.openPreviewWindow(device: 2) }
                                    .controlSize(.large)
                            } else {
                                Button("Add Device 2") { model.addSecondDevice() }
                                    .controlSize(.large)
                            }
                        }
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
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
            .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
        }
        .confirmationDialog(
            "Clear this app’s local data?",
            isPresented: $model.showClearAppData,
            titleVisibility: .visible
        ) {
            Button("Clear App Data and Reload", role: .destructive) {
                model.clearRunningAppData(device: model.clearDevice)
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

struct PreviewView: View {
    let device: Int
    @EnvironmentObject private var model: AppModel

    var body: some View {
        if let url = model.serverURL, let app = model.runningApp {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text("Device \(device) — \(app.name)")
                            .font(.headline)
                            .fixedSize(horizontal: false, vertical: true)
                        if model.simulateDrive {
                            Text("Simulated Drive")
                                .font(.caption.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(.green.opacity(0.18), in: Capsule())
                        }
                        if model.simulateDexcom {
                            Text("Simulated Dexcom")
                                .font(.caption.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(.blue.opacity(0.18), in: Capsule())
                        }
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: 10) {
                        Button("Reload") { model.reload(device: device) }
                        Button("Clear App Data…", role: .destructive) {
                            model.clearDevice = device
                            model.showClearAppData = true
                        }
                        Button("Stop") { model.stop() }
                        Spacer(minLength: 0)
                    }
                }
                .padding(10)
                Divider()
                WebView(
                    url: url,
                    device: device,
                    dataStoreID: model.deviceDataStoreID(device),
                    reloadToken: model.reloadTokens[device] ?? UUID(),
                    clearDataToken: model.clearDataTokens[device] ?? UUID(),
                    simulateDrive: model.simulateDrive,
                    simulateDexcom: model.simulateDexcom,
                    viewportMode: model.viewportMode
                )
                .id("\(device)|\(app.id.path)|\(model.simulateDrive)|\(model.simulateDexcom)|\(model.viewportMode)")
            }
            .confirmationDialog(
                "Clear this app’s local data?",
                isPresented: $model.showClearAppData,
                titleVisibility: .visible
            ) {
                Button("Clear App Data and Reload", role: .destructive) {
                    model.clearRunningAppData(device: model.clearDevice)
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This clears local storage, IndexedDB, cache and the service worker for the running app, then reloads it for a fresh test. Simulated Drive files are kept.")
            }
        } else {
            VStack(spacing: 12) {
                Image(systemName: "iphone")
                    .font(.system(size: 52))
                    .foregroundStyle(.secondary)
                Text("No preview running")
                    .font(.title3.bold())
                Text("Choose a folder in the settings window, then press Run.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct WebView: NSViewRepresentable {
    let url: URL
    let device: Int
    let dataStoreID: UUID
    let reloadToken: UUID
    let clearDataToken: UUID
    let simulateDrive: Bool
    let simulateDexcom: Bool
    let viewportMode: String

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        if #available(macOS 14.0, *) {
            config.websiteDataStore = WKWebsiteDataStore(forIdentifier: dataStoreID)
        } else {
            config.websiteDataStore = device == 1 ? .default() : .nonPersistent()
        }
        if simulateDrive || simulateDexcom {
            config.userContentController.addScriptMessageHandler(
                SimulatedDriveStore.shared,
                contentWorld: .page,
                name: "simulatedDrive"
            )
            config.userContentController.addUserScript(
                WKUserScript(
                    source: "window.__pwaRunnerSimulations = { drive: \(simulateDrive), dexcom: \(simulateDexcom) };\n" + SimulatedDriveScript.source,
                    injectionTime: .atDocumentStart,
                    forMainFrameOnly: true
                )
            )
        }
        let view = WKWebView(frame: .zero, configuration: config)
        if viewportMode == "mobile" {
            view.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
        } else if viewportMode == "tablet" {
            view.customUserAgent = "Mozilla/5.0 (iPad; CPU OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
        }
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
