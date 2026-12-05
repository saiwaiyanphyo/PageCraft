import AppKit
import PDFKit
import UniformTypeIdentifiers

enum ConvertTo {
    static let imageInputs = ["jpg", "jpeg", "png", "heic", "heif", "webp", "tif", "tiff", "gif", "bmp"]
    static let textInputs = ["txt", "text", "log", "md", "markdown", "rtf", "rtfd", "doc", "docx", "odt", "html", "htm", "eml", "epub"]
    static let tableInputs = ["xlsx", "ods", "csv"]
    /// Need LibreOffice, which pagecraft uses when it's installed.
    static let officeOnly = ["ppt", "pptx", "pps", "ppsx", "odp", "odg", "xls", "pub"]
    static let allInputs = imageInputs + ["svg"] + textInputs + tableInputs + ["ps", "eps"] + officeOnly

    static func spec(_ title: String, _ sub: String, _ exts: [String], _ symbol: String = "doc.badge.arrow.up",
                     cats: [ToolCategory] = [.convertTo], extra: [OptionSpec] = []) -> FeatureSpec {
        var opts: [OptionSpec] = [
            .choice("paper", "Page size", ["Document's own", "A4", "US Letter", "A3", "A5"]),
            .toggle("combine", "Join everything into one PDF", false),
        ]
        let needsOffice = exts.contains(where: { officeOnly.contains($0) }), needsPS = exts.contains("ps")
        if needsOffice || needsPS {
            var parts: [String] = []
            if needsOffice { parts.append("Office files need LibreOffice") }
            if needsPS { parts.append("PostScript needs Ghostscript") }
            let missing = (needsOffice && LibreOffice.path == nil) || (needsPS && ghostscript == nil)
            let both = parts.count == 2
            let tail = missing ? (both ? "Both are free and not installed yet." : "It's free and not installed yet.")
                               : (both ? "Both are installed." : "It's installed.")
            opts.append(.info("Optional helpers|" + parts.joined(separator: ", ") + ". " + tail))
        }
        return FeatureSpec(title: title, subtitle: sub, symbol: symbol, color: Palette.convertTo, categories: cats,
                           accepts: .files(exts), action: "Convert", options: opts + extra, run: run)
    }

    static let specs: [Tool: FeatureSpec] = [
        .createPDF: spec("Create PDF", "Turn documents, pictures and more into PDF", allInputs, "doc.badge.plus", cats: [.create]),
        .convertToPDF: spec("Convert to PDF", "Any supported file to PDF in one step", allInputs, "arrow.right.doc.on.clipboard"),
        .wordToPDF: spec("Word to PDF", "DOC and DOCX documents to PDF", ["doc", "docx", "odt", "rtf"], "doc.richtext"),
        .powerPointToPDF: spec("PowerPoint to PDF", "Presentations to PDF", ["ppt", "pptx", "pps", "ppsx", "odp"], "play.rectangle"),
        .excelToPDF: spec("Excel to PDF", "Spreadsheets to PDF", ["xlsx", "xls", "ods", "csv"], "tablecells"),
        .publisherToPDF: spec("Publisher to PDF", "Publisher files to PDF", ["pub"], "newspaper"),
        .jpgToPDF: spec("JPG to PDF", "JPEG photos to PDF", ["jpg", "jpeg"], "photo"),
        .pngToPDF: spec("PNG to PDF", "PNG pictures to PDF", ["png"], "photo"),
        .webpToPDF: spec("WEBP to PDF", "WebP pictures to PDF", ["webp"], "photo"),
        .heicToPDF: spec("HEIC to PDF", "iPhone photos to PDF", ["heic", "heif"], "photo"),
        .svgToPDF: spec("SVG to PDF", "Vector drawings to PDF", ["svg"], "scribble.variable"),
        .tiffToPDF: spec("TIFF to PDF", "TIFF pictures, all frames, to PDF", ["tif", "tiff"], "photo.stack"),
        .docxToPDF: spec("DOCX to PDF", "Word documents to PDF", ["docx"], "doc.richtext"),
        .pptxToPDF: spec("PPTX to PDF", "PowerPoint presentations to PDF", ["pptx", "ppsx"], "play.rectangle"),
        .xlsxToPDF: spec("XLSX to PDF", "Excel spreadsheets to PDF", ["xlsx"], "tablecells"),
        .docToPDF: spec("DOC to PDF", "Older Word documents to PDF", ["doc"], "doc.richtext"),
        .pptToPDF: spec("PPT to PDF", "Older PowerPoint files to PDF", ["ppt", "pps"], "play.rectangle"),
        .xlsToPDF: spec("XLS to PDF", "Older Excel files to PDF", ["xls"], "tablecells"),
        .odtToPDF: spec("ODT to PDF", "OpenDocument text to PDF", ["odt"], "doc.text"),
        .odgToPDF: spec("ODG to PDF", "OpenDocument drawings to PDF", ["odg"], "pencil.and.ruler"),
        .odsToPDF: spec("ODS to PDF", "OpenDocument spreadsheets to PDF", ["ods"], "tablecells"),
        .odpToPDF: spec("ODP to PDF", "OpenDocument presentations to PDF", ["odp"], "play.rectangle"),
        .textToPDF: spec("Text to PDF", "Plain text files to PDF", ["txt", "text", "log"], "text.alignleft",
                         extra: [.toggle("mono", "Typewriter font (keeps columns lined up)", false)]),
        .rtfToPDF: spec("RTF to PDF", "Rich text documents to PDF", ["rtf", "rtfd"], "doc.richtext"),
        .epubToPDF: spec("EPUB to PDF", "E-books to PDF", ["epub"], "book.closed"),
        .psToPDF: spec("PS to PDF", "PostScript files to PDF", ["ps", "eps"], "doc.plaintext"),
        .markdownToPDF: spec("Markdown to PDF", "Markdown notes to nicely set PDF", ["md", "markdown"], "number.square"),
        .pubToPDF: spec("PUB to PDF", "Publisher files to PDF", ["pub"], "newspaper"),
        .emlToPDF: spec("EML to PDF", "Saved e-mails to PDF", ["eml"], "envelope"),
        .htmlToPDF: spec("HTML to PDF", "Saved web pages to PDF", ["html", "htm"], "chevron.left.forwardslash.chevron.right"),
    ]

