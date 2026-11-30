import AppKit
import PDFKit
import Security

enum SecurityOps {
    static let specs: [Tool: FeatureSpec] = [
        .sign: FeatureSpec(
            title: "Sign PDF", subtitle: "Draw or type your signature onto a PDF",
            symbol: "signature", color: Palette.security, categories: [.security], action: "Sign",
            options: [
                .choice("how", "Signature", ["Draw it", "Type it"]),
                .signature().when("how", "Draw it"),
                .text("typed", "Your name", "", placeholder: "Alex Example").when("how", "Type it"),
                .choice("style", "Handwriting", ["Snell Roundhand", "Bradley Hand", "Noteworthy", "Zapfino"]).when("how", "Type it"),
                .choice("page", "Page", ["Last page", "First page", "Every page", "Page number…"]),
                .number("pageNo", "Page number", 1, 1, 9999).when("page", "Page number…"),
                .choice("where", "Place", ["Bottom right", "Bottom left", "Bottom centre", "Top right"]),
                .number("width", "Width", 55, 20, 150, unit: "mm"),
                .choice("ink", "Ink", ["Blue", "Black"]),
                .toggle("date", "Add today's date under it", true),
                .info("This places a picture of your signature. It is not a certificate-based digital signature."),
            ],
            run: sign),
        .redact: FeatureSpec(
            title: "Redact PDF", subtitle: "Black out names, numbers and other private text for good",
            symbol: "rectangle.inset.filled", color: Palette.security, categories: [.security], action: "Redact",
            options: [
                .area("terms", "Words to black out, one per line", "", height: 80),
                .toggle("emails", "E-mail addresses", false),
                .toggle("phones", "Phone numbers", false),
                .toggle("ibans", "IBANs (bank account numbers)", false),
                .toggle("case", "Match upper and lower case exactly", false),
                .info("Pages with blacked-out text are turned into pictures, so the hidden text is really gone. Other pages stay as they were."),
            ],
            run: redact),
        .stripMetadata: FeatureSpec(
            title: "Remove PDF metadata", subtitle: "Delete author, title, dates and other hidden details",
            symbol: "eye.slash", color: Palette.security, categories: [.security], action: "Remove metadata",
            options: [.toggle("annotations", "Also remove comments and notes", false)],
            run: strip),
        .passwordGen: FeatureSpec(
            title: "Generate password", subtitle: "Strong random passwords to protect your PDFs",
            symbol: "key", color: Palette.security, categories: [.security], accepts: .none, minFiles: 0, action: "Generate",
            options: [
                .number("length", "Length", 16, 6, 64, unit: "characters"),
                .number("count", "How many", 5, 1, 20),
                .toggle("upper", "Capital letters", true),
                .toggle("digits", "Numbers", true),
                .toggle("symbols", "Symbols", true),
                .toggle("plain", "Avoid look-alikes (0 O, 1 l I)", true),
            ],
            run: passwords),
    ]

    // MARK: Sign

