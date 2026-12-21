# Browser Selector

English · [Simplified Chinese](README.zh-CN.md)

[![CI](https://github.com/wwts17/browser-selector/actions/workflows/ci.yml/badge.svg)](https://github.com/wwts17/browser-selector/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/wwts17/browser-selector)](https://github.com/wwts17/browser-selector/releases/latest)
[![License](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

**A native macOS bookmark manager and browser picker.** Open a work dashboard in a dedicated Chrome profile, send personal links to Safari, and pick a browser for everything else.

Use the bookmark library on its own, or make Browser Selector your default browser to handle links from Terminal and other apps.

## Features

- Search, organize and import bookmarks with nested folders and per-bookmark browser choices.
- Route incoming links by hostname or wildcard. Choose a browser whenever no rule matches.
- Select an existing Chrome or Brave profile and optionally open a private window.
- Open local HTML files, step through queued links, and save a link directly from the picker.
- Navigate by keyboard, switch between English and Simplified Chinese, and follow the system appearance or choose a theme.

## Screenshots

| Light · Standard browsing | Dark · Private browsing |
| --- | --- |
| ![Swift Documentation in the light picker with Chrome selected](docs/images/chooser-light.png) | ![Dark picker with the Brave Work profile selected for private browsing](docs/images/chooser-dark.png) |

## Requirements

- macOS 14 or later
- Xcode or Command Line Tools with Swift 6 for source builds
- At least one installed browser registered for HTTP and HTTPS

## Installation

### Download the universal app

1. Get the macOS ZIP and `SHA256SUMS.txt` from [Releases](https://github.com/wwts17/browser-selector/releases/latest). The same download supports Apple Silicon and Intel.
2. From the download directory, run `shasum -a 256 -c SHA256SUMS.txt` and check that the ZIP passes.
3. Extract the ZIP and move **Browser Selector** to Applications.

The app uses an ad hoc signature and has not been notarized by Apple. If macOS blocks the download, build from source below. If upgrading from a local development build, check your default browser and HTML associations after moving the app. The public build uses a new bundle identifier and retains the same local data directory.

### Build from source

Run these commands from the project directory. Quit any running copy before rebuilding.

```sh
./Scripts/build.sh
open "dist/Browser Selector.app"
```

The script builds for the current Mac and verifies the signature. Use `./Scripts/package.sh` for a universal ZIP and SHA-256 checksum. Move the app to its permanent location before setting it as your default.

## Getting started

1. Launch Browser Selector. On the first direct launch, choose **Set as Default** for web links and HTML files and confirm in macOS, or cancel to use just the bookmark library.
2. Press **⌘,** for General settings. A green check next to **BrowserSelector** identifies each active association. You can change **Web Links** and **HTML Files** here. macOS may switch both together. The app starts in Simplified Chinese. Set **Language** to **English** if needed.
3. Select **Test Link** to preview the picker with `https://example.com/`. Press **Esc** to cancel. To test the actual system association, run `open 'https://example.com/'` in Terminal.

To try the app once without changing system defaults, run the following from the project directory before moving the app.

```sh
open -a "$PWD/dist/Browser Selector.app" 'https://example.com/?demo=1#test'
open -a "$PWD/dist/Browser Selector.app" "$PWD/Examples/check.html"
```

To test the HTML association, double-click the [offline test page](Examples/check.html) in Finder.

Launching the app directly opens the library. Closing the window keeps the app running. Click the Dock icon to resume, or right-click it to search, add a bookmark or open settings. When launched only for incoming links, the picker exits after the queue is empty unless you open the main window.

## Bookmarks

Choose **File → Add Bookmark** to save an HTTP or HTTPS URL. An empty name uses the hostname. URLs containing a username or password are rejected. Choose **Ask Every Time** or set a browser, profile and browsing mode for this bookmark.

Click a title to open it. Click elsewhere on the row to select it. The row menu offers **Open With**, **Edit**, **Copy URL**, **Rename**, **Move** and **Delete**. Drag rows to reorder them or move them into folders when search is clear. Deleting a folder also deletes its contents after confirmation.

**Import** an HTML export from your browser using **File → Import Bookmarks**. Try the [sample bookmarks](Examples/bookmarks.html). Import runs locally, preserves nesting and order, merges matching folders and skips duplicate URLs within a folder. Existing titles and preferences stay intact. The original browser library is unchanged.

## Browser selection

The picker shows a bookmark title and destination, a website and path, or a file and directory. Hover over the heading to inspect the address with embedded credentials removed. Query parameters and fragments stay out of the compact preview and reach the selected browser intact.

- Click a browser or use the arrow keys and Return. The queue badge counts the items waiting **after** the current one. Escape skips just the current item.
- **Remember This Bookmark** affects only that bookmark. **Remember This Host** creates or updates a rule for incoming links. Both save after a successful handoff. Use **Open With** for a one-time override.
- For an incoming web link, the bookmark button opens the editor. Saving returns you to the same request.
- The gear opens settings. Close the main window or choose **Window → Choose Browser** to resume the picker.

### Profiles and private browsing

Chrome and Brave support explicit profile selection and private browsing. **Default** lets the browser choose its profile. Other browsers use their normal launch behavior and are disabled when private browsing is on.

If a profile is missing, right-click Chrome or Brave in the picker and choose **Manage Profiles**. Use **Import Profiles** to select the browser's `Local State` file when automatic access is restricted, or **Add Manually** to link an existing folder. Find **Profile Path** at `chrome://version` or `brave://version`. Enter only the final directory name, such as `Default` or `Profile 1`. Removing a link leaves the browser's profile on disk.

## Website rules

Rules apply to incoming web links. Bookmarks use their own preferences, including **Ask Every Time**. Local HTML files always prompt.

| Pattern | Matches |
| --- | --- |
| `example.com` | Only this exact host |
| `*.example.com` | Subdomains at any depth, excluding `example.com` |
| `*.dev.example.com` | More specific than `*.example.com` |
| `localhost` | All ports on this host |
| `127.0.0.1` or `::1` | Each IP address separately |

Exact matches win, then the longest matching wildcard. Matching ignores case, a trailing dot, scheme, port, path and query. Add both `example.com` and `*.example.com` to cover a domain and all its subdomains.

## Keyboard shortcuts

Shortcuts are local to the app. **Help → Keyboard Shortcuts** lists them in both interface languages.

| Keys | Action |
| --- | --- |
| ⌘1–4 / ⌘, | Switch pages / open settings |
| Tab / ⇧Tab | Cycle focus forward / backward |
| ↑ ↓ / ← → | Select items / collapse or expand folders |
| ⌘F / Esc | Search bookmarks / clear search |
| ↩ / ⌥↩ | Open selection / choose another browser |
| ⌘N / ⇧⌘N / ⇧⌘O | Add bookmark / new folder / import HTML |
| ⌘E / ⇧↩ or F2 | Edit / rename the selected item |
| ⌘C / ⌘⌫ | Copy URL / confirm deletion |
| Arrow keys then ↩ / 1–9 | Choose a browser / open by position |
| ⌘D / Esc in the picker | Save the incoming web link / cancel this item |
| ⌘M / ⌘H / ⌘W / ⌘Q | Minimize / hide / close window / quit |

## Privacy and data storage

Browser Selector stores data in `~/Library/Application Support/BrowserSelector/`. Back up both files together.

| File | Contents |
| --- | --- |
| `bookmarks.json` | Folders, saved URLs and per-bookmark choices |
| `settings.json` | Language, appearance, rules, manual profile links and previous default apps |

The app reads local profile metadata for discovery. It keeps no browsing history and uploads no bookmarks or settings. Saved bookmark URLs can include query parameters. Treat your backups as private.

## Development

The project uses Swift Package Manager, AppKit and SwiftUI with no third-party dependencies. Run `swift test` from the project root. Tests cover routing, storage, imports, presentation, menus, translation keys, format placeholders and repository language conventions.

Use English for code, comments, examples and commit messages. Keep translations in `Resources/*.lproj` and internationalization fixtures in `Tests/SelectorCoreTests/i18n`. Update both READMEs when behavior changes.

To refresh the screenshots using a public test link and sample profiles, run the following on a Mac with Chrome, Brave and Safari installed in `/Applications`.

```sh
BROWSER_SELECTOR_SCREENSHOTS="$PWD/docs/images" swift test --filter compactChooserLayout
```

## Troubleshooting

- **A link bypasses the picker.** Check **Web Links** in General, then website rules and bookmark preferences. For GitHub CLI, check `GH_BROWSER`, `BROWSER` and `gh config get browser`. Explicit browser launches, in-browser navigation, embedded web views and universal links handled by another app can bypass the default browser.
- **A browser or profile is unavailable.** Refresh General settings and Profiles. Fix or disable stale rules. If a private launch fails, the picker lets you choose again without silently switching to a standard window.
- **Restore defaults or uninstall.** In General, restore Web Links and HTML Files separately before removing the app. If the previous app is unavailable, select another default browser in System Settings. For HTML files, use Finder's **Get Info → Open with → Change All**.

## Project

[Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [MIT License](LICENSE)
