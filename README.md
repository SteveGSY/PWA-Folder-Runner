# PWA Folder Runner

**Version 2.5**

A small native Mac app (SwiftUI + WKWebView) that runs Progressive Web Apps
straight from a folder on your computer — no uploading, no web hosting.

Pick a folder, and every app folder containing an `index.html` within three
levels below it shows up as an app. Press **Run** and it is served by a tiny
built-in web server bound to `127.0.0.1` only, then displayed in its own
preview window. Because `127.0.0.1` is a secure context, service workers,
offline caching and `localStorage` all work exactly as they would on a real
website.

Works with any local PWA — if a folder has an `index.html`, the runner
will find it.

## Download

Ready-made downloads for Mac and Windows are on the
[Stephen's Apps](https://muse.ai/s/stephen-s-apps-ixt7lxz5xctncxq/RBzi9IQEbtCigEqeH6qNVei0T07ln7m2g3CAeN8C_mw)
page — no building needed:

- **Mac** — download the Mac zip, unzip it and drag **PWA Folder
  Runner.app** into Applications. The app is ad-hoc signed and not
  notarised, so if macOS blocks it the first time, right-click the app
  and choose **Open**.
- **Windows** — download the Windows zip, unzip it and run the .exe.
  The app is unsigned, so Windows may show a SmartScreen warning —
  choose **More info**, then **Run anyway**. The Windows version is
  newer than the Mac version and has had less testing.

Prefer to build it yourself? Homebrew and build-from-source
instructions for the Mac version are below.

## Features

- Folder picker; the chosen folder is remembered between launches
- Lists every PWA in the folder, named from its web app manifest
  (`short_name` / `name`) when present
- One-click Run, Reload, Stop, and Open in Browser
- Preview opens in its own window, separate from settings, starting at
  standard iPhone size (390 × 844 points) and fitting your Mac screen
- **Add Device 2** opens a second preview alongside Device 1 for sync
  testing; each device has its own ID, storage and logins
- **Browser view** settings: Desktop, Mobile (390-point phone width with an
  iPhone browser identity) and Tablet (820 points)
- Each app keeps the same local port between launches, so its
  `localStorage`, IndexedDB and service worker persist like a real site
- **Clear App Data** wipes one device's local storage, IndexedDB, cache and
  service worker, then reloads it for a fresh test
- **Simulate Google Drive** (optional, off by default) fakes Google sign-in,
  the Google Picker and Drive file storage inside the runner, so sync flows
  can be tested without a real Google account. Simulated files are stored
  locally, shared between Device 1 and Device 2, and survive Clear App
  Data — just like real Drive would
- **Simulate Dexcom** (optional, off by default) fakes Dexcom Share sign-in
  and glucose readings locally; any login details are accepted for testing
  and no real Dexcom account is contacted
- Local static server with correct MIME types, SPA fallback for
  extensionless routes, and path-traversal protection
- Nothing leaves your Mac: the server listens on `127.0.0.1` only
- Closing the main window quits the app completely

## Install with Homebrew

```bash
brew install --cask stevegsy/tap/pwa-folder-runner
```

The app is ad-hoc signed and not notarised. If macOS blocks it the first
time, right-click the app in /Applications and choose **Open**.

## Build and install

Requires macOS 13 or later and the Xcode command line tools. No full Xcode
and no Apple Developer account needed.

1. Install the Xcode command line tools if you do not already have them:

   ```bash
   xcode-select --install
   ```

2. Download or clone the project:

   ```bash
   git clone https://github.com/SteveGSY/PWA-Folder-Runner.git
   cd PWA-Folder-Runner
   ```

3. Build the app:

   ```bash
   bash build-app.sh
   open "PWA Folder Runner.app"
   ```

4. Optional: drag **PWA Folder Runner.app** into **Applications** to keep
   it. If macOS complains the first time, right-click the app and choose
   **Open**. The app is ad-hoc signed for local use.

Or just run it from source without building an app bundle:

```bash
swift run
```

An example app is included in `ExampleApps/` — choose that folder in the
app to try it straight away.

## How to use

1. Click **Choose Folder…** and pick the folder containing your PWAs. Any
   subfolder with an `index.html` (up to three levels down) appears in the
   list.
2. Press **Run** beside an app. It opens in its own preview window at
   standard iPhone size, separate from the settings window.
3. Use **Browser view** to switch the preview between **Mobile**,
   **Tablet** and **Desktop**.
4. Turn on **Simulate Google Drive** and/or **Simulate Dexcom** in the
   sidebar if you want fake sign-ins and test data — no real accounts are
   contacted.
5. Click **Add Device 2** to open a second preview alongside the first for
   sync testing. Each device has its own storage and logins; simulated
   Drive is shared between them.
6. Use **Reload** to refresh a preview, **Clear App Data…** to wipe that
   device back to a fresh test, and **Stop** to stop serving the app.
7. Close the main window with the red X to quit completely.

No hosting, no uploading — everything stays on your Mac.

## Folder layout

```
MyApps/
  MyPWA/
    index.html
    manifest.webmanifest
    sw.js
  SomeOtherApp/
    index.html
```

The chosen folder itself is also listed if it directly contains an
`index.html`.

## How it works

- `AppModel` scans the chosen folder for `index.html` files and reads each
  app's manifest for a display name.
- `LocalServer` is a minimal HTTP/1.1 static file server built on
  `NWListener`, bound to `127.0.0.1`. Each app folder is assigned a stable
  port (remembered between launches), because the port is part of the web
  origin — a changing port would make the app lose its stored data. The
  server refuses paths that escape the app folder and falls back to
  `index.html` for SPA routes.
- Each device preview is a `WKWebView` with its own persistent data store,
  so Device 1 and Device 2 keep completely separate storage and logins.
- With Simulate Google Drive or Simulate Dexcom on, a script injected by
  the runner replaces those services' sign-in and API calls with local
  fakes. The PWA itself is unchanged and no real account is contacted.

## Notes

- One app runs at a time; pressing Run on another switches the server to
  that app's folder and its own stable port.
- Only `GET`/`HEAD` are served — this is for running PWAs, not hosting APIs.
- Simulated Google Drive and Dexcom are test fakes for development. This
  project is not affiliated with Google or Dexcom.

## Licence

MIT — see [LICENSE](LICENSE).