    static func signatureImage(_ c: FeatureContext, ink: NSColor) -> NSImage? {
        if c.s("how") == "Draw it" {
            guard let drawn = c.signature else { return nil }
            return drawn
        }
        let name = c.s("typed").trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return nil }
        let font = NSFont(name: c.s("style"), size: 48) ?? NSFont.systemFont(ofSize: 44, weight: .light)
        let s = NSAttributedString(string: name, attributes: [.font: font, .foregroundColor: ink])
        let size = s.size()
        return NSImage(size: CGSize(width: size.width + 10, height: size.height + 6), flipped: false) { r in
            s.draw(at: CGPoint(x: 5, y: 3)); return true
        }
    }

    static func sign(_ c: FeatureContext) throws -> [URL] {
        let ink = c.s("ink") == "Black" ? NSColor.black : NSColor(srgbRed: 0.08, green: 0.2, blue: 0.6, alpha: 1)
        guard let sig = signatureImage(c, ink: ink) else {
            throw PDFOpError.message(c.s("how") == "Draw it" ? "Draw your signature in the box first." : "Type your name first.")
        }
        let date = DateFormatter.localizedString(from: Date(), dateStyle: .medium, timeStyle: .none)
        return try c.each { f in
            let out = c.out(for: f, " - signed")
            try PDFOps.stamp(f, to: out) { ctx, box, i, total in
                let wanted: Bool
                switch c.s("page") {
                case "First page": wanted = i == 0
                case "Every page": wanted = true
                case "Page number…": wanted = i == max(1, c.i("pageNo")) - 1
                default: wanted = i == total - 1
                }
                guard wanted else { return }
                let w = Units.mm(c.n("width"))
                let h = w * sig.size.height / max(sig.size.width, 1)
                let m: CGFloat = 40
                var x: CGFloat = box.maxX - m - w, y: CGFloat = box.minY + m + 14
                switch c.s("where") {
                case "Bottom left": x = box.minX + m
                case "Bottom centre": x = box.midX - w / 2
                case "Top right": y = box.maxY - m - h
                default: break
                }
                PDFWriter.appKit(ctx) { sig.draw(in: CGRect(x: x, y: y, width: w, height: h)) }
                if c.b("date") {
                    PDFOps.drawText(date, in: ctx, at: CGPoint(x: x + w / 2, y: y - 8), font: NSFont.systemFont(ofSize: 8),
                                    color: .darkGray)
                }
            }
            return [out]
        }
    }

    // MARK: Redact

    static func redact(_ c: FeatureContext) throws -> [URL] {
        var total = 0
        let outs = try c.each { f in
            let doc = try PDFOps.open(f)
            var boxes: [Int: [CGRect]] = [:]
            func add(_ sel: PDFSelection) {
                for p in sel.pages {
                    let i = doc.index(for: p)
                    for line in sel.selectionsByLine() where line.pages.contains(p) {
                        boxes[i, default: []].append(line.bounds(for: p).insetBy(dx: -1.5, dy: -1.5))
                    }
                }
            }
            let options: NSString.CompareOptions = c.b("case") ? [] : [.caseInsensitive]
            for term in c.s("terms").split(separator: "\n").map({ $0.trimmingCharacters(in: .whitespaces) }) where !term.isEmpty {
                for sel in doc.findString(term, withOptions: options) { add(sel) }
            }
            var patterns: [String] = []
            if c.b("emails") { patterns.append("[A-Z0-9._%+-]+@[A-Z0-9.-]+\\.[A-Z]{2,}") }
            if c.b("phones") { patterns.append("\\+?\\d[\\d ()/-]{6,}\\d") }
            if c.b("ibans") { patterns.append("\\b[A-Z]{2}\\d{2}(?: ?[A-Z0-9]{4}){3,7}(?: ?[A-Z0-9]{1,3})?\\b") }
            for pattern in patterns {
                let re = try NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
                for i in 0..<doc.pageCount {
                    guard let p = doc.page(at: i), let s = p.string else { continue }
                    for m in re.matches(in: s, range: NSRange(location: 0, length: (s as NSString).length)) {
                        if let sel = p.selection(for: m.range) { add(sel) }
                    }
                }
            }
            let count = boxes.values.reduce(0) { $0 + $1.count }
            total += count
            let out = c.out(for: f, " - redacted")
            let w = try PDFWriter(out)
            for i in 0..<doc.pageCount {
                guard let p = doc.page(at: i) else { continue }
                let size = PDFOps.displaySize(p)
                let rects = boxes[i] ?? []
                if rects.isEmpty {
                    w.page(size) { ctx in p.draw(with: .cropBox, to: ctx) }
                    continue
                }
                // Draw the boxes on the page in its own coordinates, then flatten the page into a picture.
                let tmp = PDFDocument()
                let copy = (p.copy() as? PDFPage) ?? p
                tmp.insert(copy, at: 0)
                for r in rects {
                    let a = PDFAnnotation(bounds: r, forType: .square, withProperties: nil)
                    a.color = .black; a.interiorColor = .black
                    copy.addAnnotation(a)
                }
                guard let img = PDFOps.render(copy, scale: 200.0 / 72) else { continue }
                let pic = Images.jpegImage(img, quality: 0.85) ?? img
                w.page(size) { ctx in ctx.draw(pic, in: CGRect(origin: .zero, size: size)) }
            }
            w.close()
            return [out]
        }
        c.report = total == 0 ? "Nothing matched, so nothing was blacked out. The copy is unchanged."
                              : "Blacked out \(total) place\(total == 1 ? "" : "s")."
        return outs
    }

    // MARK: Metadata

    static func strip(_ c: FeatureContext) throws -> [URL] {
        try c.each { f in
            let doc = try PDFOps.open(f)
            let fresh = PDFDocument()
            for i in 0..<doc.pageCount {
                guard let p = doc.page(at: i)?.copy() as? PDFPage else { continue }
                if c.b("annotations") {
                    for a in p.annotations where a.type != "Link" && a.type != "Widget" { p.removeAnnotation(a) }
                }
                fresh.insert(p, at: fresh.pageCount)
            }
            fresh.documentAttributes = [PDFDocumentAttribute.titleAttribute: "", PDFDocumentAttribute.authorAttribute: "",
                                        PDFDocumentAttribute.subjectAttribute: "", PDFDocumentAttribute.creatorAttribute: "",
                                        PDFDocumentAttribute.keywordsAttribute: [String]()]
            let out = c.out(for: f, " - clean")
            try PDFOps.write(fresh, to: out)
            return [out]
        }
    }

    // MARK: Passwords

    static func randomIndex(_ n: Int) -> Int {
        var r: UInt32 = 0
        _ = SecRandomCopyBytes(kSecRandomDefault, 4, &r)
        // reject the uneven tail so every character is equally likely
        let limit = UInt32.max - UInt32.max % UInt32(n)
        while r >= limit { _ = SecRandomCopyBytes(kSecRandomDefault, 4, &r) }
        return Int(r % UInt32(n))
    }

    static func passwords(_ c: FeatureContext) throws -> [URL] {
        var groups = ["abcdefghijkmnopqrstuvwxyz"]
        if c.b("upper") { groups.append("ABCDEFGHJKLMNPQRSTUVWXYZ") }
        if c.b("digits") { groups.append("23456789") }
        if c.b("symbols") { groups.append("!#$%&*+-=?@^_~") }
        if !c.b("plain") {
            groups[0] += "l"
            if c.b("upper") { groups[1] += "IO" }
            if c.b("digits") { groups[groups.count - (c.b("symbols") ? 2 : 1)] += "01" }
        }
        let all = Array(groups.joined())
        let length = max(6, c.i("length"))
        var list: [String] = []
        for _ in 0..<max(1, c.i("count")) {
            var chars = (0..<length).map { _ in all[randomIndex(all.count)] }
            // make sure every chosen kind appears at least once
            for (k, g) in groups.enumerated() {
                let ga = Array(g)
                if !chars.contains(where: { ga.contains($0) }) { chars[k % length] = ga[randomIndex(ga.count)] }
            }
            list.append(String(chars))
        }
        let bits = Int(Double(length) * log2(Double(all.count)))
        c.report = list.joined(separator: "\n") + "\n\nStrength: about \(bits) bits — \(bits >= 80 ? "very strong" : bits >= 60 ? "strong" : "fair")."
        return []
    }
}

