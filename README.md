<div align="center">
  <img src="Resources/icon.png" alt="pagecraft logo" width="160">

  # pageCraft

  **119 PDF tools. One window. Nothing leaves your Mac.**

  [![platform](https://img.shields.io/badge/platform-macOS%2013.4+-blue)](#)
  [![license](https://img.shields.io/badge/license-MIT-green)](LICENSE)
  [![swift](https://img.shields.io/badge/built%20with-Swift%20%26%20Go-orange)](#)

</div>

---

Pagecraft is a native Mac app that brings every PDF task you'd normally hop between five
different websites for into a single, fast, offline toolbox. Merge, split, sign, redact, OCR,
fill forms, make invoices, and convert to and from Word, Excel, PowerPoint, images and more —
all processed locally. Nothing is uploaded, except the Webpage‑to‑PDF tool, which has to load
the page you're converting.

## Install

**Requirements:** macOS 13.4 or later.

1. Download the latest `pagecraft-<version>.dmg` from [Releases](../../releases).
2. Open it and drag **pagecraft** into **Applications**.
3. The app isn't notarized by Apple, so macOS blocks the first launch. Open it once and click
   **Done**, then go to **System Settings › Privacy & Security** and click **Open Anyway**.
   On macOS 14 and older you can right‑click the app and choose **Open** instead.
   After that it opens normally.

### Build it yourself

```sh
xcode-select --install   # if you don't already have the command-line tools
sh build.sh               # builds build/pagecraft.app (Apple-chip & Intel)
sh make-dmg.sh             # optional: packages it into a ready-to-install .dmg
```

**Optional helpers:** [LibreOffice](https://www.libreoffice.org) (for PowerPoint, Excel and
Publisher conversions) and Ghostscript — `brew install ghostscript` — (for PostScript files).

## Features

119 tools across eleven groups:

| Group | What's in it |
|---|---|
| **Create** | Blank/written PDFs, scan with camera, straighten scans, webpage → PDF, photo collages, cards, fillable forms, job applications, QR codes |
| **Invoices** | Invoices, visual invoices, e‑invoices (EN 16931), convert PDF ↔ e‑invoice, validate e‑invoices |
| **Edit** | Edit, annotate, fill & create fillable forms, overlay, crop, resize pages, watermark, page numbers, document info |
| **Organize** | Merge, split, rearrange, extract/remove pages, rotate, assemble, N‑up, print, booklets, posters, bookmarks, extract images/text |
| **Optimize & repair** | Compress, grayscale, invert colors, optimize for web, OCR scanned text, repair, rasterize, flatten |
| **Security & privacy** | Password protect/unlock, sign, redact, strip metadata, generate passwords |
| **View & check** | View, compare, search across PDFs, check PDF/A, verify signatures |
| **Convert to PDF** | Word, PowerPoint, Excel, Publisher, images (JPG/PNG/WebP/HEIC/SVG/TIFF), text, RTF, EPUB, PostScript, Markdown, e‑mail, HTML |
| **Convert from PDF** | PDF → Word, PowerPoint, Excel, images, ODT/ODS/ODP, RTF, EPUB, HTML, Markdown |
| **Convert images** | Compress images, HEIC/WebP/SVG → JPG or PNG |
| **Desktop** | Print from the menu bar |

Follows your system's light/dark appearance automatically (or set it manually in
**View › Appearance**).

See [MECHANICS.md](MECHANICS.md) for the exact rules and values the app uses under the hood.

## Command-line options

| Flag | Effect |
|---|---|
| `-dark` / `-light` | Force an appearance for this run |
| `--selftest <folder>` | Test the first fifteen tools on sample files |
| `--selftest-features <folder>` | Test every other tool on generated sample files |
| `--screenshot <file.png>` | Save a picture of the window and quit |

## License

[MIT](LICENSE) © Sai Wai Yan
