import AppKit
import PDFKit
import UniformTypeIdentifiers

enum OrganizeOps {
    static let specs: [Tool: FeatureSpec] = [
        .assemble: FeatureSpec(
            title: "Assemble PDF", subtitle: "Pick pages from several PDFs and put them together",
            symbol: "square.stack.3d.up", color: Palette.organize, categories: [.organize], accepts: .both),
        .nUp: FeatureSpec(
            title: "Pages per sheet", subtitle: "Put 2, 4, 6, 9 or 16 pages on each sheet",
            symbol: "rectangle.split.2x2", color: Palette.organize, categories: [.organize], action: "Arrange",
            options: [
                .choice("per", "Pages per sheet", ["2", "4", "6", "8", "9", "16"], "4"),
                .choice("paper", "Sheet size", PaperSize.names, "A4"),
                .choice("order", "Order", ["Across, then down", "Down, then across"]),
                .toggle("border", "Draw a thin border around each page", true),
                .number("gap", "Space between pages", 4, 0, 20, unit: "mm"),
            ],
            run: nUp),
        .printPDF: FeatureSpec(
            title: "Print PDF", subtitle: "Send PDFs to your printer",
            symbol: "printer", color: Palette.organize, categories: [.organize], action: "Print…",
            options: [.choice("fit", "Page fit", ["Fit to paper", "Actual size"])],
            run: printPDF),
        .booklet: FeatureSpec(
            title: "Create booklet", subtitle: "Print, fold in the middle and staple",
            symbol: "book", color: Palette.organize, categories: [.organize], action: "Create booklet",
            options: [
                .choice("paper", "Sheet size", PaperSize.names, "A4"),
                .choice("binding", "Binding", ["Left (like a book)", "Right"]),
                .info("Print double-sided, flipping on the short edge, then fold the stack."),
            ],
            run: booklet),
        .poster: FeatureSpec(
            title: "Print PDF as poster", subtitle: "Spread one page across several sheets",
            symbol: "square.grid.3x3.topleft.filled", color: Palette.organize, categories: [.organize], action: "Make poster",
            options: [
                .choice("grid", "Sheets", ["2 × 2", "3 × 3", "4 × 4", "2 × 1", "3 × 2"], "2 × 2"),
                .choice("paper", "Sheet size", PaperSize.names, "A4"),
                .number("overlap", "Overlap for gluing", 10, 0, 30, unit: "mm"),
                .toggle("marks", "Cut marks and sheet labels", true),
                .text("pages", "Pages", "1", placeholder: "e.g. 1 or 1-3"),
            ],
            run: poster),
        .halve: FeatureSpec(
            title: "Halve PDF pages", subtitle: "Cut double pages (book scans) into single pages",
            symbol: "rectangle.split.2x1", color: Palette.organize, categories: [.organize], action: "Halve",
            options: [
                .choice("split", "Cut", ["Down the middle (left | right)", "Across the middle (top / bottom)"]),
                .toggle("rtl", "Right half first (right-to-left books)", false).when("split", "Down the middle (left | right)"),
            ],
            run: halve),
        .bookmarks: FeatureSpec(
            title: "Bookmark PDF", subtitle: "Add a clickable table of contents",
            symbol: "bookmark", color: Palette.organize, categories: [.organize], action: "Add bookmarks",
            options: [
                .choice("mode", "Bookmarks", ["My list", "One per page", "One per file (joins the files)"]),
                .area("list", "Title; page — one per line", "Introduction; 1\nChapter 1; 2", height: 100)
                    .when("mode", "My list"),
            ],
            run: bookmarks),
        .extractImages: FeatureSpec(
            title: "Extract PDF images", subtitle: "Save the pictures inside a PDF",
            symbol: "photo.on.rectangle", color: Palette.organize, categories: [.organize], action: "Extract images",
            options: [
                .number("min", "Skip pictures smaller than", 40, 0, 1000, unit: "px"),
                .choice("format", "Save as", ["Original format when possible", "PNG"]),
            ],
            run: extractImages),
        .copyText: FeatureSpec(
            title: "Copy from PDF", subtitle: "Select and copy text, or copy everything at once",
            symbol: "doc.on.clipboard", color: Palette.organize, categories: [.organize], screen: .editor(.copy)),
    ]

    // MARK: Pages per sheet

