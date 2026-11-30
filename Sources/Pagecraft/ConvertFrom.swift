import AppKit
import PDFKit
import UniformTypeIdentifiers

enum ConvertFrom {
    enum Target: String, CaseIterable {
        case docx = "Word (.docx)", odt = "OpenDocument text (.odt)", rtf = "Rich text (.rtf)", txt = "Plain text (.txt)"
        case html = "Web page (.html)", md = "Markdown (.md)", epub = "E-book (.epub)"
        case xlsx = "Excel (.xlsx)", ods = "OpenDocument spreadsheet (.ods)"
        case pptx = "PowerPoint (.pptx)", odp = "OpenDocument presentation (.odp)"
        case jpg = "JPG pictures", png = "PNG pictures", tiff = "TIFF (all pages in one file)", svg = "SVG (one per page)"
    }

    static func spec(_ title: String, _ sub: String, _ target: Target?, _ symbol: String) -> FeatureSpec {
        var opts: [OptionSpec] = []
        if target == nil { opts.append(.choice("target", "Convert to", Target.allCases.map(\.rawValue))) }
        let t = target
        let pictures: [Target] = [.jpg, .png, .tiff, .svg, .pptx, .odp]
        if t == nil || pictures.contains(t!) {
            var dpi = OptionSpec.number("dpi", "Picture quality", 150, 72, 600, step: 25, unit: "dpi")
            if t == nil { dpi = dpi.when("target", Target.jpg.rawValue, Target.png.rawValue, Target.tiff.rawValue,
                                         Target.svg.rawValue, Target.pptx.rawValue, Target.odp.rawValue) }
            opts.append(dpi)
        }
        if t == nil || [.docx, .odt, .rtf, .html, .epub, .md].contains(t!) {
            var hint = OptionSpec.info("Text, fonts and paragraphs come across; exact layout and pictures don't. For scans, run PDF OCR first.")
            if t == nil { hint = hint.when("target", Target.docx.rawValue, Target.odt.rawValue, Target.rtf.rawValue,
                                           Target.html.rawValue, Target.epub.rawValue, Target.md.rawValue) }
            opts.append(hint)
        }
        if t == nil || [.xlsx, .ods].contains(t!) {
            var hint = OptionSpec.info("Each page becomes a sheet; columns are found where the text has wide gaps.")
            if t == nil { hint = hint.when("target", Target.xlsx.rawValue, Target.ods.rawValue) }
            opts.append(hint)
        }
        if t == nil || [.pptx, .odp].contains(t!) {
            var hint = OptionSpec.info("Each page becomes a slide showing the page as a picture.")
            if t == nil { hint = hint.when("target", Target.pptx.rawValue, Target.odp.rawValue) }
            opts.append(hint)
        }
        return FeatureSpec(title: title, subtitle: sub, symbol: symbol, color: Palette.convertFrom, categories: [.convertFrom],
                           action: "Convert", options: opts, run: { c in
            let target = t ?? Target(rawValue: c.s("target")) ?? .docx
            return try c.each { f in try convert(f, to: target, c) }
        })
    }

    static let specs: [Tool: FeatureSpec] = [
        .convertFromPDF: spec("Convert PDF to …", "Pick any format: Word, Excel, pictures and more", nil, "arrow.up.doc"),
        .pdfToWord: spec("PDF to Word", "Editable Word documents from PDF", .docx, "doc.richtext"),
        .pdfToPowerPoint: spec("PDF to PowerPoint", "One slide per page", .pptx, "play.rectangle"),
        .pdfToExcel: spec("PDF to Excel", "Tables and lists into a spreadsheet", .xlsx, "tablecells"),
        .pdfToJPG: spec("PDF to JPG", "Every page as a JPG picture", .jpg, "photo"),
        .pdfToPNG: spec("PDF to PNG", "Every page as a PNG picture", .png, "photo"),
        .pdfToSVG: spec("PDF to SVG", "Every page as an SVG file", .svg, "scribble.variable"),
        .pdfToTIFF: spec("PDF to TIFF", "All pages in one TIFF file", .tiff, "photo.stack"),
        .pdfToDOCX: spec("PDF to DOCX", "Word documents from PDF", .docx, "doc.richtext"),
        .pdfToPPTX: spec("PDF to PPTX", "PowerPoint slides from PDF", .pptx, "play.rectangle"),
        .pdfToXLSX: spec("PDF to XLSX", "Excel sheets from PDF", .xlsx, "tablecells"),
        .pdfToODT: spec("PDF to ODT", "OpenDocument text from PDF", .odt, "doc.text"),
        .pdfToODS: spec("PDF to ODS", "OpenDocument spreadsheets from PDF", .ods, "tablecells"),
        .pdfToODP: spec("PDF to ODP", "OpenDocument presentations from PDF", .odp, "play.rectangle"),
        .pdfToRTF: spec("PDF to RTF", "Rich text from PDF", .rtf, "doc.richtext"),
        .pdfToEPUB: spec("PDF to EPUB", "An e-book from a PDF", .epub, "book.closed"),
        .pdfToHTML: spec("PDF to HTML", "A web page from a PDF", .html, "chevron.left.forwardslash.chevron.right"),
        .pdfToMarkdown: spec("PDF to Markdown", "Markdown text from PDF, with headings", .md, "number.square"),
    ]

