import AppKit
import PDFKit

enum EditOps {
    static let specs: [Tool: FeatureSpec] = [
        .editPDF: FeatureSpec(
            title: "Edit PDF", subtitle: "Add text, shapes and cover up parts of pages",
            symbol: "pencil.tip.crop.circle", color: Palette.edit, categories: [.edit], screen: .editor(.edit)),
        .annotate: FeatureSpec(
            title: "Annotate PDF", subtitle: "Highlight, underline, add notes and comments",
            symbol: "highlighter", color: Palette.edit, categories: [.edit], screen: .editor(.annotate)),
        .fillForm: FeatureSpec(
            title: "Fill out PDF", subtitle: "Type into PDF forms and save them",
            symbol: "character.cursor.ibeam", color: Palette.edit, categories: [.edit], screen: .editor(.fill)),
        .makeFillable: FeatureSpec(
            title: "Make PDF fillable", subtitle: "Turn blank lines and boxes into form fields",
            symbol: "rectangle.and.pencil.and.ellipsis", color: Palette.edit, categories: [.edit], action: "Make fillable",
            options: [
                .toggle("lines", "Blank lines (____ or ……) become text boxes", true),
                .toggle("boxes", "Boxes like [ ] or ☐ become tick boxes", true),
                .info("Works on PDFs with real text. For scans, run PDF OCR first."),
            ],
            run: makeFillable),
        .overlay: FeatureSpec(
            title: "PDF Overlay", subtitle: "Lay one PDF over another, like letterhead",
            symbol: "square.2.layers.3d", color: Palette.edit, categories: [.edit], minFiles: 2, action: "Overlay",
            options: [
                .info("The first file is the document; the second is laid over it (for example a letterhead)."),
                .choice("pages", "Overlay pages", ["Use the first overlay page on every page", "Page by page"]),
                .choice("where", "Place the overlay", ["On top", "Underneath"],
                        hint: "Underneath only shows through where the document's page is see-through."),
                .number("opacity", "Overlay strength", 100, 10, 100, step: 5, unit: "%"),
            ],
            run: overlay),
        .crop: FeatureSpec(
            title: "Crop PDF", subtitle: "Trim white margins or cut off page edges",
            symbol: "crop", color: Palette.edit, categories: [.edit], action: "Crop",
            options: [
                .choice("mode", "How", ["Trim white margins", "Cut fixed margins"]),
                .number("pad", "Keep around the content", 5, 0, 30, unit: "mm").when("mode", "Trim white margins"),
                .number("top", "Top", 10, 0, 150, unit: "mm").when("mode", "Cut fixed margins"),
                .number("bottom", "Bottom", 10, 0, 150, unit: "mm").when("mode", "Cut fixed margins"),
                .number("left", "Left", 10, 0, 150, unit: "mm").when("mode", "Cut fixed margins"),
                .number("right", "Right", 10, 0, 150, unit: "mm").when("mode", "Cut fixed margins"),
            ],
            run: crop),
        .pageSize: FeatureSpec(
            title: "Change PDF page size", subtitle: "Put pages on A4, A3, Letter and more",
            symbol: "arrow.up.left.and.arrow.down.right", color: Palette.edit, categories: [.edit], action: "Change size",
            options: [
                .choice("paper", "New size", PaperSize.names, "A4"),
                .choice("orientation", "Orientation", ["Same as each page", "Portrait", "Landscape"]),
                .choice("scale", "Content", ["Scale to fit", "Keep its size, centred"]),
            ],
            run: pageSize),
        .pdfInfo: FeatureSpec(
            title: "PDF info", subtitle: "Pages, sizes, fonts, security and details of a PDF",
            symbol: "info.square", color: Palette.edit, categories: [.edit], action: "Show info", run: info),
    ]

    // MARK: Make fillable

    static func makeFillable(_ c: FeatureContext) throws -> [URL] {
        var total = 0
        let outs = try c.each { f in
            let doc = try PDFOps.open(f)
            var count = 0
            for i in 0..<doc.pageCount {
                guard let page = doc.page(at: i), let text = page.string as NSString? else { continue }
                var patterns: [(String, Bool)] = []
                if c.b("lines") { patterns.append(("_{3,}|\\.{5,}|…{3,}", false)) }
                if c.b("boxes") { patterns.append(("\\[ \\]|☐|□", true)) }
                for (pattern, tick) in patterns {
                    let re = try NSRegularExpression(pattern: pattern)
                    for m in re.matches(in: text as String, range: NSRange(location: 0, length: text.length)) {
                        guard let sel = page.selection(for: m.range) else { continue }
                        var r = sel.bounds(for: page)
                        guard r.width > 2 else { continue }
                        let a: PDFAnnotation
                        if tick {
                            let s = max(10, r.height)
                            r = CGRect(x: r.midX - s / 2, y: r.midY - s / 2, width: s, height: s)
                            a = PDFAnnotation(bounds: r, forType: .widget, withProperties: nil)
                            a.widgetFieldType = .button
                            a.widgetControlType = .checkBoxControl
                        } else {
                            r = CGRect(x: r.minX, y: r.minY, width: r.width, height: max(14, r.height + 4))
                            a = PDFAnnotation(bounds: r, forType: .widget, withProperties: nil)
                            a.widgetFieldType = .text
                            a.font = NSFont.systemFont(ofSize: max(8, min(12, r.height - 3)))
                            a.widgetStringValue = ""
                        }
                        a.fieldName = "field_\(i + 1)_\(count + 1)"
                        a.backgroundColor = NSColor(srgbRed: 0.9, green: 0.94, blue: 1, alpha: 0.6)
                        page.addAnnotation(a)
                        count += 1
                    }
                }
            }
            total += count
            let out = c.out(for: f, " - fillable")
            try PDFOps.write(doc, to: out)
            return [out]
        }
        c.report = total == 0 ? "No blank lines or boxes were found, so no fields were added."
                              : "Added \(total) form field\(total == 1 ? "" : "s")."
        return outs
    }