    static func run(_ c: FeatureContext) throws -> [URL] {
        let paper = c.s("paper")
        var made: [URL] = []
        let temp = Temp.dir("convert")
        defer { if c.b("combine") { try? FileManager.default.removeItem(at: temp) } }
        for (n, f) in c.files.enumerated() {
            c.progress("Converting \(n + 1) of \(c.files.count): \(f.lastPathComponent)…")
            let out = c.b("combine") ? temp.appendingPathComponent("\(n).pdf") : c.out(for: f, "")
            try toPDF(f, out: out, paper: paper, options: c)
            made.append(out)
        }
        if c.b("combine") && made.count > 1 {
            let out = c.out(c.files.count == 1 ? PDFOps.baseName(c.files[0]) : "Converted")
            try PDFOps.merge(made, to: out)
            return [out]
        }
        if c.b("combine"), let only = made.first {
            let out = c.out(for: c.files[0], "")
            try FileManager.default.moveItem(at: only, to: out)
            return [out]
        }
        return made
    }

    static func pageSize(_ paper: String, fallback: CGSize = PaperSize.a4.size) -> CGSize {
        PaperSize(rawValue: paper)?.size ?? fallback
    }

    /// Converts one file to a PDF at `out`.
    static func toPDF(_ f: URL, out: URL, paper: String = "Document's own", options c: FeatureContext? = nil) throws {
        let ext = f.pathExtension.lowercased()
        let page = pageSize(paper)
        switch ext {
        case _ where imageInputs.contains(ext):
            try images(f, out: out, paper: paper)
        case "svg":
            try svg(f, out: out, paper: paper)
        case "txt", "text", "log":
            let text = try String(contentsOf: f, encoding: .utf8)
            let mono = c?.b("mono") ?? false
            try TextLayout.pdf([TextLayout.plain(text, size: mono ? 9.5 : 11, font: mono ? NSFont.monospacedSystemFont(ofSize: 9.5, weight: .regular) : nil)],
                               pageSize: page, margin: 56, to: out, footer: true)
        case "md", "markdown":
            let html = Markdown.html(try String(contentsOf: f, encoding: .utf8))
            try WebRender.pdf(html: Markdown.page(html, title: PDFOps.baseName(f)), base: f.deletingLastPathComponent(),
                              width: 760, pageSize: page, margin: 40, to: out)
        case "html", "htm":
            try WebRender.pdf(url: f, width: 1000, pageSize: page, margin: 28, to: out)
        case "rtf", "rtfd", "doc", "docx", "odt":
            if ["doc", "docx", "odt"].contains(ext), let lo = LibreOffice.path, (c?.s("engine") ?? "") != "builtin" {
                try LibreOffice.convert(f, to: out, soffice: lo); return
            }
            try richDocument(f, out: out, paper: paper)
        case "eml":
            try Mail.pdf(f, out: out, page: page)
        case "epub":
            try Epub.pdf(f, out: out, page: page)
        case "xlsx", "ods", "csv":
            if ext != "csv", let lo = LibreOffice.path { try LibreOffice.convert(f, to: out, soffice: lo); return }
            let sheets = try Tables.read(f)
            try Tables.render(sheets, title: f.lastPathComponent, paper: paper, to: out)
        case "ps", "eps":
            try postScript(f, out: out)
        case _ where officeOnly.contains(ext):
            guard let lo = LibreOffice.path else {
                throw PDFOpError.message("Converting .\(ext) files needs LibreOffice, a free office app from libreoffice.org. Install it, then try again.")
            }
            try LibreOffice.convert(f, to: out, soffice: lo)
        case "pdf":
            try? FileManager.default.removeItem(at: out)
            try FileManager.default.copyItem(at: f, to: out)
        default:
            throw PDFOpError.message("pagecraft can't convert .\(ext) files.")
        }
    }