    static func convert(_ f: URL, to t: Target, _ c: FeatureContext) throws -> [URL] {
        let doc = try PDFOps.open(f)
        let dpi = CGFloat(max(72, c.n("dpi") == 0 ? 150 : c.n("dpi")))
        switch t {
        case .docx, .odt, .rtf, .html:
            let text = attributed(doc)
            let (type, ext): (NSAttributedString.DocumentType, String) =
                t == .docx ? (.officeOpenXML, "docx") : t == .odt ? (.openDocument, "odt") : t == .rtf ? (.rtf, "rtf") : (.html, "html")
            let data: Data = try Main.run {
                try text.data(from: NSRange(location: 0, length: text.length),
                              documentAttributes: [.documentType: type, .title: PDFOps.baseName(f)])
            }
            let out = c.out(for: f, "", ext); try data.write(to: out); return [out]
        case .txt:
            let out = c.out(for: f, "", "txt")
            try PDFOps.extractText(f, to: out); return [out]
        case .md:
            let out = c.out(for: f, "", "md")
            try markdown(doc).write(to: out, atomically: true, encoding: .utf8); return [out]
        case .epub:
            let out = c.out(for: f, "", "epub")
            try epub(doc, title: PDFOps.baseName(f), to: out); return [out]
        case .xlsx, .ods:
            let sheets = (0..<doc.pageCount).map { i in Tables.Sheet(name: "Page \(i + 1)", rows: rows(doc.page(at: i)?.string ?? "")) }
            let out = c.out(for: f, "", t == .xlsx ? "xlsx" : "ods")
            if t == .xlsx { try Office.xlsx(sheets, to: out) } else { try Office.ods(sheets, to: out) }
            return [out]
        case .pptx, .odp:
            var slides: [(Data, CGSize)] = []
            for i in 0..<doc.pageCount {
                guard let p = doc.page(at: i), let img = PDFOps.render(p, scale: dpi / 72),
                      let jpeg = PDFOps.encode(img, type: .jpeg, quality: 0.85) else { continue }
                slides.append((jpeg, PDFOps.displaySize(p)))
            }
            let out = c.out(for: f, "", t == .pptx ? "pptx" : "odp")
            if t == .pptx { try Office.pptx(slides, to: out) } else { try Office.odp(slides, to: out) }
            return [out]
        case .jpg, .png:
            return try PDFOps.pdfToImages(f, format: t == .jpg ? .jpeg : .png, dpi: Int(dpi), outDir: c.folder)
        case .tiff:
            let out = c.out(for: f, "", "tiff")
            guard let dest = CGImageDestinationCreateWithURL(out as CFURL, UTType.tiff.identifier as CFString, doc.pageCount, nil) else {
                throw PDFOpError.writeFailed(out.lastPathComponent)
            }
            for i in 0..<doc.pageCount {
                if let p = doc.page(at: i), let img = PDFOps.render(p, scale: dpi / 72) {
                    CGImageDestinationAddImage(dest, img, [kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFCompression: 5],
                                                           kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi] as CFDictionary)
                }
            }
            guard CGImageDestinationFinalize(dest) else { throw PDFOpError.writeFailed(out.lastPathComponent) }
            return [out]
        case .svg:
            var outs: [URL] = []
            for i in 0..<doc.pageCount {
                guard let p = doc.page(at: i), let img = PDFOps.render(p, scale: dpi / 72),
                      let png = PDFOps.encode(img, type: .png) else { continue }
                let s = PDFOps.displaySize(p)
                let svg = """
                <?xml version="1.0" encoding="UTF-8"?>
                <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="\(Num.text(Double(s.width)))pt" height="\(Num.text(Double(s.height)))pt" viewBox="0 0 \(Num.text(Double(s.width))) \(Num.text(Double(s.height)))">
                <image width="\(Num.text(Double(s.width)))" height="\(Num.text(Double(s.height)))" xlink:href="data:image/png;base64,\(png.base64EncodedString())"/>
                </svg>
                """
                let out = c.out(for: f, " - page \(i + 1)", "svg")
                try svg.write(to: out, atomically: true, encoding: .utf8); outs.append(out)
            }
            return outs
        }
    }

    /// The document's text with fonts, page after page.
    static func attributed(_ doc: PDFDocument) -> NSAttributedString {
        let all = NSMutableAttributedString()
        for i in 0..<doc.pageCount {
            guard let p = doc.page(at: i) else { continue }
            if let a = p.attributedString { all.append(a) } else if let s = p.string { all.append(NSAttributedString(string: s)) }
            if i < doc.pageCount - 1 { all.append(NSAttributedString(string: "\n\n")) }
        }
        return all
    }

    /// Rows and columns from page text: columns are split at tabs or wide gaps.
    static func rows(_ text: String) -> [[String]] {
        text.components(separatedBy: .newlines).compactMap { line in
            let t = line.trimmingCharacters(in: .whitespaces)
            guard !t.isEmpty else { return nil }
            return t.components(separatedBy: "\t").flatMap { $0.components(separatedBy: "   ") }
                .flatMap { part in part.replacingOccurrences(of: "\\s{2,}", with: "\u{1F}", options: .regularExpression)
                    .components(separatedBy: "\u{1F}") }
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }
    }

    static func markdown(_ doc: PDFDocument) -> String {
        var sizes: [CGFloat: Int] = [:]
        var lines: [(String, CGFloat, Bool)] = []
        for i in 0..<doc.pageCount {
            guard let a = doc.page(at: i)?.attributedString else { continue }
            let ns = a.string as NSString
            var loc = 0
            while loc < ns.length {
                let r = ns.lineRange(for: NSRange(location: loc, length: 0))
                let text = ns.substring(with: r).trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty {
                    let font = a.attribute(.font, at: r.location, effectiveRange: nil) as? NSFont
                    let size = (font?.pointSize ?? 11).rounded()
                    let bold = font.map { NSFontManager.shared.traits(of: $0).contains(.boldFontMask) } ?? false
                    sizes[size, default: 0] += text.count
                    lines.append((text, size, bold))
                }
                loc = NSMaxRange(r)
            }
            lines.append(("", 0, false))
        }
        let body = sizes.max { $0.value < $1.value }?.key ?? 11
        var out: [String] = []
        for (text, size, bold) in lines {
            if text.isEmpty { out.append(""); continue }
            if size >= body * 1.6 { out += ["", "# " + text, ""] }
            else if size >= body * 1.25 { out += ["", "## " + text, ""] }
            else if size > body * 1.05 || (bold && text.count < 80) { out += ["", "### " + text, ""] }
            else if let f = text.first, "•●▪◦–-".contains(f) { out.append("- " + text.dropFirst().trimmingCharacters(in: .whitespaces)) }
            else { out.append(text) }
        }
        return out.joined(separator: "\n").replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
    }

    static func epub(_ doc: PDFDocument, title: String, to out: URL) throws {
        var files: [(String, Data)] = [("mimetype", Data("application/epub+zip".utf8))]
        files.append(("META-INF/container.xml", Data("""
        <?xml version="1.0" encoding="UTF-8"?>
        <container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>
        """.utf8)))
        var manifest = "", spine = "", nav = ""
        for i in 0..<doc.pageCount {
            let text = doc.page(at: i)?.string ?? ""
            let paras = text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                .map { "<p>\(XML.escape($0))</p>" }.joined(separator: "\n")
            let name = "page\(i + 1).xhtml"
            files.append(("OEBPS/" + name, Data("""
            <?xml version="1.0" encoding="UTF-8"?>
            <html xmlns="http://www.w3.org/1999/xhtml"><head><title>Page \(i + 1)</title></head><body>\(paras)</body></html>
            """.utf8)))
            manifest += "<item id=\"p\(i + 1)\" href=\"\(name)\" media-type=\"application/xhtml+xml\"/>"
            spine += "<itemref idref=\"p\(i + 1)\"/>"
            nav += "<li><a href=\"\(name)\">Page \(i + 1)</a></li>"
        }
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]
        files.append(("OEBPS/nav.xhtml", Data("""
        <?xml version="1.0" encoding="UTF-8"?>
        <html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops"><head><title>Contents</title></head><body><nav epub:type="toc"><ol>\(nav)</ol></nav></body></html>
        """.utf8)))
        files.append(("OEBPS/content.opf", Data("""
        <?xml version="1.0" encoding="UTF-8"?>
        <package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="uid"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:identifier id="uid">urn:uuid:\(UUID().uuidString)</dc:identifier><dc:title>\(XML.escape(title))</dc:title><dc:language>en</dc:language><meta property="dcterms:modified">\(f.string(from: Date()))</meta></metadata><manifest><item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>\(manifest)</manifest><spine>\(spine)</spine></package>
        """.utf8)))
        try Zip.write(files, to: out)
    }
}