    // MARK: Overlay

    static func overlay(_ c: FeatureContext) throws -> [URL] {
        let base = try PDFOps.open(c.files[0])
        let over = PDFOps.isImage(c.files[1]) ? try PDFOps.imageDocument(c.files[1]) : try PDFOps.open(c.files[1])
        guard over.pageCount > 0 else { throw PDFOpError.noPages }
        let alpha = CGFloat(max(10, min(100, c.n("opacity")))) / 100
        let out = c.out(for: c.files[0], " - overlay")
        let w = try PDFWriter(out)
        for i in 0..<base.pageCount {
            guard let p = base.page(at: i) else { continue }
            let size = PDFOps.displaySize(p)
            let rect = CGRect(origin: .zero, size: size)
            let op: PDFPage? = c.s("pages") == "Page by page" ? (i < over.pageCount ? over.page(at: i) : nil) : over.page(at: 0)
            w.page(size) { ctx in
                func drawOverlay() {
                    guard let op else { return }
                    ctx.saveGState(); ctx.setAlpha(alpha); op.draw(in: ctx, fitting: rect); ctx.restoreGState()
                }
                if c.s("where") == "Underneath" { drawOverlay(); p.draw(with: .cropBox, to: ctx) }
                else { p.draw(with: .cropBox, to: ctx); drawOverlay() }
            }
        }
        w.close()
        return [out]
    }

    // MARK: Crop

    static func contentBounds(_ page: PDFPage) -> CGRect? {
        let box = page.bounds(for: .cropBox)
        let scale: CGFloat = 1
        let w = Int(box.width * scale), h = Int(box.height * scale)
        guard w > 0, h > 0 else { return nil }
        var pixels = [UInt8](repeating: 255, count: w * h)
        guard let g = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { return nil }
        g.setFillColor(gray: 1, alpha: 1); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        g.scaleBy(x: scale, y: scale)
        g.translateBy(x: -box.minX, y: -box.minY)
        // draw unrotated so pixel positions match the page's own coordinates
        if let cg = page.pageRef { g.drawPDFPage(cg) }
        var minX = w, minY = h, maxX = -1, maxY = -1
        for y in 0..<h { for x in 0..<w where pixels[y * w + x] < 240 {
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
        } }
        guard maxX >= minX, maxY >= minY else { return nil }
        // memory row 0 is the top of the page
        return CGRect(x: box.minX + CGFloat(minX) / scale, y: box.minY + CGFloat(h - 1 - maxY) / scale,
                      width: CGFloat(maxX - minX + 1) / scale, height: CGFloat(maxY - minY + 1) / scale)
    }

    static func crop(_ c: FeatureContext) throws -> [URL] {
        try c.each { f in
            let doc = try PDFOps.open(f)
            for i in 0..<doc.pageCount {
                guard let p = doc.page(at: i) else { continue }
                let box = p.bounds(for: .cropBox)
                var r: CGRect
                if c.s("mode") == "Cut fixed margins" {
                    // margins are given as the reader sees the page; map them through the rotation
                    var t = Units.mm(c.n("top")), b = Units.mm(c.n("bottom")), l = Units.mm(c.n("left")), rr = Units.mm(c.n("right"))
                    switch (p.rotation % 360 + 360) % 360 {
                    case 90: (t, rr, b, l) = (l, t, rr, b)
                    case 180: (t, b, l, rr) = (b, t, rr, l)
                    case 270: (t, l, b, rr) = (rr, t, l, b)
                    default: break
                    }
                    r = CGRect(x: box.minX + l, y: box.minY + b, width: box.width - l - rr, height: box.height - t - b)
                } else {
                    guard let content = contentBounds(p) else { continue }
                    let pad = Units.mm(c.n("pad"))
                    r = content.insetBy(dx: -pad, dy: -pad).intersection(box)
                }
                guard r.width > 20, r.height > 20 else { continue }
                p.setBounds(r, for: .cropBox)
            }
            let out = c.out(for: f, " - cropped")
            try PDFOps.write(doc, to: out)
            return [out]
        }
    }