enum CheckOps {
    static let specs: [Tool: FeatureSpec] = [
        .viewPDF: FeatureSpec(
            title: "View as PDF", subtitle: "Read PDFs and see other files as PDFs",
            symbol: "doc.viewfinder", color: Palette.view, categories: [.view, .desktop],
            accepts: .files(["pdf"] + ConvertTo.allInputs), screen: .editor(.reader)),
        .compare: FeatureSpec(
            title: "Compare PDFs", subtitle: "Find what changed between two versions",
            symbol: "arrow.left.arrow.right.square", color: Palette.view, categories: [.view], minFiles: 2, action: "Compare",
            options: [
                .info("The first file is the old version and the second the new one."),
                .toggle("visual", "Also make a PDF showing the changes side by side", true),
            ],
            run: compare),
        .searchPDFs: FeatureSpec(
            title: "Search in PDFs", subtitle: "Find words across many PDFs at once",
            symbol: "doc.text.magnifyingglass", color: Palette.view, categories: [.view], action: "Search",
            options: [
                .text("term", "Find", "", placeholder: "word or phrase"),
                .toggle("case", "Match upper and lower case", false),
                .toggle("whole", "Whole words only", false),
            ],
            run: search),
        .checkPDFA: FeatureSpec(
            title: "Check PDF/A", subtitle: "See whether a PDF is set up for long-term archiving",
            symbol: "archivebox", color: Palette.view, categories: [.view], action: "Check",
            options: [.info("Reads the PDF/A claim and checks the basics (fonts embedded, no password, metadata). Full certification needs a dedicated validator.")],
            run: checkPDFA),
        .verifySignatures: FeatureSpec(
            title: "Verify PDF signatures", subtitle: "Check digital signatures and whether the file changed since",
            symbol: "checkmark.shield", color: Palette.view, categories: [.view], action: "Verify", run: verify),
    ]

