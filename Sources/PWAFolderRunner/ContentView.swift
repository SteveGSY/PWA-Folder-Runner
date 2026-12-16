import SwiftUI
import WebKit

struct ContentView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        NavigationSplitView {
            VStack(alignment: .leading, spacing: 12) {
                Button {
                    model.chooseFolder()
                } label: {
                    Label("Choose Folder…", systemImage: "folder")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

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

                Text(model.status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding()
            .navigationSplitViewColumnWidth(min: 260, ideal: 300, max: 380)
        } detail: {
            if let url = model.serverURL, let app = model.runningApp {
                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        Text(app.name).font(.headline)
                        Text(url.absoluteString)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                        Spacer()
                        Button("Reload") { model.reload() }
                        Button("Open in Browser") { model.openInBrowser() }
                        Button("Stop") { model.stop() }
                    }
                    .padding(10)
                    Divider()
                    WebView(url: url, reloadToken: model.reloadToken)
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
    }
}

struct WebView: NSViewRepresentable {
    let url: URL
    let reloadToken: UUID

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let view = WKWebView(frame: .zero, configuration: config)
        view.allowsBackForwardNavigationGestures = true
        context.coordinator.lastURL = url
        context.coordinator.lastToken = reloadToken
        view.load(URLRequest(url: url))
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        if context.coordinator.lastURL != url {
            context.coordinator.lastURL = url
            context.coordinator.lastToken = reloadToken
            view.load(URLRequest(url: url))
        } else if context.coordinator.lastToken != reloadToken {
            context.coordinator.lastToken = reloadToken
            view.reload()
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var lastURL: URL?
        var lastToken: UUID?
    }
}
