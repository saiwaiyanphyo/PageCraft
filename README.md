<div align="center">
  <img src="Resources/icon.png" alt="pagecraft logo" width="220">
</div>

# pagecraft

A Mac app with 15 PDF tools in one window: merge, split, organize pages, extract, remove, rotate,
compress, pictures to PDF, PDF to pictures, PDF to text, add or remove a password, watermark,
page numbers and document info. Everything runs on your Mac; nothing is uploaded.

## Build

Needs macOS 13.4 or later and Apple's command-line tools (`xcode-select --install`).

```sh
sh build.sh
```

This makes `build/pagecraft.app` (works on Apple-chip and Intel Macs). Drag it into Applications.

To make an installer disk image, run `sh make-dmg.sh`: it writes `build/pagecraft.dmg`.
The app isn't notarized by Apple, so the first time, right-click pagecraft in Applications and choose Open.

## Options

- `-dark` / `-light` — force an appearance for this run (otherwise it follows the system, or View › Appearance)
- `--selftest <folder>` — run every tool on sample files
- `--screenshot <file.png>` — save a picture of the window and quit

See `MECHANICS.md` for the values and rules the app uses.