    // MARK: Compare

    static func lcsDiff(_ a: [String], _ b: [String]) -> [(Character, String)] {
        let n = a.count, m = b.count
        if n * m > 4_000_000 { return a.map { ("-", $0) } + b.map { ("+", $0) } }
        var dp = [[Int]](repeating: [Int](repeating: 0, count: m + 1), count: n + 1)
        for i in stride(from: n - 1, through: 0, by: -1) {
            for j in stride(from: m - 1, through: 0, by: -1) {
                dp[i][j] = a[i] == b[j] ? dp[i + 1][j + 1] + 1 : max(dp[i + 1][j], dp[i][j + 1])
            }
        }
        var out: [(Character, String)] = []
        var i = 0, j = 0
        while i < n && j < m {
            if a[i] == b[j] { out.append((" ", a[i])); i += 1; j += 1 }
            else if dp[i + 1][j] >= dp[i][j + 1] { out.append(("-", a[i])); i += 1 }
            else { out.append(("+", b[j])); j += 1 }
        }
        while i < n { out.append(("-", a[i])); i += 1 }
        while j < m { out.append(("+", b[j])); j += 1 }
        return out
    }

    static func compare(_ c: FeatureContext) throws -> [URL] {
        let a = try PDFOps.open(c.files[0]), b = try PDFOps.open(c.files[1])
        var lines: [String] = ["Old: \(c.files[0].lastPathComponent) (\(a.pageCount) pages)",
                               "New: \(c.files[1].lastPathComponent) (\(b.pageCount) pages)", ""]
        var changedPages = 0
        for i in 0..<max(a.pageCount, b.pageCount) {
            let ta = (i < a.pageCount ? a.page(at: i)?.string ?? "" : "").split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            let tb = (i < b.pageCount ? b.page(at: i)?.string ?? "" : "").split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            let diff = lcsDiff(ta, tb).filter { $0.0 != " " }
            if i >= a.pageCount { lines.append("Page \(i + 1): only in the new version"); changedPages += 1; continue }
            if i >= b.pageCount { lines.append("Page \(i + 1): removed in the new version"); changedPages += 1; continue }
            if diff.isEmpty { continue }
            changedPages += 1
            lines.append("Page \(i + 1):")
            for (k, (sign, text)) in diff.enumerated() where k < 40 {
                lines.append("  \(sign == "-" ? "− removed:" : "+ added:  ") \(text.prefix(140))")
            }
            if diff.count > 40 { lines.append("  … and \(diff.count - 40) more changed lines") }
        }
        lines.insert(changedPages == 0 ? "The text is the same on every page." : "Text differs on \(changedPages) page\(changedPages == 1 ? "" : "s").", at: 3)
        var outs: [URL] = []
        if c.b("visual") {
            let out = c.out("Comparison - \(PDFOps.baseName(c.files[0])) vs \(PDFOps.baseName(c.files[1]))")
            let w = try PDFWriter(out)
            var visualPages = 0
            for i in 0..<min(a.pageCount, b.pageCount) {
                guard let pa = a.page(at: i), let pb = b.page(at: i) else { continue }
                let sa = PDFOps.displaySize(pa), sb = PDFOps.displaySize(pb)
                let size = CGSize(width: sa.width + sb.width + 30, height: max(sa.height, sb.height) + 40)
                let marks = differences(pa, pb)
                if !marks.isEmpty { visualPages += 1 }
                w.page(size) { ctx in
                    ctx.setFillColor(CGColor(gray: 0.95, alpha: 1)); ctx.fill(CGRect(origin: .zero, size: size))
                    for (k, (p, s, x)) in [(pa, sa, CGFloat(10)), (pb, sb, sa.width + 20)].enumerated() {
                        ctx.saveGState()
                        ctx.translateBy(x: x, y: 10)
                        ctx.setFillColor(.white); ctx.fill(CGRect(origin: .zero, size: s))
                        p.draw(with: .cropBox, to: ctx)
                        ctx.setFillColor(CGColor(red: 1, green: 0.1, blue: 0.1, alpha: 0.28))
                        for r in marks { ctx.fill(CGRect(x: r.minX * s.width, y: r.minY * s.height, width: r.width * s.width, height: r.height * s.height)) }
                        ctx.restoreGState()
                        PDFOps.drawText(k == 0 ? "Old – page \(i + 1)" : "New – page \(i + 1)", in: ctx,
                                        at: CGPoint(x: x + s.width / 2, y: size.height - 16), font: NSFont.boldSystemFont(ofSize: 10), color: .darkGray)
                    }
                }
            }
            w.close()
            outs.append(out)
            lines.insert("Pages that look different: \(visualPages) (marked red in the comparison PDF).", at: 4)
        }
        c.report = lines.joined(separator: "\n")
        return outs
    }