/// Minimal Office Open XML and OpenDocument packages.
enum Office {
    static func cellRef(_ col: Int, _ row: Int) -> String {
        var n = col + 1, s = ""
        while n > 0 { let r = (n - 1) % 26; s = String(UnicodeScalar(65 + r)!) + s; n = (n - 1) / 26 }
        return s + String(row)
    }

    static func sheetNames(_ sheets: [Tables.Sheet]) -> [String] {
        var used = Set<String>()
        return sheets.map { s in
            var name = String(s.name.filter { !"[]:*?/\\".contains($0) }.prefix(28))
            if name.isEmpty { name = "Sheet" }
            var n = 2, candidate = name
            while used.contains(candidate.lowercased()) { candidate = "\(name) \(n)"; n += 1 }
            used.insert(candidate.lowercased()); return candidate
        }
    }

    static func number(_ s: String) -> Double? {
        guard s.range(of: "^-?[0-9]+([.,][0-9]+)?$", options: .regularExpression) != nil else { return nil }
        return Num.parse(s)
    }

    static func xlsx(_ sheets: [Tables.Sheet], to out: URL) throws {
        let names = sheetNames(sheets)
        var files: [(String, Data)] = []
        var overrides = "", sheetList = "", rels = ""
        for (k, s) in sheets.enumerated() {
            var rows = ""
            for (r, row) in s.rows.enumerated() {
                rows += "<row r=\"\(r + 1)\">"
                for (c, v) in row.enumerated() {
                    if let d = number(v) { rows += "<c r=\"\(cellRef(c, r + 1))\"><v>\(d)</v></c>" }
                    else { rows += "<c r=\"\(cellRef(c, r + 1))\" t=\"inlineStr\"><is><t xml:space=\"preserve\">\(XML.escape(v))</t></is></c>" }
                }
                rows += "</row>"
            }
            files.append(("xl/worksheets/sheet\(k + 1).xml", Data("""
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>\(rows)</sheetData></worksheet>
            """.utf8)))
            overrides += "<Override PartName=\"/xl/worksheets/sheet\(k + 1).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>"
            sheetList += "<sheet name=\"\(XML.escape(names[k]))\" sheetId=\"\(k + 1)\" r:id=\"rId\(k + 1)\"/>"
            rels += "<Relationship Id=\"rId\(k + 1)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet\(k + 1).xml\"/>"
        }
        files.append(("[Content_Types].xml", Data("""
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>\(overrides)</Types>
        """.utf8)))
        files.append(("_rels/.rels", Data("""
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>
        """.utf8)))
        files.append(("xl/workbook.xml", Data("""
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>\(sheetList)</sheets></workbook>
        """.utf8)))
        files.append(("xl/_rels/workbook.xml.rels", Data("""
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\(rels)</Relationships>
        """.utf8)))
        try Zip.write(files, to: out)
    }

