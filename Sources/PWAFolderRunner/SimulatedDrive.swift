import Foundation
import WebKit

/// A tiny local stand-in for Google Drive, used only when Stephen turns on
/// "Simulate Google Drive" in the runner. It lets a PWA exercise Google
/// sign-in, the Picker and Drive file sync without touching a real Google
/// account. Files live in Application Support, so clearing a PWA's local
/// storage does not clear the simulated Drive — exactly like real Drive.
final class SimulatedDriveStore: NSObject, WKScriptMessageHandlerWithReply {
    static let shared = SimulatedDriveStore()

    private struct DriveFile: Codable {
        var id: String
        var name: String
        var mimeType: String
        var content: String
        var revision: Int
        var modifiedTime: String
    }

    private let queue = DispatchQueue(label: "PWAFolderRunner.simulatedDrive")
    private var files: [DriveFile] = []
    private let storeURL: URL

    private override init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let folder = base.appendingPathComponent("PWA Folder Runner", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        storeURL = folder.appendingPathComponent("SimulatedDrive.json")
        super.init()
        if let data = try? Data(contentsOf: storeURL),
           let decoded = try? JSONDecoder().decode([DriveFile].self, from: data) {
            files = decoded
        }
    }

    func clear() {
        queue.sync {
            files = []
            saveLocked()
        }
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage,
        replyHandler: @escaping (Any?, String?) -> Void
    ) {
        guard let body = message.body as? [String: Any],
              let action = body["action"] as? String else {
            replyHandler(nil, "Simulated Drive received a bad request.")
            return
        }

        queue.async { [weak self] in
            guard let self else {
                replyHandler(nil, "Simulated Drive is unavailable.")
                return
            }
            do {
                replyHandler(try self.handle(action: action, body: body), nil)
            } catch {
                replyHandler(nil, error.localizedDescription)
            }
        }
    }

    private func handle(action: String, body: [String: Any]) throws -> Any {
        switch action {
        case "about":
            let usage = files.reduce(0) { $0 + $1.content.utf8.count }
            return [
                "user": ["emailAddress": "pwa-runner-test@example.com"],
                "storageQuota": ["limit": "16106127360", "usage": String(usage)]
            ]

        case "list":
            let name = body["name"] as? String
            return files
                .filter { name == nil || $0.name == name }
                .sorted { $0.modifiedTime > $1.modifiedTime }
                .map(meta)

        case "meta":
            return meta(try file(id: body["id"] as? String))

        case "download":
            return ["content": try file(id: body["id"] as? String).content]

        case "create":
            let name = (body["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let created = DriveFile(
                id: "simulated-\(UUID().uuidString.lowercased())",
                name: name?.isEmpty == false ? name! : "Untitled",
                mimeType: body["mimeType"] as? String ?? "application/octet-stream",
                content: "",
                revision: 1,
                modifiedTime: Self.now()
            )
            files.append(created)
            saveLocked()
            return meta(created)

        case "update":
            let id = try file(id: body["id"] as? String).id
            guard let index = files.firstIndex(where: { $0.id == id }) else {
                throw Self.notFound()
            }
            files[index].content = body["content"] as? String ?? ""
            files[index].revision += 1
            files[index].modifiedTime = Self.now()
            saveLocked()
            return meta(files[index])

        case "delete":
            let id = try file(id: body["id"] as? String).id
            files.removeAll { $0.id == id }
            saveLocked()
            return ["deleted": true]

        case "share":
            _ = try file(id: body["id"] as? String)
            return [
                "id": "simulated-permission-\(UUID().uuidString.lowercased())",
                "role": body["role"] as? String ?? "writer",
                "emailAddress": body["emailAddress"] as? String ?? ""
            ]

        default:
            throw NSError(
                domain: "PWAFolderRunner.SimulatedDrive",
                code: 400,
                userInfo: [NSLocalizedDescriptionKey: "Unknown simulated Drive action: \(action)"]
            )
        }
    }

    private func file(id: String?) throws -> DriveFile {
        guard let id, let found = files.first(where: { $0.id == id }) else {
            throw Self.notFound()
        }
        return found
    }

    private func meta(_ file: DriveFile) -> [String: Any] {
        [
            "id": file.id,
            "name": file.name,
            "mimeType": file.mimeType,
            "headRevisionId": "simulated-revision-\(file.revision)",
            "modifiedTime": file.modifiedTime,
            "ownedByMe": true,
            "capabilities": ["canEdit": true, "canShare": true]
        ]
    }

    private func saveLocked() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(files) {
            try? data.write(to: storeURL, options: [.atomic])
        }
    }

    private static func now() -> String {
        ISO8601DateFormatter().string(from: Date())
    }