    static func grid(_ n: Int, landscapeSheet: Bool) -> (cols: Int, rows: Int) {
        switch n {
        case 2: return landscapeSheet ? (2, 1) : (1, 2)
        case 4: return (2, 2)
        case 6: return landscapeSheet ? (3, 2) : (2, 3)
        case 8: return landscapeSheet ? (4, 2) : (2, 4)
        case 9: return (3, 3)
        default: return (4, 4)
        }
    }

    static func nUp(_ c: FeatureContext) throws -> [URL] {
        try c.each { f in
            let doc = try PDFOps.open(f)
            guard let first = doc.page(at: 0) else { throw PDFOpError.noPages }
            let per = max(2, c.i("per"))
            let src = PDFOps.displaySize(first)
            // 2, 6 and 8 up turn the sheet so pages stay large
            let flip = [2, 6, 8].contains(per)
            let srcLandscape = src.width > src.height
            let sheet = PaperSize.named(c.s("paper"), landscape: flip ? !srcLandscape : srcLandscape)
            let (cols, rows) = grid(per, landscapeSheet: sheet.width > sheet.height)
            let gap = Units.mm(c.n("gap")), m: CGFloat = 18
            let cw = (sheet.width - 2 * m - CGFloat(cols - 1) * gap) / CGFloat(cols)
            let ch = (sheet.height - 2 * m - CGFloat(rows - 1) * gap) / CGFloat(rows)
            let out = c.out(for: f, " - \(per) per sheet")
            let w = try PDFWriter(out)
            var i = 0
            while i < doc.pageCount {
                w.page(sheet) { ctx in
                    for k in 0..<per where i + k < doc.pageCount {
                        guard let p = doc.page(at: i + k) else { continue }
                        let (col, row) = c.s("order").hasPrefix("Down") ? (k / rows, k % rows) : (k % cols, k / cols)
                        let cell = CGRect(x: m + CGFloat(col) * (cw + gap), y: sheet.height - m - CGFloat(row + 1) * ch - CGFloat(row) * gap,
                                          width: cw, height: ch)
                        p.draw(in: ctx, fitting: cell)
                        if c.b("border") {
                            let s = PDFOps.displaySize(p)
                            let sc = min(cell.width / s.width, cell.height / s.height)
                            let r = CGRect(x: cell.midX - s.width * sc / 2, y: cell.midY - s.height * sc / 2, width: s.width * sc, height: s.height * sc)
                            ctx.setStrokeColor(CGColor(gray: 0.7, alpha: 1)); ctx.setLineWidth(0.5); ctx.stroke(r)
                        }
                    }
                }
                i += per
            }
            w.close()
            return [out]
        }
    }

    // MARK: Print

    static func printPDF(_ c: FeatureContext) throws -> [URL] {
        var printed = 0
        for f in c.files {
            let doc = try PDFOps.open(f)
            let ok: Bool = Main.run {
                let info = NSPrintInfo.shared.copy() as! NSPrintInfo
                info.jobDisposition = .spool
                let scaling: PDFPrintScalingMode = c.s("fit") == "Actual size" ? .pageScaleNone : .pageScaleToFit
                guard let op = doc.printOperation(for: info, scalingMode: scaling, autoRotate: true) else { return false }
                op.jobTitle = f.lastPathComponent
                op.showsPrintPanel = true
                op.showsProgressPanel = true
                return op.run()
            }
            if ok { printed += 1 }
        }
        c.report = printed == 0 ? "Nothing was printed." : "Sent \(printed) file\(printed == 1 ? "" : "s") to the printer."
        return []
    }

    // MARK: Booklet

    static func booklet(_ c: FeatureContext) throws -> [URL] {
        try c.each { f in
            let doc = try PDFOps.open(f)
            let n = doc.pageCount
            guard n > 0 else { throw PDFOpError.noPages }
            let total = Int(ceil(Double(n) / 4)) * 4
            let sheet = PaperSize.named(c.s("paper"), landscape: true)
            let half = CGRect(x: 0, y: 0, width: sheet.width / 2, height: sheet.height)
            func page(_ k: Int) -> PDFPage? { k < n ? doc.page(at: k) : nil }
            let rtl = c.s("binding") == "Right"
            let out = c.out(for: f, " - booklet")
            let w = try PDFWriter(out)
            for s in 0..<(total / 4) {
                // front: last-first outside pair, back: inner pair
                var front = (total - 1 - 2 * s, 2 * s)
                var back = (2 * s + 1, total - 2 - 2 * s)
                if rtl { front = (front.1, front.0); back = (back.1, back.0) }
                for (l, r) in [front, back] {
                    w.page(sheet) { ctx in
                        page(l)?.draw(in: ctx, fitting: half.insetBy(dx: 10, dy: 10))
                        page(r)?.draw(in: ctx, fitting: half.offsetBy(dx: sheet.width / 2, dy: 0).insetBy(dx: 10, dy: 10))
                    }
                }
            }
            w.close()
            c.report = "\(total / 4) sheet\(total / 4 == 1 ? "" : "s") (\(total - n) blank page\(total - n == 1 ? "" : "s") added at the end)."
            return [out]
        }
    }