    /// Areas (as 0...1 fractions of the page) where two pages look different.
    static func differences(_ a: PDFPage, _ b: PDFPage) -> [CGRect] {
        let w = 120, h = 160
        func pixels(_ p: PDFPage) -> [UInt8] {
            var px = [UInt8](repeating: 255, count: w * h)
            let g = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                              space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
            g.setFillColor(gray: 1, alpha: 1); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            p.draw(in: g, fitting: CGRect(x: 0, y: 0, width: w, height: h), fill: true)
            return px
        }
        let pa = pixels(a), pb = pixels(b)
        var out: [CGRect] = []
        let cell = 4
        for y in stride(from: 0, to: h, by: cell) { for x in stride(from: 0, to: w, by: cell) {
            var diff = 0
            for yy in y..<min(h, y + cell) { for xx in x..<min(w, x + cell) { diff += abs(Int(pa[yy * w + xx]) - Int(pb[yy * w + xx])) } }
            // memory row 0 is the top of the picture; page coordinates start at the bottom
            if diff > 40 * cell { out.append(CGRect(x: CGFloat(x) / CGFloat(w), y: 1 - CGFloat(min(h, y + cell)) / CGFloat(h),
                                                    width: CGFloat(cell) / CGFloat(w), height: CGFloat(cell) / CGFloat(h))) }
        } }
        return out
    }

    // MARK: Search