    // MARK: Page size

    static func pageSize(_ c: FeatureContext) throws -> [URL] {
        try c.each { f in
            let doc = try PDFOps.open(f)
            let out = c.out(for: f, " - \(c.s("paper"))")
            let w = try PDFWriter(out)
            for i in 0..<doc.pageCount {
                guard let p = doc.page(at: i) else { continue }
                let src = PDFOps.displaySize(p)
                let landscape: Bool
                switch c.s("orientation") {
                case "Portrait": landscape = false
                case "Landscape": landscape = true
                default: landscape = src.width > src.height
                }
                let size = PaperSize.named(c.s("paper"), landscape: landscape)
                w.page(size) { ctx in
                    if c.s("scale") == "Keep its size, centred" {
                        ctx.translateBy(x: (size.width - src.width) / 2, y: (size.height - src.height) / 2)
                        p.draw(with: .cropBox, to: ctx)
                    } else {
                        p.draw(in: ctx, fitting: CGRect(origin: .zero, size: size))
                    }
                }
            }
            w.close()
            return [out]
        }
    }

    // MARK: Info

    static func info(_ c: FeatureContext) throws -> [URL] {
        var lines: [String] = []
        for f in c.files {
            let doc = try PDFOps.open(f)
            let cg = try PDFStructure.document(f)
            lines.append("— \(f.lastPathComponent) —")
            lines.append("File size: \(SizeText.format(PDFOps.fileSize(f)))")
            lines.append("PDF version: \(doc.majorVersion).\(doc.minorVersion)")
            lines.append("Pages: \(doc.pageCount)")
            var sizes: [String: Int] = [:]
            for i in 0..<doc.pageCount { if let p = doc.page(at: i) { sizes[PaperSize.describe(PDFOps.displaySize(p)), default: 0] += 1 } }
            for (k, v) in sizes.sorted(by: { $0.value > $1.value }) { lines.append("  \(v) × \(k)") }
            let a = doc.documentAttributes ?? [:]
            for (key, label) in [(PDFDocumentAttribute.titleAttribute, "Title"), (.authorAttribute, "Author"),
                                 (.subjectAttribute, "Subject"), (.creatorAttribute, "Made with"),
                                 (.producerAttribute, "PDF producer")] {
                if let v = a[key] as? String, !v.isEmpty { lines.append("\(label): \(v)") }
            }
            if let k = a[PDFDocumentAttribute.keywordsAttribute] {
                let s = (k as? [String])?.joined(separator: ", ") ?? "\(k)"
                if !s.isEmpty { lines.append("Keywords: \(s)") }
            }
            let df = DateFormatter(); df.dateStyle = .medium; df.timeStyle = .short
            if let d = a[PDFDocumentAttribute.creationDateAttribute] as? Date { lines.append("Created: \(df.string(from: d))") }
            if let d = a[PDFDocumentAttribute.modificationDateAttribute] as? Date { lines.append("Changed: \(df.string(from: d))") }
            lines.append("Password: \(doc.isEncrypted ? "yes" : "no")")
            if doc.isEncrypted {
                lines.append("  Printing allowed: \(doc.allowsPrinting ? "yes" : "no"); copying allowed: \(doc.allowsCopying ? "yes" : "no")")
            }
            let textChars = (0..<min(doc.pageCount, 20)).reduce(0) { $0 + (doc.page(at: $1)?.string?.count ?? 0) }
            lines.append("Text: \(textChars > 0 ? "yes, searchable" : "none found (scanned pages? try PDF OCR)")")
            let ann = (0..<doc.pageCount).reduce(0) { $0 + (doc.page(at: $1)?.annotations.filter { $0.type != "Widget" && $0.type != "Link" }.count ?? 0) }
            let links = (0..<doc.pageCount).reduce(0) { $0 + (doc.page(at: $1)?.annotations.filter { $0.type == "Link" }.count ?? 0) }
            lines.append("Form fields: \(PDFStructure.formFieldCount(cg))")
            lines.append("Comments and notes: \(ann); links: \(links)")
            lines.append("Bookmarks: \(doc.outlineRoot?.numberOfChildren ?? 0)")
            lines.append("Signatures: \(PDFStructure.signatures(cg).count)")
            lines.append("Attachments: \((try? PDFStructure.attachments(f).count) ?? 0)")
            let fonts = PDFStructure.fonts(cg).sorted { $0.name < $1.name }
            lines.append("Fonts: \(fonts.count)")
            for fi in fonts.prefix(40) { lines.append("  \(fi.name)\(fi.embedded ? "" : " (not embedded)")") }
            lines.append("")
        }
        c.report = lines.joined(separator: "\n")
        return []
    }
}