    // MARK: Poster

    static func poster(_ c: FeatureContext) throws -> [URL] {
        let parts = c.s("grid").split(separator: "×").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        let cols = parts.first ?? 2, rows = parts.count > 1 ? parts[1] : cols
        return try c.each { f in
            let doc = try PDFOps.open(f)
            let pages = (try? PageRanges.parse(c.s("pages").isEmpty ? "1" : c.s("pages"), pageCount: doc.pageCount)) ?? [0]
            let out = c.out(for: f, " - poster")
            let w = try PDFWriter(out)
            for idx in pages {
                guard let p = doc.page(at: idx) else { continue }
                let src = PDFOps.displaySize(p)
                let sheet = PaperSize.named(c.s("paper"), landscape: (src.width * CGFloat(rows)) > (src.height * CGFloat(cols)))
                let margin: CGFloat = 20
                let overlap = Units.mm(c.n("overlap"))
                let tile = CGSize(width: sheet.width - 2 * margin, height: sheet.height - 2 * margin)
                // the whole poster area, minus overlaps
                let poster = CGSize(width: tile.width * CGFloat(cols) - overlap * CGFloat(cols - 1),
                                    height: tile.height * CGFloat(rows) - overlap * CGFloat(rows - 1))
                let scale = min(poster.width / src.width, poster.height / src.height)
                let drawn = CGSize(width: src.width * scale, height: src.height * scale)
                let off = CGPoint(x: (poster.width - drawn.width) / 2, y: (poster.height - drawn.height) / 2)
                for r in 0..<rows { for col in 0..<cols {
                    w.page(sheet) { ctx in
                        ctx.saveGState()
                        ctx.clip(to: CGRect(x: margin, y: margin, width: tile.width, height: tile.height))
                        // tile (col, r) shows poster x from col*(tile.w - overlap), y from the top
                        let px = CGFloat(col) * (tile.width - overlap)
                        let pyTop = CGFloat(r) * (tile.height - overlap)
                        ctx.translateBy(x: margin - px + off.x, y: margin + tile.height + pyTop - poster.height + off.y)
                        ctx.scaleBy(x: scale, y: scale)
                        p.draw(with: .cropBox, to: ctx)
                        ctx.restoreGState()
                        if c.b("marks") {
                            ctx.setStrokeColor(CGColor(gray: 0.5, alpha: 1)); ctx.setLineWidth(0.4)
                            let b = CGRect(x: margin, y: margin, width: tile.width, height: tile.height)
                            for (x, y, dx, dy) in [(b.minX, b.minY, -1.0, -1.0), (b.maxX, b.minY, 1, -1), (b.minX, b.maxY, -1, 1), (b.maxX, b.maxY, 1, 1)] {
                                ctx.move(to: CGPoint(x: x, y: y + dy * 4)); ctx.addLine(to: CGPoint(x: x, y: y + dy * 14))
                                ctx.move(to: CGPoint(x: x + dx * 4, y: y)); ctx.addLine(to: CGPoint(x: x + dx * 14, y: y))
                            }
                            ctx.strokePath()
                            PDFOps.drawText("Page \(idx + 1) · row \(r + 1), column \(col + 1)", in: ctx,
                                            at: CGPoint(x: sheet.width / 2, y: 9), font: NSFont.systemFont(ofSize: 7), color: .gray)
                        }
                    }
                } }
            }
            w.close()
            return [out]
        }
    }

    // MARK: Halve