    static let odfNS = "xmlns:office=\"urn:oasis:names:tc:opendocument:xmlns:office:1.0\" xmlns:style=\"urn:oasis:names:tc:opendocument:xmlns:style:1.0\" xmlns:text=\"urn:oasis:names:tc:opendocument:xmlns:text:1.0\" xmlns:table=\"urn:oasis:names:tc:opendocument:xmlns:table:1.0\" xmlns:draw=\"urn:oasis:names:tc:opendocument:xmlns:drawing:1.0\" xmlns:fo=\"urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0\" xmlns:xlink=\"http://www.w3.org/1999/xlink\" xmlns:svg=\"urn:oasis:names:tc:opendocument:xmlns:svg-compatible:1.0\" xmlns:presentation=\"urn:oasis:names:tc:opendocument:xmlns:presentation:1.0\""

    static func manifest(_ mime: String, _ extra: [(String, String)]) -> Data {
        var s = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<manifest:manifest xmlns:manifest=\"urn:oasis:names:tc:opendocument:xmlns:manifest:1.0\" manifest:version=\"1.2\">"
        s += "<manifest:file-entry manifest:full-path=\"/\" manifest:version=\"1.2\" manifest:media-type=\"\(mime)\"/>"
        for (path, type) in [("content.xml", "text/xml"), ("styles.xml", "text/xml")] + extra {
            s += "<manifest:file-entry manifest:full-path=\"\(path)\" manifest:media-type=\"\(type)\"/>"
        }
        return Data((s + "</manifest:manifest>").utf8)
    }