    // MARK: Pictures (all frames of TIFF and GIF)

    static func images(_ f: URL, out: URL, paper: String) throws {
        guard let src = CGImageSourceCreateWithURL(f as CFURL, nil) else { throw PDFOpError.cannotOpen(f.lastPathComponent) }
        let count = max(1, CGImageSourceGetCount(src))
        let w = try PDFWriter(out)
        var drawn = 0
        for i in 0..<count {
            guard var img = CGImageSourceCreateImageAtIndex(src, i, nil) else { continue }
            if i == 0 { img = Images.upright(img, source: src) }
            let natural = CGSize(width: CGFloat(img.width) * 72 / 150, height: CGFloat(img.height) * 72 / 150)
            var size = natural
            if let p = PaperSize(rawValue: paper) {
                size = p.size
                if natural.width > natural.height { size = CGSize(width: size.height, height: size.width) }
            } else {
                let s = min(1, 1600 / max(natural.width, natural.height))
                size = CGSize(width: natural.width * s, height: natural.height * s)
            }
            w.page(size) { ctx in
                ctx.setFillColor(.white); ctx.fill(CGRect(origin: .zero, size: size))
                let inset = PaperSize(rawValue: paper) == nil ? CGRect(origin: .zero, size: size) : CGRect(origin: .zero, size: size).insetBy(dx: 20, dy: 20)
                Images.draw(img, in: inset, ctx: ctx, fill: false)
            }
            drawn += 1
        }
        w.close()
        if drawn == 0 { throw PDFOpError.cannotOpen(f.lastPathComponent) }
    }

    static func svg(_ f: URL, out: URL, paper: String) throws {
        if let img = NSImage(contentsOf: f), img.size.width > 0 {
            var size = img.size
            if let p = PaperSize(rawValue: paper) { size = p.size }
            let w = try PDFWriter(out)
            w.page(size) { ctx in
                let s = min(size.width / img.size.width, size.height / img.size.height)
                let r = CGRect(x: (size.width - img.size.width * s) / 2, y: (size.height - img.size.height * s) / 2,
                               width: img.size.width * s, height: img.size.height * s)
                PDFWriter.appKit(ctx) { img.draw(in: r) }
            }
            w.close()
            return
        }
        try WebRender.pdf(url: f, width: 1000, pageSize: pageSize(paper), margin: 0, to: out)
    }

    // MARK: Word, ODT, RTF

    static func richDocument(_ f: URL, out: URL, paper: String) throws {
        let (text, attrs): (NSAttributedString, [NSAttributedString.DocumentAttributeKey: Any]) = try Main.run {
            var a: NSDictionary? = nil
            do {
                let s = try NSAttributedString(url: f, options: [:], documentAttributes: &a)
                return (s, (a as? [NSAttributedString.DocumentAttributeKey: Any]) ?? [:])
            } catch {
                throw PDFOpError.message("“\(f.lastPathComponent)” couldn't be read. If it was made by a newer app, try LibreOffice.")
            }
        }
        var page = pageSize(paper, fallback: (attrs[.paperSize] as? NSValue)?.sizeValue ?? PaperSize.a4.size)
        if page.width < 100 || page.height < 100 { page = PaperSize.a4.size }
        let margin = (attrs[.leftMargin] as? CGFloat).map { max(18, min(100, $0)) } ?? 64
        try TextLayout.pdf([text], pageSize: page, margin: margin, to: out)
    }

    // MARK: PostScript (the system's printing filters)

