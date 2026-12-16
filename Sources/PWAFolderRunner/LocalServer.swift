import Foundation
import Network

/// Tiny static file server bound to 127.0.0.1 only.
/// Serving over http://127.0.0.1 gives PWAs a secure context,
/// so service workers and offline storage work.
final class LocalServer {
    private var listener: NWListener?
    private var root: URL?
    private let queue = DispatchQueue(label: "PWAFolderRunner.server")

    func start(root: URL, port: UInt16) throws -> UInt16 {
        stop()
        self.root = root.standardizedFileURL

        let params = NWParameters.tcp
        params.requiredLocalEndpoint = NWEndpoint.hostPort(
            host: "127.0.0.1",
            port: NWEndpoint.Port(rawValue: port) ?? .any
        )
        params.allowLocalEndpointReuse = true
        let listener = try NWListener(using: params)
        self.listener = listener

        let semaphore = DispatchSemaphore(value: 0)
        var startError: Error?
        listener.stateUpdateHandler = { state in
            switch state {
            case .ready: semaphore.signal()
            case .failed(let error): startError = error; semaphore.signal()
            case .cancelled: semaphore.signal()
            default: break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            self?.handle(connection)
        }
        listener.start(queue: queue)
        semaphore.wait()
        if let startError { throw startError }
        guard let actualPort = listener.port?.rawValue, actualPort != 0 else {
            throw NSError(
                domain: "PWAFolderRunner.LocalServer",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "The local server did not start."]
            )
        }
        return actualPort
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    private func handle(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, _, _ in
            guard let self, let data, let request = String(data: data, encoding: .utf8) else {
                connection.cancel(); return
            }
            let response = self.response(for: request)
            connection.send(content: response, completion: .contentProcessed { _ in
                connection.cancel()
            })
        }
    }

    private func response(for request: String) -> Data {
        let firstLine = request.split(separator: "\r\n").first.map(String.init) ?? ""
        let parts = firstLine.split(separator: " ")
        guard parts.count >= 2, parts[0] == "GET" || parts[0] == "HEAD" else {
            return http(status: "405 Method Not Allowed", type: "text/plain", body: Data("Method not allowed".utf8))
        }
        guard let root else {
            return http(status: "500 Internal Server Error", type: "text/plain", body: Data())
        }

        var path = String(parts[1])
        if let q = path.firstIndex(of: "?") { path = String(path[..<q]) }
        path = path.removingPercentEncoding ?? path
        if path == "/" { path = "/index.html" }

        // Resolve inside root and refuse anything escaping it.
        let fileURL = root.appendingPathComponent(String(path.dropFirst())).standardizedFileURL
        guard fileURL.path == root.path || fileURL.path.hasPrefix(root.path + "/") else {
            return http(status: "403 Forbidden", type: "text/plain", body: Data("Forbidden".utf8))
        }

        var target = fileURL
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: target.path, isDirectory: &isDir), isDir.boolValue {
            target = target.appendingPathComponent("index.html")
        }

        if let data = try? Data(contentsOf: target) {
            let body = parts[0] == "HEAD" ? Data() : data
            return http(status: "200 OK", type: mime(for: target), body: body, length: data.count)
        }

        // SPA fallback: unknown extensionless paths get index.html.
        if target.pathExtension.isEmpty,
           let data = try? Data(contentsOf: root.appendingPathComponent("index.html")) {
            let body = parts[0] == "HEAD" ? Data() : data
            return http(status: "200 OK", type: "text/html; charset=utf-8", body: body, length: data.count)
        }
        return http(status: "404 Not Found", type: "text/plain", body: Data("Not found".utf8))
    }

    private func http(status: String, type: String, body: Data, length: Int? = nil) -> Data {
        var head = "HTTP/1.1 \(status)\r\n"
        head += "Content-Type: \(type)\r\n"
        head += "Content-Length: \(length ?? body.count)\r\n"
        head += "Cache-Control: no-cache\r\n"
        head += "Connection: close\r\n\r\n"
        return Data(head.utf8) + body
    }

    private func mime(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "html", "htm": return "text/html; charset=utf-8"
        case "js", "mjs": return "text/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "json", "webmanifest": return "application/json; charset=utf-8"
        case "svg": return "image/svg+xml"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "gif": return "image/gif"
        case "webp": return "image/webp"
        case "ico": return "image/x-icon"
        case "woff": return "font/woff"
        case "woff2": return "font/woff2"
        case "ttf": return "font/ttf"
        case "wasm": return "application/wasm"
        case "txt", "md": return "text/plain; charset=utf-8"
        case "xml": return "application/xml"
        case "mp3": return "audio/mpeg"
        case "mp4": return "video/mp4"
        default: return "application/octet-stream"
        }
    }
}