    private static func notFound() -> NSError {
        NSError(
            domain: "PWAFolderRunner.SimulatedDrive",
            code: 404,
            userInfo: [NSLocalizedDescriptionKey: "Simulated Drive file not found."]
        )
    }
}

enum SimulatedDriveScript {
    static let source = #"""
    (() => {
      if (window.__pwaFolderRunnerSimulatedDrive) return;
      window.__pwaFolderRunnerSimulatedDrive = true;

      const simulations = window.__pwaRunnerSimulations || { drive: true, dexcom: false };
      const bridge = window.webkit && window.webkit.messageHandlers
        ? window.webkit.messageHandlers.simulatedDrive
        : null;
      const callDrive = (action, payload = {}) => {
        if (!bridge) return Promise.reject(new Error('Simulated Drive bridge is unavailable.'));
        return bridge.postMessage({ action, ...payload });
      };
      const jsonResponse = (value, status = 200) => new Response(JSON.stringify(value), {
        status,
        headers: { 'Content-Type': 'application/json; charset=utf-8' }
      });
      const errorResponse = (message, status = 404) => jsonResponse({
        error: { code: status, message, errors: [{ reason: status === 404 ? 'notFound' : 'simulatedDrive' }] }
      }, status);

      const originalFetch = window.fetch.bind(window);
      window.fetch = async (input, init = {}) => {
        const rawUrl = typeof input === 'string' ? input : input.url;
        let url;
        try { url = new URL(rawUrl, window.location.href); } catch { return originalFetch(input, init); }
        const isDexcomHost = url.hostname === 'shareous1.dexcom.com' || url.hostname === 'share2.dexcom.com' ||
          url.hostname === 'share1.dexcom.com' || url.hostname.endsWith('.dexcom.com');
        if (simulations.dexcom && isDexcomHost && url.pathname.includes('/ShareWebServices/')) {
          let dexcomBody = init.body;
          if (dexcomBody == null && typeof input !== 'string' && input.clone) {
            try { dexcomBody = await input.clone().text(); } catch { dexcomBody = ''; }
          }
          let payload = {};
          try { payload = dexcomBody ? JSON.parse(String(dexcomBody)) : {}; } catch { payload = {}; }
          if (url.pathname.endsWith('/General/AuthenticatePublisherAccount')) {
            return jsonResponse('simulated-dexcom-account');
          }
          if (url.pathname.endsWith('/General/LoginPublisherAccountById')) {
            return jsonResponse('simulated-dexcom-session');
          }
          if (url.pathname.endsWith('/Publisher/ReadPublisherLatestGlucoseValues')) {
            const minutes = Math.max(5, Math.min(1440, Number(payload.minutes) || 1440));
            const maxCount = Math.max(1, Math.min(288, Number(payload.maxCount) || 1));
            const count = Math.min(maxCount, Math.floor(minutes / 5) + 1);
            const now = Date.now();
            const readings = [];
            for (let i = 0; i < count; i += 1) {
              const timestamp = now - i * 5 * 60 * 1000;
              const phase = (timestamp / (5 * 60 * 1000)) / 7;
              const value = Math.round(117 + 20 * Math.sin(phase) + 7 * Math.sin(phase * 2.7));
              const slope = Math.cos(phase);
              const trend = slope > 0.65 ? 'SingleUp' : slope > 0.25 ? 'FortyFiveUp' :
                slope < -0.65 ? 'SingleDown' : slope < -0.25 ? 'FortyFiveDown' : 'Flat';
              readings.push({
                WT: `Date(${timestamp})`,
                ST: `Date(${timestamp})`,
                DT: `Date(${timestamp})`,
                Value: value,
                Trend: trend
              });
            }
            return jsonResponse(readings);
          }
          return errorResponse('Simulated Dexcom does not support that request yet.', 404);
        }

        const isDriveHost = url.hostname === 'www.googleapis.com' || url.hostname === 'upload.googleapis.com';
        const isDrivePath = url.pathname.startsWith('/drive/v3/') || url.pathname.startsWith('/upload/drive/v3/');
        if (!simulations.drive || !isDriveHost || !isDrivePath) return originalFetch(input, init);

        const method = String(init.method || (typeof input !== 'string' && input.method) || 'GET').toUpperCase();
        let body = init.body;
        if (body == null && typeof input !== 'string' && input.clone) {
          try { body = await input.clone().text(); } catch { body = ''; }
        }
        if (body != null && typeof body !== 'string') body = String(body);

        try {
          if (method === 'GET' && url.pathname === '/drive/v3/about') {
            return jsonResponse(await callDrive('about'));
          }
          if (method === 'GET' && url.pathname === '/drive/v3/files') {
            const query = url.searchParams.get('q') || '';
            const match = query.match(/name\s*=\s*'([^']+)'/);
            const files = await callDrive('list', match ? { name: match[1] } : {});
            return jsonResponse({ files });
          }
          if (method === 'POST' && url.pathname === '/drive/v3/files') {
            const metadata = body ? JSON.parse(body) : {};
            return jsonResponse(await callDrive('create', {
              name: metadata.name || 'Untitled',
              mimeType: metadata.mimeType || 'application/octet-stream'
            }));
          }

          const permissionMatch = url.pathname.match(/^\/drive\/v3\/files\/([^/]+)\/permissions$/);
          if (method === 'POST' && permissionMatch) {
            const permission = body ? JSON.parse(body) : {};
            return jsonResponse(await callDrive('share', {
              id: decodeURIComponent(permissionMatch[1]),
              emailAddress: permission.emailAddress || '',
              role: permission.role || 'writer'
            }));
          }

          const uploadMatch = url.pathname.match(/^\/upload\/drive\/v3\/files\/([^/]+)$/);
          if ((method === 'PATCH' || method === 'PUT') && uploadMatch) {
            return jsonResponse(await callDrive('update', {
              id: decodeURIComponent(uploadMatch[1]),
              content: body || ''
            }));
          }

          const fileMatch = url.pathname.match(/^\/drive\/v3\/files\/([^/]+)$/);
          if (fileMatch) {
            const id = decodeURIComponent(fileMatch[1]);
            if (method === 'GET' && url.searchParams.get('alt') === 'media') {
              const result = await callDrive('download', { id });
              return new Response(result.content || '', {
                status: 200,
                headers: { 'Content-Type': 'application/json; charset=utf-8' }
              });
            }
            if (method === 'GET') return jsonResponse(await callDrive('meta', { id }));
            if (method === 'DELETE') {
              await callDrive('delete', { id });
              return new Response(null, { status: 204 });
            }
          }
          return errorResponse('Simulated Drive does not support that request yet.', 400);
        } catch (error) {
          return errorResponse(error && error.message ? error.message : 'Simulated Drive failed.', 404);
        }
      };

      const pickerAction = { PICKED: 'picked', CANCEL: 'cancel', LOADED: 'loaded' };
      const pickerFeature = { MULTISELECT_ENABLED: 'multiselect' };
      class DocsView {
        constructor(viewId) { this.viewId = viewId; }
        setSelectFolderEnabled() { return this; }
        setOwnedByMe(value) { this.ownedByMe = value; return this; }
        setFileIds(fileIds) { this.fileIds = fileIds; return this; }
        setMimeTypes() { return this; }
        setQuery() { return this; }
      }
      class PickerBuilder {
        constructor() { this.views = []; this.multi = false; }
        addView(view) { this.views.push(view); return this; }
        setOAuthToken() { return this; }
        setOrigin() { return this; }
        setDeveloperKey() { return this; }
        setAppId() { return this; }
        setTitle(title) { this.title = title; return this; }
        setCallback(callback) { this.callback = callback; return this; }
        enableFeature(feature) {
          if (feature === pickerFeature.MULTISELECT_ENABLED) this.multi = true;
          return this;
        }
        build() {
          return { setVisible: (visible) => { if (visible) showSimulatedPicker(this); } };
        }
      }

      async function showSimulatedPicker(builder) {
        let files = [];
        try { files = await callDrive('list', {}); } catch { files = []; }
        const wantedIds = builder.views.flatMap((view) => {
          if (!view.fileIds) return [];
          return Array.isArray(view.fileIds) ? view.fileIds : String(view.fileIds).split(',');
        }).map((id) => String(id).trim()).filter(Boolean);
        if (wantedIds.length) files = files.filter((file) => wantedIds.includes(file.id));

        const overlay = document.createElement('div');
        overlay.setAttribute('role', 'dialog');
        overlay.setAttribute('aria-label', builder.title || 'Simulated Google Drive picker');
        overlay.style.cssText = 'position:fixed;inset:0;z-index:2147483647;background:rgba(0,0,0,.45);display:flex;align-items:center;justify-content:center;padding:20px;font-family:-apple-system,BlinkMacSystemFont,sans-serif;';
        const panel = document.createElement('div');
        panel.style.cssText = 'background:#fff;color:#111;border-radius:16px;max-width:560px;width:100%;max-height:85vh;overflow:auto;padding:22px;box-shadow:0 20px 60px rgba(0,0,0,.35);';
        const heading = document.createElement('h2');
        heading.textContent = builder.title || 'Pick from simulated Google Drive';
        heading.style.cssText = 'margin:0 0 6px;font-size:22px;';
        const note = document.createElement('p');
        note.textContent = 'Simulated Google Drive in PWA Folder Runner. These are local test files only; no real Google account is involved.';
        note.style.cssText = 'margin:0 0 16px;color:#555;line-height:1.4;';
        panel.append(heading, note);

        const inputs = [];
        if (!files.length) {
          const empty = document.createElement('p');
          empty.textContent = 'No simulated Drive files yet. Set up sync once to create them, then clear app data and join to test picking them.';
          empty.style.cssText = 'background:#f3f4f6;border-radius:10px;padding:14px;line-height:1.4;';
          panel.append(empty);
        }
        for (const file of files) {
          const label = document.createElement('label');
          label.style.cssText = 'display:flex;gap:12px;align-items:flex-start;border:1px solid #ddd;border-radius:12px;padding:13px;margin:10px 0;cursor:pointer;';
          const input = document.createElement('input');
          input.type = builder.multi ? 'checkbox' : 'radio';
          input.name = 'simulated-drive-file';
          input.value = file.id;
          input.checked = true;
          input.style.marginTop = '3px';
          inputs.push({ input, file });
          const text = document.createElement('span');
          const name = document.createElement('strong');
          name.textContent = file.name;
          const detail = document.createElement('small');
          detail.textContent = 'Simulated Drive file';
          detail.style.cssText = 'display:block;color:#666;margin-top:3px;';
          text.append(name, detail);
          label.append(input, text);
          panel.append(label);
        }

        const actions = document.createElement('div');
        actions.style.cssText = 'display:flex;justify-content:flex-end;gap:10px;margin-top:18px;';
        const cancel = document.createElement('button');
        cancel.type = 'button';
        cancel.textContent = 'Cancel';
        cancel.style.cssText = 'border:1px solid #bbb;background:#fff;border-radius:999px;padding:10px 18px;font-size:16px;cursor:pointer;';
        const select = document.createElement('button');
        select.type = 'button';
        select.textContent = 'Select';
        select.disabled = !files.length;
        select.style.cssText = 'border:0;background:#0b7a75;color:#fff;border-radius:999px;padding:10px 20px;font-size:16px;cursor:pointer;';
        if (!files.length) select.style.opacity = '.45';
        cancel.addEventListener('click', () => {
          overlay.remove();
          if (builder.callback) builder.callback({ action: pickerAction.CANCEL, docs: [] });
        });
        select.addEventListener('click', () => {
          const docs = inputs.filter(({ input }) => input.checked).map(({ file }) => ({
            id: file.id,
            name: file.name,
            mimeType: file.mimeType
          }));
          overlay.remove();
          if (builder.callback) {
            builder.callback({ action: docs.length ? pickerAction.PICKED : pickerAction.CANCEL, docs });
          }
        });
        actions.append(cancel, select);
        panel.append(actions);
        overlay.append(panel);
        document.body.append(overlay);
      }

      if (simulations.drive) window.google = {
        accounts: {
          oauth2: {
            initTokenClient(config) {
              return {
                requestAccessToken() {
                  setTimeout(() => {
                    if (config && config.callback) {
                      config.callback({
                        access_token: 'simulated-drive-token',
                        expires_in: 3600,
                        scope: config.scope || 'https://www.googleapis.com/auth/drive.file',
                        token_type: 'Bearer'
                      });
                    }
                  }, 50);
                }
              };
            },
            revoke(token, callback) { if (callback) setTimeout(callback, 0); }
          }
        },
        picker: {
          Action: pickerAction,
          Feature: pickerFeature,
          ViewId: { DOCS: 'docs' },
          DocsView,
          PickerBuilder
        }
      };
      if (simulations.drive) window.gapi = {
        load(name, options) {
          setTimeout(() => { if (options && options.callback) options.callback(); }, 0);
        }
      };

      const isGoogleScript = (node) => simulations.drive && node && node.tagName === 'SCRIPT' &&
        /accounts\.google\.com\/gsi\/client|apis\.google\.com\/js\/api\.js/.test(node.src || '');
      const fakeScriptLoad = (node) => {
        setTimeout(() => {
          if (typeof node.onload === 'function') node.onload(new Event('load'));
        }, 0);
      };
      const originalAppend = Element.prototype.append;
      Element.prototype.append = function (...nodes) {
        for (const node of nodes) {
          if (isGoogleScript(node)) fakeScriptLoad(node);
          else originalAppend.call(this, node);
        }
      };
      const originalAppendChild = Node.prototype.appendChild;
      Node.prototype.appendChild = function (node) {
        if (isGoogleScript(node)) { fakeScriptLoad(node); return node; }
        return originalAppendChild.call(this, node);
      };
      const originalInsertBefore = Node.prototype.insertBefore;
      Node.prototype.insertBefore = function (node, reference) {
        if (isGoogleScript(node)) { fakeScriptLoad(node); return node; }
        return originalInsertBefore.call(this, node, reference);
      };

      console.info('[PWA Folder Runner] Simulations on:', simulations);
    })();
    """#
}
