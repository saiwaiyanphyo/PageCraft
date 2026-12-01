<div align="center">
  <img src="Resources/icon.png" alt="pagecraft logo" width="220">
</div>

# pagecraft

A Mac app with 119 PDF tools in one window, in eleven groups: Create, Invoices, Edit, Organize,
Optimize & repair, Security & privacy, View & check, Convert to PDF, Convert from PDF, Convert images
and Desktop. It merges, splits, edits, annotates, fills forms, signs, redacts, recognises text in scans
(OCR), compares, creates invoices and e-invoices (EN 16931), and converts between PDF and Word,
OpenDocument, Excel, PowerPoint, EPUB, Markdown, HTML, e-mail and picture formats. Everything runs on
your Mac; nothing is uploaded (except Webpage to PDF, which loads the page).

Optional helpers: [LibreOffice](https://www.libreoffice.org) for PowerPoint, XLS and Publisher files,
and Ghostscript (`brew install ghostscript`) for PostScript.

## Build

Needs macOS 13.4 or later and Apple's command-line tools (`xcode-select --install`).

```sh
sh build.sh
```

This makes `build/pagecraft.app` (works on Apple-chip and Intel Macs). Drag it into Applications.

To make a ready-to-install disk image, run `sh make-dmg.sh`: it builds the app and writes
`build/pagecraft-<version>.dmg`, which opens on a window with the app, an arrow and the Applications folder.
The app isn't notarized by Apple (that needs a paid Apple Developer account), so the first time it opens
macOS blocks it: open it once, then click **Open Anyway** in System Settings › Privacy & Security.
On macOS 14 and older, right-click the app and choose Open instead. After that it opens normally.

## Options

- `-dark` / `-light` — force an appearance for this run (otherwise it follows the system, or View › Appearance)
- `--selftest <folder>` — test the first fifteen tools on sample files
- `--selftest-features <folder>` — test every other tool on generated sample files
- `--screenshot <file.png>` — save a picture of the window and quit

See `MECHANICS.md` for the values and rules the app uses.