    static func search(_ c: FeatureContext) throws -> [URL] {
        let term = c.s("term").trimmingCharacters(in: .whitespaces)
        if term.isEmpty { throw PDFOpError.message("Type what to look for.") }
        var pattern = NSRegularExpression.escapedPattern(for: term)
        if c.b("whole") { pattern = "\\b" + pattern + "\\b" }
        let re = try NSRegularExpression(pattern: pattern, options: c.b("case") ? [] : [.caseInsensitive])
        var lines: [String] = []
        var hits = 0, filesHit = 0
        for f in c.files {
            guard let doc = try? PDFOps.open(f) else { lines.append("\(f.lastPathComponent): couldn't open"); continue }
            var mine: [String] = []
            for i in 0..<doc.pageCount {
                guard let s = doc.page(at: i)?.string else { continue }
                let ns = s as NSString
                for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
                    hits += 1
                    let start = max(0, m.range.location - 40), end = min(ns.length, m.range.location + m.range.length + 40)
                    let ctx = ns.substring(with: NSRange(location: start, length: end - start)).replacingOccurrences(of: "\n", with: " ")
                    if mine.count < 50 { mine.append("  page \(i + 1): …\(ctx)…") }
                }
            }
            if !mine.isEmpty { filesHit += 1; lines.append(f.lastPathComponent); lines += mine }
        }
        lines.insert(hits == 0 ? "“\(term)” wasn't found in \(c.files.count) file\(c.files.count == 1 ? "" : "s")."
                               : "Found “\(term)” \(hits) time\(hits == 1 ? "" : "s") in \(filesHit) of \(c.files.count) file\(c.files.count == 1 ? "" : "s").", at: 0)
        c.report = lines.joined(separator: "\n")
        return []
    }

    // MARK: PDF/A

    static func checkPDFA(_ c: FeatureContext) throws -> [URL] {
        var lines: [String] = []
        for f in c.files {
            lines.append("— \(f.lastPathComponent) —")
            let doc = try PDFStructure.document(f)
            let xmp = PDFStructure.xmp(doc)
            func tag(_ name: String) -> String? {
                guard let x = xmp else { return nil }
                for p in ["<pdfaid:\(name)>([^<]+)<", "pdfaid:\(name)=\"([^\"]+)\""] {
                    if let r = x.range(of: p, options: .regularExpression) {
                        let m = String(x[r])
                        return m.replacingOccurrences(of: "<pdfaid:\(name)>", with: "").replacingOccurrences(of: "pdfaid:\(name)=\"", with: "")
                            .trimmingCharacters(in: CharacterSet(charactersIn: "<\""))
                    }
                }
                return nil
            }
            var problems = 0
            if let part = tag("part") {
                lines.append("✓ Says it is PDF/A-\(part)\((tag("conformance") ?? "").lowercased())")
            } else {
                lines.append("✗ Doesn't say it is PDF/A (no PDF/A mark in its metadata)"); problems += 1
            }
            lines.append(xmp == nil ? "✗ No XMP metadata" : "✓ Has XMP metadata")
            if xmp == nil { problems += 1 }
            if doc.isEncrypted { lines.append("✗ Protected with a password (not allowed in PDF/A)"); problems += 1 }
            else { lines.append("✓ No password protection") }
            let fonts = PDFStructure.fonts(doc)
            let missing = fonts.filter { !$0.embedded }
            if missing.isEmpty { lines.append("✓ All \(fonts.count) font\(fonts.count == 1 ? " is" : "s are") embedded") }
            else { lines.append("✗ Fonts not embedded: " + missing.map(\.name).sorted().joined(separator: ", ")); problems += 1 }
            let att = (try? PDFStructure.attachments(f)) ?? []
            if !att.isEmpty { lines.append("⚠︎ Has \(att.count) attached file\(att.count == 1 ? "" : "s") (only allowed in PDF/A-3)") }
            lines.append(problems == 0 ? "Result: the basic checks pass." : "Result: \(problems) problem\(problems == 1 ? "" : "s") found.")
            lines.append("")
        }
        c.report = lines.joined(separator: "\n")
        return []
    }

    // MARK: Signatures

    static func verify(_ c: FeatureContext) throws -> [URL] {
        var lines: [String] = []
        for f in c.files {
            lines.append("— \(f.lastPathComponent) —")
            let doc = try PDFStructure.document(f)
            let sigs = PDFStructure.signatures(doc)
            if sigs.isEmpty { lines.append("No digital signatures in this PDF."); lines.append(""); continue }
            let file = try Data(contentsOf: f)
            for s in sigs {
                lines.append("Signature “\(s.field)”" + (s.signer.map { " by \($0)" } ?? ""))
                if let d = s.date { lines.append("  Signed: \(prettyDate(d))") }
                if let r = s.reason, !r.isEmpty { lines.append("  Reason: \(r)") }
                if let l = s.location, !l.isEmpty { lines.append("  Place: \(l)") }
                guard let contents = s.contents, s.byteRange.count == 4 else {
                    lines.append("  ⚠︎ The signature data is missing or unusual; it couldn't be checked."); continue
                }
                let r = s.byteRange
                guard r[0] >= 0, r[1] >= 0, r[2] >= 0, r[3] >= 0, r[0] + r[1] <= file.count, r[2] + r[3] <= file.count else {
                    lines.append("  ✗ The signature points outside the file — the file was damaged or changed."); continue
                }
                var signed = file.subdata(in: r[0]..<(r[0] + r[1]))
                signed.append(file.subdata(in: r[2]..<(r[2] + r[3])))
                let covers = r[2] + r[3] == file.count
                let result = checkCMS(contents: contents, signed: signed)
                lines.append("  " + result.integrity)
                if let who = result.signer { lines.append("  Certificate: \(who)") }
                lines.append("  " + result.trust)
                lines.append(covers ? "  ✓ Covers the whole file — nothing was added after signing."
                                    : "  ⚠︎ Content was added after this signature (later signatures or changes).")
            }
            lines.append("")
        }
        c.report = lines.joined(separator: "\n")
        return []
    }

    static func prettyDate(_ s: String) -> String {
        // D:YYYYMMDDHHmmSS…
        let d = s.hasPrefix("D:") ? String(s.dropFirst(2)) : s
        let a = Array(d)
        guard a.count >= 8 else { return s }
        var out = "\(String(a[0..<4]))-\(String(a[4..<6]))-\(String(a[6..<8]))"
        if a.count >= 12 { out += " \(String(a[8..<10])):\(String(a[10..<12]))" }
        return out
    }

    static func checkCMS(contents: Data, signed: Data) -> (integrity: String, trust: String, signer: String?) {
        // trailing zero padding in /Contents is normal; CMS ignores it
        var decoder: CMSDecoder?
        guard CMSDecoderCreate(&decoder) == errSecSuccess, let decoder else {
            return ("⚠︎ This Mac couldn't read the signature.", "", nil)
        }
        var trimmed = contents
        while let last = trimmed.last, last == 0, trimmed.count > 1 { trimmed.removeLast() }
        let feed = trimmed.withUnsafeBytes { CMSDecoderUpdateMessage(decoder, $0.baseAddress!, trimmed.count) }
        guard feed == errSecSuccess else { return ("⚠︎ The signature isn't in a format this Mac can check.", "", nil) }
        CMSDecoderSetDetachedContent(decoder, signed as CFData)
        guard CMSDecoderFinalizeMessage(decoder) == errSecSuccess else {
            return ("⚠︎ The signature couldn't be decoded.", "", nil)
        }
        var count = 0
        CMSDecoderGetNumSigners(decoder, &count)
        guard count > 0 else { return ("⚠︎ No signer found in the signature.", "", nil) }
        var status = CMSSignerStatus.unsigned
        var trust: SecTrust?
        var certResult: OSStatus = 0
        let policy = SecPolicyCreateBasicX509()
        CMSDecoderCopySignerStatus(decoder, 0, policy, true, &status, &trust, &certResult)
        var signer: String?
        var cert: SecCertificate?
        if CMSDecoderCopySignerCert(decoder, 0, &cert) == errSecSuccess, let cert {
            signer = SecCertificateCopySubjectSummary(cert) as String?
        }
        let integrity: String
        switch status {
        case .valid, .needsDetachedContent: integrity = "✓ The signed content is unchanged."
        case .invalidSignature: integrity = "✗ The signature doesn't match the content — the document was changed."
        case .invalidCert: integrity = "✓ The signed content is unchanged (certificate problem below)."
        default: integrity = "⚠︎ The signature couldn't be confirmed."
        }
        var trusted = false
        if let trust { trusted = SecTrustEvaluateWithError(trust, nil) }
        let trustText = trusted ? "✓ The signer's certificate is trusted by this Mac."
                                : "⚠︎ The signer's certificate isn't trusted by this Mac (unknown or expired issuer)."
        return (integrity, trustText, signer)
    }
}

