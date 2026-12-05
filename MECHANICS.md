# pagecraft — mechanics sheet

Target: `pdf24-creator-installer.exe` (831 KB, x86 PE, MSVC, sha256 10df51d1…). Decompiled with the
built-in decompiler (no Ghidra), so every value below was checked against a second place: the string
or constant it reads, or the resource it drives.

## What the original is

It is a **web installer**: it downloads the real toolbox and runs it. The toolbox's tools are not
inside this file, so the tool values further down stay **estimated**. What *is* inside — its
appearance rules, colours, window, wording of amounts and its install flow — is listed here with
the function that holds it.

## Values read from the code

| Rule | Value | Where | Used in pagecraft |
|---|---|---|---|
| Appearance modes | 0 = light, 1 = dark, 2 = follow system (default) | `0x4045a0`: compares the mode string with `dark` (0x4839a0) → 1, else `light` (0x4839cc) → 0, otherwise 2 | Yes: same three modes, system by default |
| Appearance switches | `-dark`, `/dark` → dark; `-light`, `/light` → light (case-folded) | `0x4045a0`, strings 0x483988, 0x483994, 0x4839ac, 0x4839bc | Yes: same switches (also `--dark`/`--light`); apply to that run only, as in the original. A View › Appearance menu (remembered) is my addition |
| Page background | vertical gradient light-dark(#FFFFFF,#262626) → light-dark(#EEEEEE,#1C1C1C) | HTML resource 0x4beb70 (`-c-background-gradient`) | Yes: main area gradient; sidebar uses the end colour |
| Text colour | light-dark(#333333,#DDDDDD) | HTML resource 0x4beb70 | Yes |
| Amount wording | below 1 MiB (0x100000): `%.2f KB` of bytes × 1/1024; else `%.2f MB` of bytes × 1/1024²; negative → `?` | `0x402460`; formats 0x483618 / 0x483604; factor 0.0009765625 at 0x48b660 | Yes: file sizes in every tool list and the compress report (`SizeText`), self-tested |
| Per-processor builds | arm64, x64 or x86 chosen from `GetNativeSystemInfo` (9 = x64, 0 = x86, 12 = arm64) and `IsWow64Process2` native machine 0xAA64 | `0x401d40`, URLs 0x4832d8…0x4834b8 | Adapted: one universal app holding both Apple-chip (arm64) and Intel (x86_64) code |
| Window size | 800 × 500 at 96 dpi, scaled by screen dpi (`dpi × 0x320 / 96`, `dpi × 0x1F4 / 96`) | `0x4045a0` | **Not used**: that is the installer's single screen; pagecraft's 15-tool window stays 1120 × 740 (estimated) so three tool columns fit |
| Refresh timer | 100 ms | `0x4045a0` (timer 0x64) | Not needed (pagecraft has no download progress) |
| Install flow | 5 states: 1 start (licence + Express/Custom, button "install"), 2 done (button "close"), 3 downloading (progress, button "cancel"), 4 error ("errorWhileDownloading", button "tryAgain"), 5 starting (runs the download with `/FromSmallInstaller /SkipLicensePage`, plus ` /SILENT` for Express) | `0x403540` (jump table 0x403e50), strings 0x4837a8, 0x48378c, 0x483798, 0x4837b8, 0x483900, 0x483850, 0x4838ac | Not used: pagecraft is installed by dragging it to Applications |
| Language | `-lang=xx`, `/lang=xx`, or `-lang xx` / `/lang xx`; otherwise the system language | `0x404360`, strings 0x483950–0x48397c | Not used yet: pagecraft is English only |
| Right-to-left languages | ar, fa, he, iw, ur, ps, sd, ug, yi, dv | `0x4045a0`, strings 0x4839d8–0x483a20 | Not used (English only) |
| Licence text | German for `de`, English otherwise | `0x4045a0`, string 0x483a28, resources LICENSE_GERMAN.TXT / LICENSE_ENGLISH.TXT | Not used |

## Look (from the person's 18 reference pictures)

Dark, flat window 1440 × 900 pt: sidebar 232 pt (#171717) with line icons, counts and a ⌘K search; main area
#141414; tool lists in three columns with thin dividers (two lines on *All tools*, one line on group pages);
tool screens with a 64 pt header, dashed drop area and a 300 pt options panel (#181818); soft teal buttons
(#6CB6CA, dark text). Names and short descriptions follow the pictures word for word. The light theme
mirrors it in light greys (estimated). The sidebar logo stays the person's ram icon.

## Branding (from the person)

| Value | Setting | Source |
|---|---|---|
| App name | pagecraft | person's request |
| App icon | ram head on teal, drawn as a rounded Mac icon (824/1024 grid, 22.5% corners) | person's picture |
| Accent colour | teal #307887 (light) / #5BA3B2 (dark), matched to the icon | estimated |

## Colours not in the original (estimated)

Cards #FFFFFF / #2E2E2E, borders #DDDDDD / #3A3A3A, secondary text #6E6E6E / #9A9A9A.

## Feature list (from the person, round 4)

The person supplied the original's full feature list (11 groups, about 140 entries). pagecraft has 119 tools
in the same groups. Every listed feature has a tool except the ones below; where a format needs software macOS
lacks, the tool explains what to install.

| Left out or limited | Why |
|---|---|
| PDF to PDF/A | Making certified PDF/A needs colour profiles and font handling PDFKit can't produce; *Check PDF/A* reads and checks the basics instead |
| Set PDF viewer preferences | PDFKit can't write a PDF's viewer settings |
| UDF to PDF, OFD to PDF | No converter for these formats exists on macOS (not even LibreOffice) |
| PowerPoint, PPT, PPTX, XLS, Publisher, PUB, ODP, ODG to PDF | Work when the free LibreOffice is installed; macOS can't read them by itself |
| PS to PDF | Works when the free Ghostscript is installed; macOS 14+ removed its PostScript converter |
| PDF printer | macOS already has *Save as PDF*; pagecraft adds “Open in pagecraft” to the Print window's PDF menu |
| PDF reader | *View as PDF* opens PDFs and shows other files as PDFs |

Values chosen for the new tools are listed in mechanics.json, all marked estimated.

## Tools (all estimated — not inside the installer)

| Value | Setting |
|---|---|
| Tools | 15 in 5 groups: Combine & split, Optimize, Convert, Security, Edit |
| Page lists | `1-3, 5, 8-, last` |
| Rotate | 90° steps |
| Compress light | re-save pictures as JPEG, keep text |
| Compress balanced | 150 dpi, JPEG quality 0.7 |
| Compress strong | 96 dpi, JPEG quality 0.5 |
| Compress rule | never return a bigger file: falls back to light, then to the original bytes |
| Pictures to PDF | A4, 20 pt margin |
| PDF to pictures | 150 dpi, PNG or JPEG |
| Watermark | "CONFIDENTIAL", 64 pt, 25% opacity |
| Page numbers | "Page 1 of 9", 24 pt margin |
| Output | same folder as the first file, never overwrite |
| Window | 1120×740 pt, minimum 940×620 |