    static var ghostscript: String? {
        ["/opt/homebrew/bin/gs", "/usr/local/bin/gs", "/usr/bin/gs"].first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    static func postScript(_ f: URL, out: URL) throws {
        if let gs = ghostscript {
            let (code, msg) = try Shell.run(gs, ["-dSAFER", "-dBATCH", "-dNOPAUSE", "-dQUIET", "-sDEVICE=pdfwrite",
                                                 "-sOutputFile=" + out.path, f.path], timeout: 240)
            if code == 0, PDFDocument(url: out)?.pageCount ?? 0 > 0 { return }
            throw PDFOpError.message("Ghostscript couldn't convert “\(f.lastPathComponent)”: \(msg.prefix(160))")
        }
        // Older macOS versions can still do it with their printing filters.
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/cupsfilter")
        p.arguments = ["-m", "application/pdf", f.path]
        FileManager.default.createFile(atPath: out.path, contents: nil)
        let handle = try FileHandle(forWritingTo: out)
        p.standardOutput = handle
        p.standardError = Pipe()
        try p.run()
        p.waitUntilExit()
        try handle.close()
        guard p.terminationStatus == 0, PDFDocument(url: out)?.pageCount ?? 0 > 0 else {
            try? FileManager.default.removeItem(at: out)
            throw PDFOpError.message("PostScript files need Ghostscript, a free converter (install it with Homebrew: brew install ghostscript). This macOS no longer converts PostScript by itself.")
        }
    }
}

// MARK: - LibreOffice (optional)

enum LibreOffice {
    static var path: String? {
        for p in ["/Applications/LibreOffice.app/Contents/MacOS/soffice",
                  NSHomeDirectory() + "/Applications/LibreOffice.app/Contents/MacOS/soffice",
                  "/opt/homebrew/bin/soffice", "/usr/local/bin/soffice"] where FileManager.default.isExecutableFile(atPath: p) {
            return p
        }
        return nil
    }

    static func convert(_ f: URL, to out: URL, soffice: String, format: String = "pdf") throws {
        let dir = Temp.dir("lo")
        defer { try? FileManager.default.removeItem(at: dir) }
        let profile = dir.appendingPathComponent("profile")
        let (code, msg) = try Shell.run(soffice, ["-env:UserInstallation=" + profile.absoluteString, "--headless",
                                                  "--convert-to", format, "--outdir", dir.path, f.path], timeout: 240)
        let made = dir.appendingPathComponent(PDFOps.baseName(f)).appendingPathExtension(format.components(separatedBy: ":").first ?? format)
        guard code == 0, FileManager.default.fileExists(atPath: made.path) else {
            throw PDFOpError.message("LibreOffice couldn't convert “\(f.lastPathComponent)”. \(msg.prefix(160))")
        }
        try? FileManager.default.removeItem(at: out)
        try FileManager.default.moveItem(at: made, to: out)
    }
}

// MARK: - Markdown

enum Markdown {
    static func inline(_ s: String) -> String {
        var t = XML.escape(s)
        let rules: [(String, String)] = [
            ("!\\[([^\\]]*)\\]\\(([^)\\s]+)\\)", "<img alt=\"$1\" src=\"$2\">"),
            ("\\[([^\\]]+)\\]\\(([^)\\s]+)\\)", "<a href=\"$2\">$1</a>"),
            ("`([^`]+)`", "<code>$1</code>"),
            ("\\*\\*([^*]+)\\*\\*", "<strong>$1</strong>"), ("__([^_]+)__", "<strong>$1</strong>"),
            ("\\*([^*]+)\\*", "<em>$1</em>"), ("(?<![\\w])_([^_]+)_(?![\\w])", "<em>$1</em>"),
            ("~~([^~]+)~~", "<del>$1</del>"),
        ]
        for (p, r) in rules { t = t.replacingOccurrences(of: p, with: r, options: .regularExpression) }
        return t
    }

