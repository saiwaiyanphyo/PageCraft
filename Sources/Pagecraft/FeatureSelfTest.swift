import AppKit
import PDFKit
import UniformTypeIdentifiers
import Vision

/// `--selftest-features <folder>`: runs every tool on generated sample files.
enum FeatureSelfTest {
    static func samples(in dir: URL) throws -> [String: URL] {
        var s: [String: URL] = [:]
        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        func u(_ n: String) -> URL { dir.appendingPathComponent(n) }

        let lorem = (1...60).map { "Line \($0): Lorem ipsum dolor sit amet, write to alex@example.com or call +49 30 1234567." }.joined(separator: "\n")
        let text = NSMutableAttributedString(string: "Sample Report\n\n", attributes: [.font: NSFont.boldSystemFont(ofSize: 24)])
        text.append(TextLayout.plain("Name: ________________\nAgree [ ]\n\n" + lorem))
        try TextLayout.pdf([text], pageSize: PaperSize.a4.size, margin: 56, to: u("sample.pdf"))
        let t2 = NSMutableAttributedString(attributedString: text)
        t2.replaceCharacters(in: NSRange(location: 0, length: 6), with: "Revised")
        try TextLayout.pdf([t2], pageSize: PaperSize.a4.size, margin: 56, to: u("sample2.pdf"))
        s["pdf"] = u("sample.pdf"); s["pdf2"] = u("sample2.pdf")

        // pictures
        let g = CGContext(data: nil, width: 800, height: 600, bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        g.setFillColor(CGColor(red: 0.3, green: 0.4, blue: 0.5, alpha: 1)); g.fill(CGRect(x: 0, y: 0, width: 800, height: 600))
        g.setFillColor(.white); g.fill(CGRect(x: 150, y: 100, width: 500, height: 400))
        PDFOps.drawText("PAPER", in: g, at: CGPoint(x: 400, y: 300), font: NSFont.boldSystemFont(ofSize: 60), color: .black)
        let img = g.makeImage()!
        for (k, type) in [("png", UTType.png), ("jpg", .jpeg), ("heic", .heic), ("tiff", .tiff)] {
            if let d = PDFOps.encode(img, type: type) { try d.write(to: u("photo.\(k)")); s[k] = u("photo.\(k)") }
        }
        // two-frame TIFF
        if let dest = CGImageDestinationCreateWithURL(u("frames.tif") as CFURL, UTType.tiff.identifier as CFString, 2, nil) {
            CGImageDestinationAddImage(dest, img, nil); CGImageDestinationAddImage(dest, img, nil); CGImageDestinationFinalize(dest)
            s["tif"] = u("frames.tif")
        }
        try """
        <svg xmlns="http://www.w3.org/2000/svg" width="200" height="120" viewBox="0 0 200 120"><rect width="200" height="120" fill="#3a8"/><circle cx="100" cy="60" r="40" fill="#fff"/></svg>
        """.write(to: u("drawing.svg"), atomically: true, encoding: .utf8)
        s["svg"] = u("drawing.svg")

        // documents
        let doc = NSMutableAttributedString(string: "Word heading\n", attributes: [.font: NSFont.boldSystemFont(ofSize: 20)])
        doc.append(TextLayout.plain(lorem))
        for (ext, type) in [("docx", NSAttributedString.DocumentType.officeOpenXML), ("odt", .openDocument), ("rtf", .rtf), ("doc", .docFormat)] {
            let d = try doc.data(from: NSRange(location: 0, length: doc.length), documentAttributes: [.documentType: type])
            try d.write(to: u("document.\(ext)")); s[ext] = u("document.\(ext)")
        }
        try lorem.write(to: u("notes.txt"), atomically: true, encoding: .utf8); s["txt"] = u("notes.txt")
        try "# Title\n\nSome **bold** and *italic* text with `code`.\n\n- one\n- two\n\n| A | B |\n|---|---|\n| 1 | 2 |\n".write(to: u("readme.md"), atomically: true, encoding: .utf8)
        s["md"] = u("readme.md")
        try "<html><body><h1>Hello</h1><p>\(lorem.prefix(300))</p></body></html>".write(to: u("page.html"), atomically: true, encoding: .utf8)
        s["html"] = u("page.html")
        try "From: Alex <alex@example.com>\r\nTo: Sam <sam@example.com>\r\nSubject: =?utf-8?B?SGVsbG8gw5xiZXI=?=\r\nDate: Mon, 1 Jan 2026 10:00:00 +0000\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: quoted-printable\r\n\r\nHi Sam,=0A=0Athis is a test m=C3=A4il.\r\n"
            .write(to: u("mail.eml"), atomically: true, encoding: .utf8)
        s["eml"] = u("mail.eml")
        try "Name;Amount;City\nAlex;12.5;Berlin\n\"Sam, Jr.\";7;Paris\n".write(to: u("sheet.csv"), atomically: true, encoding: .utf8)
        s["csv"] = u("sheet.csv")
        let sheet = Tables.Sheet(name: "Data", rows: [["Name", "Amount"], ["Alex", "12.5"], ["Sam", "7"]])
        try Office.xlsx([sheet], to: u("sheet.xlsx")); s["xlsx"] = u("sheet.xlsx")
        try Office.ods([sheet], to: u("sheet.ods")); s["ods"] = u("sheet.ods")
        if let pdf = PDFDocument(url: u("sample.pdf")) { try ConvertFrom.epub(pdf, title: "Book", to: u("book.epub")); s["epub"] = u("book.epub") }
        try "%!PS\n/Helvetica findfont 24 scalefont setfont\n72 700 moveto (Hello PostScript) show\nshowpage\n".write(to: u("print.ps"), atomically: true, encoding: .utf8)
        s["ps"] = u("print.ps")
        try "fake".write(to: u("slides.pptx"), atomically: true, encoding: .utf8); s["pptx"] = u("slides.pptx")
        return s
    }

    static func defaults(_ tool: Tool) -> [String: String] {
        var v: [String: String] = [:]
        for o in tool.spec?.options ?? [] where !o.key.isEmpty { v[o.key] = o.value }
        switch tool {
        case .redact: v["terms"] = "Lorem"; v["emails"] = "1"
        case .searchPDFs: v["term"] = "Lorem"
        case .sign: v["how"] = "Type it"; v["typed"] = "Alex Example"
        case .bookmarks: v["list"] = "Start; 1"
        case .ocr: v["skip"] = "0"
        case .compressImages: v["max"] = "400"
        default: break
        }
        return v
    }

    static func inputs(_ tool: Tool, _ s: [String: URL]) -> [URL] {
        guard let spec = tool.spec else { return [] }
        switch spec.accepts {
        case .none: return []
        case .pdf: return spec.minFiles >= 2 ? [s["pdf"]!, s["pdf2"]!] : [s["pdf"]!]
        case .images: return [s["png"]!, s["jpg"]!, s["heic"]!]
        case .both: return spec.minFiles >= 2 ? [s["pdf"]!, s["png"]!] : [s["pdf"]!, s["png"]!]
        case .files(let exts):
            var picked: [URL] = []
            for e in exts {
                let key = e == "jpeg" ? "jpg" : e == "tif" ? "tif" : e == "heif" ? "heic" : e
                if let u = s[key], !picked.contains(u), u.pathExtension.lowercased() == e || (e == "tif" && u.pathExtension == "tif") {
                    picked.append(u)
                }
                if picked.count >= 3 { break }
            }
            if picked.isEmpty, exts.contains("xml"), let x = s["xml"] { picked = [x] }
            return picked
        }
    }

    static func run(in dir: URL) -> Bool {
        let fm = FileManager.default
        try? fm.removeItem(at: dir)
        let sampleDir = dir.appendingPathComponent("samples")
        let outDir = dir.appendingPathComponent("out")
        try? fm.createDirectory(at: outDir, withIntermediateDirectories: true)
        var s: [String: URL]
        do { s = try samples(in: sampleDir) } catch { print("FAIL  samples: \(error)"); return false }
        var passed = 0, failed = 0, skipped = 0
        let skip: Set<Tool> = [.printPDF, .webToPDF, .printMenu]
        // e-invoice first, so its XML can feed the readers
        let order = [Tool.eInvoice] + Tool.allCases.filter { $0 != .eInvoice }
        for tool in order {
            guard let spec = tool.spec, let run = spec.run else { continue }
            if skip.contains(tool) { print("SKIP  \(tool.rawValue)"); skipped += 1; continue }
            let files = inputs(tool, s)
            if spec.accepts != .none && files.count < spec.minFiles { print("SKIP  \(tool.rawValue) (no sample)"); skipped += 1; continue }
            let toolDir = outDir.appendingPathComponent(tool.rawValue)
            try? fm.createDirectory(at: toolDir, withIntermediateDirectories: true)
            let ctx = FeatureContext(tool: tool, files: files, folder: toolDir, values: defaults(tool))
            let start = Date()
            do {
                let outs = try run(ctx)
                var ok = outs.isEmpty ? ctx.report != nil : true
                var detail = ""
                for o in outs {
                    let size = PDFOps.fileSize(o)
                    if size <= 0 { ok = false; detail += " empty:\(o.lastPathComponent)" }
                    if o.pathExtension == "pdf" {
                        let pages = PDFDocument(url: o)?.pageCount ?? 0
                        if pages == 0 { ok = false; detail += " unreadable:\(o.lastPathComponent)" } else { detail += " \(o.lastPathComponent)(\(pages)p)" }
                    } else { detail += " \(o.lastPathComponent)(\(SizeText.format(size)))" }
                }
                if tool == .ocr, let o = outs.first(where: { $0.lastPathComponent.hasPrefix("photo") }) {
                    let text = PDFDocument(url: o)?.string ?? ""
                    if !text.contains("PAPER") { ok = false; detail += " OCR text missing" } else { detail += " (finds “PAPER”)" }
                }
                if tool == .qrCode, let png = outs.first(where: { $0.pathExtension == "png" }), let img = Images.load(png) {
                    let req = VNDetectBarcodesRequest()
                    try? VNImageRequestHandler(cgImage: img, options: [:]).perform([req])
                    let payload = req.results?.first?.payloadStringValue ?? ""
                    if payload != "https://example.com" { ok = false; detail += " QR doesn't scan (\(payload))" } else { detail += " (scans OK)" }
                }
                if tool == .eInvoice, let xml = outs.first(where: { $0.pathExtension == "xml" }) { s["xml"] = xml }
                let t = String(format: "%.1fs", Date().timeIntervalSince(start))
                let note = ctx.report.map { " — " + $0.replacingOccurrences(of: "\n", with: " | ").prefix(160) } ?? ""
                print("\(ok ? "PASS" : "FAIL")  \(tool.rawValue) [\(t)]\(detail)\(note)")
                if ok { passed += 1 } else { failed += 1 }
            } catch {
                let msg = error.localizedDescription
                // Missing optional software is reported, not a failure.
                let expected = msg.contains("LibreOffice") || msg.contains("Ghostscript") || (tool == .pdfToEInvoice && msg.contains("no e-invoice"))
                print("\(expected ? "NOTE" : "FAIL")  \(tool.rawValue): \(msg)")
                if expected { skipped += 1 } else { failed += 1 }
            }
        }
        print("\(passed) passed, \(failed) failed, \(skipped) skipped")
        print(failed == 0 ? "ALL PASSED" : "SOME FAILED")
        return failed == 0
    }
}