    static func ods(_ sheets: [Tables.Sheet], to out: URL) throws {
        let mime = "application/vnd.oasis.opendocument.spreadsheet"
        let names = sheetNames(sheets)
        var body = ""
        for (k, s) in sheets.enumerated() {
            body += "<table:table table:name=\"\(XML.escape(names[k]))\">"
            let cols = max(1, s.rows.map(\.count).max() ?? 1)
            body += "<table:table-column table:number-columns-repeated=\"\(cols)\"/>"
            for row in s.rows {
                body += "<table:table-row>"
                for v in row {
                    if let d = number(v) { body += "<table:table-cell office:value-type=\"float\" office:value=\"\(d)\"><text:p>\(XML.escape(v))</text:p></table:table-cell>" }
                    else { body += "<table:table-cell office:value-type=\"string\"><text:p>\(XML.escape(v))</text:p></table:table-cell>" }
                }
                body += "</table:table-row>"
            }
            if s.rows.isEmpty { body += "<table:table-row><table:table-cell/></table:table-row>" }
            body += "</table:table>"
        }
        let content = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<office:document-content \(odfNS) office:version=\"1.2\"><office:body><office:spreadsheet>\(body)</office:spreadsheet></office:body></office:document-content>"
        let styles = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<office:document-styles \(odfNS) office:version=\"1.2\"/>"
        try Zip.write([("mimetype", Data(mime.utf8)), ("content.xml", Data(content.utf8)), ("styles.xml", Data(styles.utf8)),
                       ("META-INF/manifest.xml", manifest(mime, []))], to: out)
    }

    static func odp(_ slides: [(Data, CGSize)], to out: URL) throws {
        let mime = "application/vnd.oasis.opendocument.presentation"
        guard let first = slides.first else { throw PDFOpError.noPages }
        let w = 28.0, h = w * Double(first.1.height / max(first.1.width, 1))
        var pages = "", files: [(String, Data)] = [], extra: [(String, String)] = []
        for (k, (jpeg, size)) in slides.enumerated() {
            let name = "Pictures/page\(k + 1).jpg"
            files.append((name, jpeg)); extra.append((name, "image/jpeg"))
            let s = min(w / Double(size.width), h / Double(size.height))
            let iw = Double(size.width) * s, ih = Double(size.height) * s
            pages += "<draw:page draw:name=\"page\(k + 1)\" draw:master-page-name=\"Default\"><draw:frame svg:x=\"\(String(format: "%.3f", (w - iw) / 2))cm\" svg:y=\"\(String(format: "%.3f", (h - ih) / 2))cm\" svg:width=\"\(String(format: "%.3f", iw))cm\" svg:height=\"\(String(format: "%.3f", ih))cm\"><draw:image xlink:href=\"\(name)\" xlink:type=\"simple\" xlink:show=\"embed\" xlink:actuate=\"onLoad\"/></draw:frame></draw:page>"
        }
        let content = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<office:document-content \(odfNS) office:version=\"1.2\"><office:body><office:presentation>\(pages)</office:presentation></office:body></office:document-content>"
        let styles = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<office:document-styles \(odfNS) office:version=\"1.2\"><office:automatic-styles><style:page-layout style:name=\"PM1\"><style:page-layout-properties fo:margin-top=\"0cm\" fo:margin-bottom=\"0cm\" fo:margin-left=\"0cm\" fo:margin-right=\"0cm\" fo:page-width=\"\(String(format: "%.3f", w))cm\" fo:page-height=\"\(String(format: "%.3f", h))cm\" style:print-orientation=\"\(w > h ? "landscape" : "portrait")\"/></style:page-layout></office:automatic-styles><office:master-styles><style:master-page style:name=\"Default\" style:page-layout-name=\"PM1\"/></office:master-styles></office:document-styles>"
        try Zip.write([("mimetype", Data(mime.utf8)), ("content.xml", Data(content.utf8)), ("styles.xml", Data(styles.utf8)),
                       ("META-INF/manifest.xml", manifest(mime, extra))] + files, to: out)
    }