    static func html(_ md: String) -> String {
        var out: [String] = []
        var para: [String] = []
        var list: String? = nil
        var inCode = false
        var table: [[String]] = []
        func flushPara() { if !para.isEmpty { out.append("<p>" + para.map(inline).joined(separator: " ") + "</p>"); para = [] } }
        func flushList() { if let l = list { out.append("</\(l)>"); list = nil } }
        func flushTable() {
            guard !table.isEmpty else { return }
            var h = "<table>"
            for (k, row) in table.enumerated() {
                let tag = k == 0 ? "th" : "td"
                h += "<tr>" + row.map { "<\(tag)>\(inline($0))</\(tag)>" }.joined() + "</tr>"
            }
            out.append(h + "</table>"); table = []
        }
        for raw in md.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") {
                flushPara(); flushList(); flushTable()
                out.append(inCode ? "</code></pre>" : "<pre><code>"); inCode.toggle(); continue
            }
            if inCode { out.append(XML.escape(raw)); continue }
            if line.isEmpty { flushPara(); flushList(); flushTable(); continue }
            if line.hasPrefix("|") {
                flushPara(); flushList()
                let cells = line.trimmingCharacters(in: CharacterSet(charactersIn: "|")).components(separatedBy: "|")
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                if !cells.allSatisfy({ $0.allSatisfy { "-: ".contains($0) } }) { table.append(cells) }
                continue
            }
            if let m = line.range(of: "^#{1,6} ", options: .regularExpression) {
                flushPara(); flushList(); flushTable()
                let level = line.distance(from: line.startIndex, to: m.upperBound) - 1
                out.append("<h\(level)>\(inline(String(line[m.upperBound...])))</h\(level)>"); continue
            }
            if line.range(of: "^(-{3,}|\\*{3,}|_{3,})$", options: .regularExpression) != nil { flushPara(); flushList(); out.append("<hr>"); continue }
            if line.hasPrefix("> ") { flushPara(); out.append("<blockquote>\(inline(String(line.dropFirst(2))))</blockquote>"); continue }
            if let m = line.range(of: "^([-*+]|\\d+[.)]) ", options: .regularExpression) {
                flushPara(); flushTable()
                let kind = line.first!.isNumber ? "ol" : "ul"
                if list != kind { flushList(); out.append("<\(kind)>"); list = kind }
                var item = String(line[m.upperBound...])
                if item.hasPrefix("[ ] ") { item = "☐ " + item.dropFirst(4) } else if item.lowercased().hasPrefix("[x] ") { item = "☑︎ " + item.dropFirst(4) }
                out.append("<li>\(inline(item))</li>"); continue
            }
            flushList()
            para.append(line)
        }
        flushPara(); flushList(); flushTable()
        if inCode { out.append("</code></pre>") }
        return out.joined(separator: "\n")
    }

    static func page(_ body: String, title: String) -> String {
        """
        <!doctype html><html><head><meta charset="utf-8"><title>\(XML.escape(title))</title><style>
        body{font:15px/1.55 -apple-system,Helvetica,sans-serif;color:#222;max-width:700px;margin:24px auto;padding:0 16px}
        h1,h2,h3{line-height:1.25;margin:1.2em 0 .4em} h1{font-size:28px} h2{font-size:22px;border-bottom:1px solid #ddd;padding-bottom:4px}
        code{font:13px Menlo,monospace;background:#f3f3f3;padding:1px 4px;border-radius:3px}
        pre{background:#f6f6f6;padding:10px;border-radius:6px;overflow:hidden} pre code{background:none;padding:0}
        blockquote{border-left:4px solid #ccc;margin:0;padding:2px 12px;color:#555}
        table{border-collapse:collapse} th,td{border:1px solid #ccc;padding:4px 8px} th{background:#f2f2f2}
        img{max-width:100%} hr{border:0;border-top:1px solid #ddd}
        </style></head><body>\(body)</body></html>
        """
    }
}

// MARK: - E-mail (.eml)

enum Mail {
    struct Part { var headers: [String: String]; var body: Data }