enum DesktopOps {
    static let servicesFolder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/PDF Services")
    static let linkName = "Open in pagecraft"

    static let specs: [Tool: FeatureSpec] = [
        .printMenu: FeatureSpec(
            title: "PDF printer", subtitle: "Make PDFs from any app's Print window, straight into pagecraft",
            symbol: "printer.dotmatrix", color: Palette.desktop, categories: [.desktop], accepts: .none, minFiles: 0,
            action: "Add to the Print window",
            options: [
                .choice("do", "Choose", ["Add “Open in pagecraft” to the Print window", "Remove it again"]),
                .info("Afterwards, in any app choose File › Print, open the PDF menu at the bottom and pick “Open in pagecraft”. The printout opens in the page organizer."),
            ],
            run: printMenu),
    ]

    static func printMenu(_ c: FeatureContext) throws -> [URL] {
        let fm = FileManager.default
        let link = servicesFolder.appendingPathComponent(linkName)
        if c.s("do").hasPrefix("Remove") {
            try? fm.removeItem(at: link)
            c.report = "Removed “Open in pagecraft” from the Print window."
            return []
        }
        let app = Bundle.main.bundleURL
        guard app.pathExtension == "app" else {
            throw PDFOpError.message("Open pagecraft from the Applications folder (the installed app) and try again.")
        }
        try fm.createDirectory(at: servicesFolder, withIntermediateDirectories: true)
        try? fm.removeItem(at: link)
        try fm.createSymbolicLink(at: link, withDestinationURL: app)
        c.report = "Done. In any app, choose File › Print, then PDF › “Open in pagecraft”."
        return []
    }
}