    static func halve(_ c: FeatureContext) throws -> [URL] {
        try c.each { f in
            let doc = try PDFOps.open(f)
            let vertical = c.s("split").hasPrefix("Down")
            let out = c.out(for: f, " - halved")
            let w = try PDFWriter(out)
            for i in 0..<doc.pageCount {
                guard let p = doc.page(at: i) else { continue }
                let s = PDFOps.displaySize(p)
                let half = vertical ? CGSize(width: s.width / 2, height: s.height) : CGSize(width: s.width, height: s.height / 2)
                var offsets: [CGPoint] = vertical ? [CGPoint(x: 0, y: 0), CGPoint(x: -s.width / 2, y: 0)]
                                                   : [CGPoint(x: 0, y: -s.height / 2), CGPoint(x: 0, y: 0)]
                if vertical && c.b("rtl") { offsets.reverse() }
                for o in offsets {
                    w.page(half) { ctx in
                        ctx.translateBy(x: o.x, y: o.y)
                        p.draw(with: .cropBox, to: ctx)
                    }
                }
            }
            w.close()
            return [out]
        }
    }

    // MARK: Bookmarks

    static func bookmarks(_ c: FeatureContext) throws -> [URL] {
        if c.s("mode").hasPrefix("One per file") {
            let bag = PDFOps.PageBag()
            var marks: [(String, Int)] = []
            for f in c.files {
                marks.append((PDFOps.baseName(f), bag.pages.count))
                try PDFOps.loadPages(f, into: bag)
            }
            let doc = PDFOps.makeDocument(bag.pages)
            Bookmarks.set(doc, marks)
            let out = c.out(c.files.count == 1 ? PDFOps.baseName(c.files[0]) + " - bookmarked" : "Bookmarked")
            try PDFOps.write(doc, to: out)
            return [out]
        }
        return try c.each { f in
            let doc = try PDFOps.open(f)
            var marks: [(String, Int)] = []
            if c.s("mode") == "One per page" {
                marks = (0..<doc.pageCount).map { i in
                    let first = doc.page(at: i)?.string?.split(separator: "\n").first.map { String($0.prefix(60)) } ?? ""
                    return (first.trimmingCharacters(in: .whitespaces).isEmpty ? "Page \(i + 1)" : "\(i + 1). \(first)", i)
                }
            } else {
                for line in c.s("list").split(separator: "\n") {
                    let parts = line.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
                    guard let title = parts.first, !title.isEmpty else { continue }
                    let page = parts.count > 1 ? (Int(parts[1]) ?? 1) : 1
                    guard page >= 1 && page <= doc.pageCount else {
                        throw PDFOpError.message("“\(title)” points to page \(page), but the PDF has \(doc.pageCount) pages.")
                    }
                    marks.append((title, page - 1))
                }
                if marks.isEmpty { throw PDFOpError.message("Add at least one line like “Chapter 1; 3”.") }
            }
            Bookmarks.set(doc, marks)
            let out = c.out(for: f, " - bookmarked")
            try PDFOps.write(doc, to: out)
            return [out]
        }
    }

    // MARK: Extract images

    static func extractImages(_ c: FeatureContext) throws -> [URL] {
        var skipped = 0
        let outs = try c.each { f in
            let doc = try PDFStructure.document(f)
            var outs: [URL] = []
            let base = PDFOps.baseName(f)
            for pn in 1...max(1, doc.numberOfPages) {
                guard let page = doc.page(at: pn) else { continue }
                for (k, img) in PDFStructure.images(page).enumerated() {
                    guard max(img.width, img.height) >= c.i("min") else { continue }
                    let name = "\(base) - page \(pn) image \(k + 1)"
                    let keep = c.s("format").hasPrefix("Original")
                    if keep, let jpeg = img.jpeg {
                        let out = c.out(name, "jpg"); try jpeg.write(to: out); outs.append(out); continue
                    }
                    if keep, let jpx = img.jpx {
                        let out = c.out(name, "jp2"); try jpx.write(to: out); outs.append(out); continue
                    }
                    var cg = img.image
                    if cg == nil, let d = img.jpeg ?? img.jpx, let src = CGImageSourceCreateWithData(d as CFData, nil) {
                        cg = CGImageSourceCreateImageAtIndex(src, 0, nil)
                    }
                    guard let cg, let data = PDFOps.encode(cg, type: .png) else { skipped += 1; continue }
                    let out = c.out(name, "png"); try data.write(to: out); outs.append(out)
                }
            }
            return outs
        }
        c.report = outs.isEmpty ? "No pictures were found inside." :
            "Saved \(outs.count) picture\(outs.count == 1 ? "" : "s")." + (skipped > 0 ? " \(skipped) in unusual formats were skipped." : "")
        return outs
    }
}
