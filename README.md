# PWA Folder Runner

A small native Mac app (SwiftUI + WKWebView) that runs Progressive Web Apps
straight from a folder on your computer — no uploading, no web hosting.

Pick a folder, and every app folder containing an `index.html` within three
levels below it shows up as an app. Press **Run** and it is served by a tiny built-in web server bound to
`127.0.0.1` only, then displayed in the app window. Because `127.0.0.1` is a
secure context, service workers, offline caching and `localStorage` all work
exactly as they would on a real website.

## Features

- Folder picker; the chosen folder is remembered between launches
  (security-scoped bookmark)
- Lists every PWA in the folder, named from its web app manifest
  (`short_name` / `name`) when present
- One-click Run, Reload, Stop, and Open in Browser
- Each app keeps the same local port between launches, so its
  `localStorage`, IndexedDB and service worker persist like a real site
- **Clear App Data** wipes the running app's local storage, IndexedDB,
  cache and service worker, then reloads it for a fresh test
- The PWA preview opens in its own window, separate from settings,
  starting at standard iPhone size (390 × 844 points)
- **Add Device 2** opens a second preview alongside Device 1 for
  sync testing; each device has its own ID, storage and logins,
  while simulated Drive is shared between them
- **Browser view** settings for Desktop, Mobile (390-point phone width
  with an iPhone browser identity) and Tablet (820 points); changing
  the setting resizes the preview window
- **Simulate Dexcom** (optional, off by default) fakes Dexcom Share
  sign-in and glucose readings locally in the runner; any login details
  are accepted for testing and no real Dexcom account is contacted
- **Simulate Google Drive** (optional, off by default) fakes Google
  sign-in, the Google Picker and Drive file storage inside the runner,
  so sync flows can be tested without a real Google account. Simulated
  files are stored locally in the runner and survive Clear App Data,
  just like real Drive would; **Clear Simulated Drive** deletes them
- Local static server with correct MIME types, SPA fallback for
  extensionless routes, and path-traversal protection
- Nothing leaves your Mac: the server listens on `127.0.0.1` only

## Folder layout

```
MyApps/
  Pipsteady/
    index.html
    manifest.webmanifest
    sw.js
  SomeOtherApp/
    index.html
```

The chosen folder itself is also listed if it directly contains an
`index.html`. An example app is included in `ExampleApps/` — choose that
folder to try it.

## Build and run

Requires macOS 13 or later and the Xcode command line tools
(`xcode-select --install`). No full Xcode needed.

Build a proper app bundle:

```bash
bash build-app.sh
open "PWA Folder Runner.app"
```

If the project folder is on your Desktop, you can instead double-click
**Build PWA Folder Runner.terminal** — it builds the app in that folder
and opens it.

Or just run it from source:

```bash
swift run
```

To keep it, drag `PWA Folder Runner.app` into `/Applications`.

> The app is ad-hoc signed for local use. If macOS complains the first time,
> right-click the app and choose **Open**.

## How it works

- `AppModel` scans the chosen folder for `index.html` files and reads each
  app's manifest for a display name.
- `LocalServer` is a minimal HTTP/1.1 static file server built on
  `NWListener`, bound to `127.0.0.1`. Each app folder is assigned a stable
  port (remembered between launches), because the port is part of the web
  origin — a changing port would make the app lose its stored data. The
  server refuses paths that escape the app folder and falls back to
  `index.html` for SPA routes.
- The running app is shown in a `WKWebView` with a persistent data store,
  so each app keeps its storage between runs.
- With Simulate Google Drive on, a script injected by the runner replaces
  Google sign-in, the Picker and Drive API calls with a local fake backed
  by `SimulatedDriveStore`. The PWA itself is unchanged and no real Google
  account is contacted.

## Notes

- One app runs at a time; pressing Run on another switches the server to
  that app's folder and its own stable port, so storage stays separate
  per app and persists between launches.
- Only `GET`/`HEAD` are served — this is for running PWAs, not hosting APIs.