    static func split(_ data: Data) -> Part {
        let text = String(decoding: data, as: UTF8.self)
        let sep = text.range(of: "\r\n\r\n") ?? text.range(of: "\n\n")
        let head = sep.map { String(text[..<$0.lowerBound]) } ?? text
        let bodyText = sep.map { String(text[$0.upperBound...]) } ?? ""
        var headers: [String: String] = [:]
        var last = ""
        for line in head.components(separatedBy: .newlines) {
            if line.first == " " || line.first == "\t" { headers[last, default: ""] += " " + line.trimmingCharacters(in: .whitespaces); continue }
            guard let colon = line.firstIndex(of: ":") else { continue }
            last = line[..<colon].lowercased()
            headers[last] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        return Part(headers: headers, body: Data(bodyText.utf8))
    }

    static func param(_ header: String, _ name: String) -> String? {
        guard let r = header.range(of: name + "=", options: .caseInsensitive) else { return nil }
        var v = header[r.upperBound...]
        if v.first == "\"" { v = v.dropFirst(); return String(v.prefix { $0 != "\"" }) }
        return String(v.prefix { $0 != ";" && $0 != " " })
    }

    static func decode(_ part: Part) -> String {
        let enc = (part.headers["content-transfer-encoding"] ?? "").lowercased()
        var data = part.body
        if enc == "base64" {
            let clean = String(decoding: data, as: UTF8.self).components(separatedBy: .whitespacesAndNewlines).joined()
            data = Data(base64Encoded: clean) ?? data
        } else if enc == "quoted-printable" {
            data = quotedPrintable(String(decoding: data, as: UTF8.self))
        }
        let charset = (param(part.headers["content-type"] ?? "", "charset") ?? "utf-8").lowercased()
        let encoding: String.Encoding = charset.contains("8859") || charset.contains("1252") ? .isoLatin1 : .utf8
        return String(data: data, encoding: encoding) ?? String(decoding: data, as: UTF8.self)
    }

    static func quotedPrintable(_ s: String) -> Data {
        var out = Data()
        let bytes = Array(s.replacingOccurrences(of: "=\r\n", with: "").replacingOccurrences(of: "=\n", with: "").utf8)
        var i = 0
        while i < bytes.count {
            if bytes[i] == UInt8(ascii: "="), i + 2 < bytes.count,
               let v = UInt8(String(decoding: bytes[(i + 1)...(i + 2)], as: UTF8.self), radix: 16) {
                out.append(v); i += 3
            } else { out.append(bytes[i]); i += 1 }
        }
        return out
    }

    /// Decodes =?utf-8?B?…?= and =?utf-8?Q?…?= words in headers.
    static func header(_ s: String) -> String {
        guard s.contains("=?") else { return s }
        var result = s
        let re = try! NSRegularExpression(pattern: "=\\?([^?]+)\\?([BbQq])\\?([^?]*)\\?=")
        for m in re.matches(in: s, range: NSRange(s.startIndex..., in: s)).reversed() {
            let ns = s as NSString
            let kind = ns.substring(with: m.range(at: 2)).uppercased(), payload = ns.substring(with: m.range(at: 3))
            let data = kind == "B" ? Data(base64Encoded: payload) : quotedPrintable(payload.replacingOccurrences(of: "_", with: " "))
            if let data, let text = String(data: data, encoding: .utf8), let r = Range(m.range, in: result) {
                result.replaceSubrange(r, with: text)
            }
        }
        return result
    }

    /// The best body: HTML if present, otherwise text.
    static func body(_ part: Part, depth: Int = 0) -> (html: String?, text: String?) {
        let type = (part.headers["content-type"] ?? "text/plain").lowercased()
        if type.hasPrefix("multipart/"), depth < 6, let boundary = param(part.headers["content-type"] ?? "", "boundary") {
            let text = String(decoding: part.body, as: UTF8.self)
            var html: String?, plain: String?
            for chunk in text.components(separatedBy: "--" + boundary).dropFirst() {
                if chunk.hasPrefix("--") { break }
                let sub = split(Data(chunk.trimmingCharacters(in: CharacterSet(charactersIn: "\r\n")).utf8))
                let (h, t) = body(sub, depth: depth + 1)
                if html == nil { html = h }
                if plain == nil { plain = t }
            }
            return (html, plain)
        }
        if type.hasPrefix("text/html") { return (decode(part), nil) }
        if type.hasPrefix("text/") { return (nil, decode(part)) }
        return (nil, nil)
    }

    static func pdf(_ f: URL, out: URL, page: CGSize) throws {
        let part = split(try Data(contentsOf: f))
        let (html, text) = body(part)
        var head = "<div style=\"font:13px -apple-system,Helvetica;border-bottom:1px solid #ccc;padding-bottom:10px;margin-bottom:14px\">"
        for (k, label) in [("subject", "Subject"), ("from", "From"), ("to", "To"), ("cc", "Cc"), ("date", "Date")] {
            if let v = part.headers[k], !v.isEmpty {
                head += "<div><b>\(label):</b> \(XML.escape(header(v)))</div>"
            }
        }
        head += "</div>"
        let content = html.map { h -> String in
            // keep the message's body but put our header first
            if let r = h.range(of: "<body[^>]*>", options: [.regularExpression, .caseInsensitive]) {
                var h2 = h; h2.insert(contentsOf: head, at: r.upperBound); return h2
            }
            return head + h
        } ?? "<html><body style=\"font:14px -apple-system,Helvetica\">\(head)<pre style=\"white-space:pre-wrap;font:13px -apple-system,Helvetica\">\(XML.escape(text ?? ""))</pre></body></html>"
        try WebRender.pdf(html: content, base: nil, width: 800, pageSize: page, margin: 36, to: out)
    }
}

// MARK: - EPUB

enum Epub {
    static func pdf(_ f: URL, out: URL, page: CGSize) throws {
        let dir = try Zip.unpack(f)
        defer { try? FileManager.default.removeItem(at: dir) }
        let container = try XML.load(dir.appendingPathComponent("META-INF/container.xml"))
        let opfPath = XML.nodes(container, "//rootfile/@full-path").first?.stringValue ?? ""
        guard !opfPath.isEmpty else { throw PDFOpError.message("This EPUB has no table of contents file.") }
        let opfURL = dir.appendingPathComponent(opfPath)
        let opf = try XML.load(opfURL)
        var hrefs: [String: String] = [:]
        for item in XML.nodes(opf, "//manifest/item") {
            guard let el = item as? XMLElement, let id = el.attribute(forName: "id")?.stringValue,
                  let href = el.attribute(forName: "href")?.stringValue else { continue }
            hrefs[id] = href.removingPercentEncoding ?? href
        }
        let order = XML.nodes(opf, "//spine/itemref").compactMap { ($0 as? XMLElement)?.attribute(forName: "idref")?.stringValue }
        let base = opfURL.deletingLastPathComponent()
        var parts: [NSAttributedString] = []
        for id in order {
            guard let href = hrefs[id] else { continue }
            let url = base.appendingPathComponent(href)
            let s: NSAttributedString? = Main.run {
                try? NSAttributedString(url: url, options: [.documentType: NSAttributedString.DocumentType.html,
                                                            .characterEncoding: String.Encoding.utf8.rawValue],
                                        documentAttributes: nil)
            }
            if let s, s.length > 0 { parts.append(s) }
        }
        guard !parts.isEmpty else { throw PDFOpError.message("No readable chapters were found in this EPUB.") }
        try TextLayout.pdf(parts, pageSize: page, margin: 54, to: out, footer: true)
    }
}

// MARK: - Spreadsheets

enum Tables {
    struct Sheet { var name: String; var rows: [[String]] }