    static func pptx(_ slides: [(Data, CGSize)], to out: URL) throws {
        guard let first = slides.first else { throw PDFOpError.noPages }
        let ns = "xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\" xmlns:p=\"http://schemas.openxmlformats.org/presentationml/2006/main\""
        let rel = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        let head = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
        let cx = 12_192_000
        let cy = min(51_206_400, max(914_400, Int(Double(cx) * Double(first.1.height / max(first.1.width, 1)))))
        let emptyTree = "<p:spTree><p:nvGrpSpPr><p:cNvPr id=\"1\" name=\"\"/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr><a:xfrm><a:off x=\"0\" y=\"0\"/><a:ext cx=\"0\" cy=\"0\"/><a:chOff x=\"0\" y=\"0\"/><a:chExt cx=\"0\" cy=\"0\"/></a:xfrm></p:grpSpPr>"
        var files: [(String, Data)] = []
        var overrides = "", ids = "", presRels = ""
        presRels += "<Relationship Id=\"rId1\" Type=\"\(rel)/slideMaster\" Target=\"slideMasters/slideMaster1.xml\"/>"
        presRels += "<Relationship Id=\"rId2\" Type=\"\(rel)/theme\" Target=\"theme/theme1.xml\"/>"
        for (k, (jpeg, size)) in slides.enumerated() {
            let n = k + 1
            files.append(("ppt/media/image\(n).jpeg", jpeg))
            let s = min(Double(cx) / Double(size.width), Double(cy) / Double(size.height))
            let w = Int(Double(size.width) * s), h = Int(Double(size.height) * s)
            files.append(("ppt/slides/slide\(n).xml", Data((head + """
            <p:sld \(ns)><p:cSld>\(emptyTree)<p:pic><p:nvPicPr><p:cNvPr id="2" name="Page \(n)"/><p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr><p:nvPr/></p:nvPicPr><p:blipFill><a:blip r:embed="rId2"/><a:stretch><a:fillRect/></a:stretch></p:blipFill><p:spPr><a:xfrm><a:off x="\((cx - w) / 2)" y="\((cy - h) / 2)"/><a:ext cx="\(w)" cy="\(h)"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr></p:pic></p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>
            """).utf8)))
            files.append(("ppt/slides/_rels/slide\(n).xml.rels", Data((head + """
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="\(rel)/slideLayout" Target="../slideLayouts/slideLayout1.xml"/><Relationship Id="rId2" Type="\(rel)/image" Target="../media/image\(n).jpeg"/></Relationships>
            """).utf8)))
            overrides += "<Override PartName=\"/ppt/slides/slide\(n).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.presentationml.slide+xml\"/>"
            ids += "<p:sldId id=\"\(255 + n)\" r:id=\"rId\(n + 2)\"/>"
            presRels += "<Relationship Id=\"rId\(n + 2)\" Type=\"\(rel)/slide\" Target=\"slides/slide\(n).xml\"/>"
        }
        files.append(("[Content_Types].xml", Data((head + """
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Default Extension="jpeg" ContentType="image/jpeg"/><Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/><Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/><Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/><Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>\(overrides)</Types>
        """).utf8)))
        files.append(("_rels/.rels", Data((head + """
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="\(rel)/officeDocument" Target="ppt/presentation.xml"/></Relationships>
        """).utf8)))
        files.append(("ppt/presentation.xml", Data((head + """
        <p:presentation \(ns) saveSubsetFonts="1"><p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst><p:sldIdLst>\(ids)</p:sldIdLst><p:sldSz cx="\(cx)" cy="\(cy)"/><p:notesSz cx="6858000" cy="9144000"/></p:presentation>
        """).utf8)))
        files.append(("ppt/_rels/presentation.xml.rels", Data((head + "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">\(presRels)</Relationships>").utf8)))
        files.append(("ppt/slideMasters/slideMaster1.xml", Data((head + """
        <p:sldMaster \(ns)><p:cSld>\(emptyTree)</p:spTree></p:cSld><p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/><p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst></p:sldMaster>
        """).utf8)))
        files.append(("ppt/slideMasters/_rels/slideMaster1.xml.rels", Data((head + """
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="\(rel)/slideLayout" Target="../slideLayouts/slideLayout1.xml"/><Relationship Id="rId2" Type="\(rel)/theme" Target="../theme/theme1.xml"/></Relationships>
        """).utf8)))
        files.append(("ppt/slideLayouts/slideLayout1.xml", Data((head + """
        <p:sldLayout \(ns) type="blank" preserve="1"><p:cSld name="Blank">\(emptyTree)</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>
        """).utf8)))
        files.append(("ppt/slideLayouts/_rels/slideLayout1.xml.rels", Data((head + """
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="\(rel)/slideMaster" Target="../slideMasters/slideMaster1.xml"/></Relationships>
        """).utf8)))
        let solid = { (hex: String) in "<a:solidFill><a:srgbClr val=\"\(hex)\"/></a:solidFill>" }
        let colours = [("dk2", "44546A"), ("lt2", "E7E6E6"), ("accent1", "307887"), ("accent2", "ED7D31"), ("accent3", "A5A5A5"),
                       ("accent4", "FFC000"), ("accent5", "5B9BD5"), ("accent6", "70AD47"), ("hlink", "0563C1"), ("folHlink", "954F72")]
        let scheme = "<a:dk1><a:sysClr val=\"windowText\" lastClr=\"000000\"/></a:dk1><a:lt1><a:sysClr val=\"window\" lastClr=\"FFFFFF\"/></a:lt1>"
            + colours.map { "<a:\($0.0)><a:srgbClr val=\"\($0.1)\"/></a:\($0.0)>" }.joined()
        let line = "<a:ln w=\"6350\">\(solid("000000"))</a:ln>"
        files.append(("ppt/theme/theme1.xml", Data((head + """
        <a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="pagecraft"><a:themeElements><a:clrScheme name="pagecraft">\(scheme)</a:clrScheme><a:fontScheme name="pagecraft"><a:majorFont><a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface=""/></a:majorFont><a:minorFont><a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface=""/></a:minorFont></a:fontScheme><a:fmtScheme name="pagecraft"><a:fillStyleLst>\(solid("FFFFFF"))\(solid("EEEEEE"))\(solid("DDDDDD"))</a:fillStyleLst><a:lnStyleLst>\(line)\(line)\(line)</a:lnStyleLst><a:effectStyleLst><a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle></a:effectStyleLst><a:bgFillStyleLst>\(solid("FFFFFF"))\(solid("EEEEEE"))\(solid("DDDDDD"))</a:bgFillStyleLst></a:fmtScheme></a:themeElements></a:theme>
        """).utf8)))
        try Zip.write(files, to: out)
    }
}

enum ImageOps {
    static func spec(_ title: String, _ sub: String, from: [String], to: String?) -> FeatureSpec {
        var opts: [OptionSpec] = []
        if to == nil {
            opts = [
                .number("quality", "Quality", 75, 20, 100, step: 5, unit: "%"),
                .number("max", "Longest side at most", 2400, 0, 10000, step: 100, unit: "px", hint: "0 keeps the size."),
                .choice("format", "Save as", ["JPG", "Same as original"]),
            ]
        } else if to == "jpg" {
            opts = [.number("quality", "Quality", 90, 20, 100, step: 5, unit: "%")]
        }
        if from.contains("svg") {
            opts.append(.number("width", "Width", 2000, 64, 8000, step: 64, unit: "px"))
        }
        return FeatureSpec(title: title, subtitle: sub, symbol: to == nil ? "arrow.down.right.and.arrow.up.left" : "arrow.triangle.2.circlepath",
                           color: Palette.images, categories: [.images], accepts: .files(from),
                           action: to == nil ? "Compress" : "Convert", options: opts, run: { c in
            var before: Int64 = 0, after: Int64 = 0
            let outs = try c.each { f in
                let out = try convert(f, to: to, c)
                before += PDFOps.fileSize(f); after += PDFOps.fileSize(out)
                return [out]
            }
            if to == nil { c.report = "\(SizeText.format(before)) → \(SizeText.format(after))" }
            return outs
        })
    }

    static let specs: [Tool: FeatureSpec] = [
        .compressImages: spec("Compress images", "Make photos smaller for e-mail and the web",
                              from: ["jpg", "jpeg", "png", "heic", "heif", "webp", "tif", "tiff", "bmp"], to: nil),
        .heicToJPG: spec("HEIC to JPG", "iPhone photos to JPG", from: ["heic", "heif"], to: "jpg"),
        .heicToPNG: spec("HEIC to PNG", "iPhone photos to PNG", from: ["heic", "heif"], to: "png"),
        .webpToJPG: spec("WEBP to JPG", "WebP pictures to JPG", from: ["webp"], to: "jpg"),
        .webpToPNG: spec("WEBP to PNG", "WebP pictures to PNG", from: ["webp"], to: "png"),
        .svgToJPG: spec("SVG to JPG", "Vector drawings to JPG", from: ["svg"], to: "jpg"),
        .svgToPNG: spec("SVG to PNG", "Vector drawings to PNG, transparent background", from: ["svg"], to: "png"),
    ]

    static func svgImage(_ f: URL, width: Int, opaque: Bool) throws -> CGImage {
        guard let img = NSImage(contentsOf: f), img.size.width > 0 else { throw PDFOpError.cannotOpen(f.lastPathComponent) }
        let w = max(16, width), h = max(1, Int(CGFloat(w) * img.size.height / img.size.width))
        guard let g = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw PDFOpError.cannotOpen(f.lastPathComponent)
        }
        if opaque { g.setFillColor(.white); g.fill(CGRect(x: 0, y: 0, width: w, height: h)) }
        PDFWriter.appKit(g) { img.draw(in: CGRect(x: 0, y: 0, width: w, height: h)) }
        guard let out = g.makeImage() else { throw PDFOpError.cannotOpen(f.lastPathComponent) }
        return out
    }

    static func flattened(_ img: CGImage) -> CGImage {
        guard let g = CGContext(data: nil, width: img.width, height: img.height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return img }
        g.setFillColor(.white); g.fill(CGRect(x: 0, y: 0, width: img.width, height: img.height))
        g.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
        return g.makeImage() ?? img
    }

    static func resized(_ img: CGImage, maxSide: Int) -> CGImage {
        let side = max(img.width, img.height)
        guard maxSide > 0, side > maxSide else { return img }
        let s = CGFloat(maxSide) / CGFloat(side)
        let w = Int(CGFloat(img.width) * s), h = Int(CGFloat(img.height) * s)
        guard let g = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return img }
        g.interpolationQuality = .high
        g.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        return g.makeImage() ?? img
    }

    static func convert(_ f: URL, to target: String?, _ c: FeatureContext) throws -> URL {
        let ext = f.pathExtension.lowercased()
        var img: CGImage
        if ext == "svg" { img = try svgImage(f, width: c.i("width") == 0 ? 2000 : c.i("width"), opaque: target == "jpg") }
        else { guard let i = Images.load(f) else { throw PDFOpError.cannotOpen(f.lastPathComponent) }; img = i }
        let quality = CGFloat(c.n("quality") == 0 ? 90 : c.n("quality")) / 100
        var outExt = target ?? "jpg"
        var type: UTType = outExt == "png" ? .png : .jpeg
        if target == nil {
            img = resized(img, maxSide: c.i("max"))
            if c.s("format") == "Same as original", let t = UTType(filenameExtension: ext),
               ["png", "jpg", "jpeg", "heic", "tif", "tiff"].contains(ext) {
                type = t; outExt = ext == "jpeg" ? "jpg" : ext
            }
        }
        if type == .jpeg { img = flattened(img) }
        guard let data = PDFOps.encode(img, type: type, quality: quality) else { throw PDFOpError.writeFailed(f.lastPathComponent) }
        let out = c.out(for: f, target == nil ? " - small" : "", outExt)
        try data.write(to: out)
        if target == nil, PDFOps.fileSize(out) >= PDFOps.fileSize(f) {
            // Never hand back a bigger picture: keep the original as it was.
            try? FileManager.default.removeItem(at: out)
            let keep = c.out(for: f, " - small", ext)
            try FileManager.default.copyItem(at: f, to: keep)
            return keep
        }
        return out
    }
}