    static func read(_ f: URL) throws -> [Sheet] {
        switch f.pathExtension.lowercased() {
        case "csv": return [Sheet(name: PDFOps.baseName(f), rows: csv(try String(contentsOf: f, encoding: .utf8)))]
        case "ods": return try ods(f)
        default: return try xlsx(f)
        }
    }

    static func csv(_ text: String) -> [[String]] {
        let firstLine = text.prefix { $0 != "\n" }
        let delim: Character = [";", "\t", ","].max { a, b in firstLine.filter { $0 == a }.count < firstLine.filter { $0 == b }.count } ?? ","
        var rows: [[String]] = [], row: [String] = [], cell = "", quoted = false
        var it = Array(text).makeIterator()
        var pending: Character? = nil
        while let ch = pending ?? it.next() {
            pending = nil
            if quoted {
                if ch == "\"" {
                    if let n = it.next() { if n == "\"" { cell.append("\"") } else { quoted = false; pending = n } } else { quoted = false }
                } else { cell.append(ch) }
            } else if ch == "\"" { quoted = true }
            else if ch == delim { row.append(cell); cell = "" }
            else if ch == "\n" || ch == "\r\n" { row.append(cell); rows.append(row); row = []; cell = "" }
            else if ch != "\r" { cell.append(ch) }
        }
        if !cell.isEmpty || !row.isEmpty { row.append(cell); rows.append(row) }
        return rows
    }

    static func column(_ ref: String) -> Int {
        var n = 0
        for ch in ref.uppercased() where ch.isLetter { n = n * 26 + Int(ch.asciiValue! - 64) }
        return max(0, n - 1)
    }

    static func xlsx(_ f: URL) throws -> [Sheet] {
        let dir = try Zip.unpack(f)
        defer { try? FileManager.default.removeItem(at: dir) }
        var shared: [String] = []
        if let s = try? XML.load(dir.appendingPathComponent("xl/sharedStrings.xml")) {
            shared = XML.nodes(s, "//si").map { si in XML.nodes(si, ".//t").compactMap(\.stringValue).joined() }
        }
        let wb = try XML.load(dir.appendingPathComponent("xl/workbook.xml"))
        var rels: [String: String] = [:]
        if let r = try? XML.load(dir.appendingPathComponent("xl/_rels/workbook.xml.rels")) {
            for n in XML.nodes(r, "//Relationship") {
                guard let e = n as? XMLElement, let id = e.attribute(forName: "Id")?.stringValue,
                      let t = e.attribute(forName: "Target")?.stringValue else { continue }
                rels[id] = t.hasPrefix("/") ? String(t.dropFirst()) : "xl/" + t
            }
        }
        var sheets: [Sheet] = []
        for (k, n) in XML.nodes(wb, "//sheets/sheet").enumerated() {
            guard let e = n as? XMLElement else { continue }
            let name = e.attribute(forName: "name")?.stringValue ?? "Sheet \(k + 1)"
            let rid = e.attributes?.first { $0.localName == "id" }?.stringValue ?? ""
            let path = rels[rid] ?? "xl/worksheets/sheet\(k + 1).xml"
            guard let ws = try? XML.load(dir.appendingPathComponent(path)) else { continue }
            var grid: [[String]] = []
            for (ri, row) in XML.nodes(ws, "//sheetData/row").enumerated() {
                var cells: [String] = []
                for (ci, cnode) in XML.nodes(row, "c").enumerated() {
                    guard let ce = cnode as? XMLElement else { continue }
                    let col = ce.attribute(forName: "r")?.stringValue.map(column) ?? ci
                    let t = ce.attribute(forName: "t")?.stringValue ?? ""
                    var v = XML.text(ce, "v")
                    if t == "s", let i = Int(v), i < shared.count { v = shared[i] }
                    else if t == "inlineStr" { v = XML.nodes(ce, ".//t").compactMap(\.stringValue).joined() }
                    else if t == "b" { v = v == "1" ? "TRUE" : "FALSE" }
                    else if let d = Double(v), t.isEmpty { v = Num.text((d * 1e6).rounded() / 1e6) }
                    while cells.count < col { cells.append("") }
                    if col < 200 { cells.append(v) }
                }
                let r = (row as? XMLElement)?.attribute(forName: "r")?.stringValue.flatMap { Int($0) } ?? (ri + 1)
                while grid.count < r - 1 && grid.count < 20000 { grid.append([]) }
                grid.append(cells)
            }
            sheets.append(Sheet(name: name, rows: trim(grid)))
        }
        return sheets
    }

    static func ods(_ f: URL) throws -> [Sheet] {
        let dir = try Zip.unpack(f)
        defer { try? FileManager.default.removeItem(at: dir) }
        let doc = try XML.load(dir.appendingPathComponent("content.xml"))
        var sheets: [Sheet] = []
        for table in XML.nodes(doc, "//table") {
            let name = (table as? XMLElement)?.attributes?.first { $0.localName == "name" }?.stringValue ?? "Sheet"
            var grid: [[String]] = []
            for row in XML.nodes(table, ".//table-row") {
                var cells: [String] = []
                for cell in (row.children ?? []) where cell.localName == "table-cell" || cell.localName == "covered-table-cell" {
                    let rep = Int((cell as? XMLElement)?.attributes?.first { $0.localName == "number-columns-repeated" }?.stringValue ?? "1") ?? 1
                    let text = XML.nodes(cell, ".//p").compactMap(\.stringValue).joined(separator: "\n")
                    for _ in 0..<min(rep, 200 - cells.count) { cells.append(text) }
                    if cells.count >= 200 { break }
                }
                let rrep = Int((row as? XMLElement)?.attributes?.first { $0.localName == "number-rows-repeated" }?.stringValue ?? "1") ?? 1
                for _ in 0..<min(rrep, 50) { grid.append(cells) }
                if grid.count > 20000 { break }
            }
            sheets.append(Sheet(name: name, rows: trim(grid)))
        }
        return sheets
    }

    /// Drops empty trailing rows and columns.
    static func trim(_ grid: [[String]]) -> [[String]] {
        var g = grid.map { row -> [String] in
            var r = row; while let l = r.last, l.isEmpty { r.removeLast() }; return r
        }
        while let l = g.last, l.isEmpty { g.removeLast() }
        return g
    }

    static func render(_ sheets: [Sheet], title: String, paper: String, to out: URL) throws {
        let w = try PDFWriter(out)
        let font = NSFont.systemFont(ofSize: 8)
        let bold = NSFont.boldSystemFont(ofSize: 8)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
        var pages = 0
        for sheet in sheets where !sheet.rows.isEmpty {
            let cols = sheet.rows.map(\.count).max() ?? 0
            guard cols > 0 else { continue }
            var widths = [CGFloat](repeating: 30, count: cols)
            for row in sheet.rows.prefix(500) {
                for (i, v) in row.enumerated() {
                    let wv = min(220, (v as NSString).size(withAttributes: attrs).width + 10)
                    widths[i] = max(widths[i], wv)
                }
            }
            let total = widths.reduce(0, +)
            let landscape = total > 520
            var page = PaperSize(rawValue: paper)?.size ?? PaperSize.a4.size
            if landscape { page = CGSize(width: page.height, height: page.width) }
            let m: CGFloat = 30
            let scale = min(1, (page.width - 2 * m) / total)
            let rowH: CGFloat = 13 * scale
            var r = 0
            while r < sheet.rows.count {
                pages += 1
                w.page(page) { ctx in
                    PDFOps.drawText("\(title) — \(sheet.name)", in: ctx, at: CGPoint(x: m, y: page.height - m + 10),
                                    font: NSFont.boldSystemFont(ofSize: 9), color: .darkGray, anchor: CGPoint(x: 0, y: 0.5))
                    var y = page.height - m - rowH
                    ctx.scaleBy(x: 1, y: 1)
                    while r < sheet.rows.count && y > m {
                        var x = m
                        let row = sheet.rows[r]
                        for i in 0..<cols {
                            let cw = widths[i] * scale
                            let cell = CGRect(x: x, y: y, width: cw, height: rowH)
                            ctx.setStrokeColor(CGColor(gray: 0.8, alpha: 1)); ctx.setLineWidth(0.3); ctx.stroke(cell)
                            if i < row.count, !row[i].isEmpty {
                                let isNum = Double(row[i].replacingOccurrences(of: ",", with: "")) != nil
                                let s = NSAttributedString(string: row[i].replacingOccurrences(of: "\n", with: " "), attributes: [
                                    .font: (r == 0 ? bold : font).withSize(8 * scale), .foregroundColor: NSColor.black])
                                PDFWriter.appKit(ctx) {
                                    ctx.saveGState(); ctx.clip(to: cell.insetBy(dx: 2, dy: 0))
                                    let sw = s.size().width
                                    s.draw(at: CGPoint(x: isNum ? cell.maxX - 3 * scale - sw : cell.minX + 3 * scale, y: cell.minY + 2.5 * scale))
                                    ctx.restoreGState()
                                }
                            }
                            x += cw
                        }
                        y -= rowH; r += 1
                    }
                }
            }
        }
        w.close()
        if pages == 0 { throw PDFOpError.message("The spreadsheet is empty.") }
    }
}
