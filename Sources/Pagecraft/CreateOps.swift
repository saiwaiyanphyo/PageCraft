import AppKit
import CoreImage
import PDFKit
import Vision

enum CreateOps {
    static let paperChoice = OptionSpec.choice("paper", "Paper", PaperSize.names, "A4")

    static let specs: [Tool: FeatureSpec] = [
        .writePDF: FeatureSpec(
            title: "Write PDF", subtitle: "Type a letter or note and save it as a PDF",
            symbol: "square.and.pencil", color: Palette.create, categories: [.create], accepts: .none,
            minFiles: 0, action: "Save as PDF",
            options: [
                .text("title", "Title", "", placeholder: "Optional heading"),
                .area("body", "Text", "Dear reader,\n\nWrite your text here.\n\nKind regards", height: 220),
                .choice("font", "Font", ["Sans serif", "Serif", "Monospaced"]),
                .number("size", "Text size", 12, 8, 32, unit: "pt"),
                paperChoice,
                .number("margin", "Margins", 25, 5, 60, unit: "mm"),
            ],
            run: writePDF),
        .cameraPDF: FeatureSpec(
            title: "Create PDF with a camera", subtitle: "Take photos of papers with your Mac's or iPhone's camera",
            symbol: "camera", color: Palette.create, categories: [.create], accepts: .none, minFiles: 0,
            screen: .camera),
        .straighten: FeatureSpec(
            title: "Straighten scans", subtitle: "Find the paper in photos, crop it and square it up",
            symbol: "perspective", color: Palette.create, categories: [.create], accepts: .both,
            action: "Straighten",
            options: [
                .choice("look", "Look", ["Original colours", "Black & white document", "Greyscale"]),
                .choice("paper", "Page size", ["Same as the paper", "A4", "US Letter"]),
                .toggle("combine", "Put all pages in one PDF", true),
                .info("Works on photos and on PDF pages. Pages where no paper edge is found are kept as they are."),
            ],
            run: straighten),
        .webToPDF: FeatureSpec(
            title: "Webpage to PDF", subtitle: "Save any web page as a PDF",
            symbol: "globe", color: Palette.create, categories: [.create], accepts: .none, minFiles: 0,
            action: "Save page",
            options: [
                .text("url", "Web address", "https://example.com", placeholder: "https://…"),
                .choice("width", "Layout", ["Desktop", "Tablet", "Phone"]),
                paperChoice,
                .number("margin", "Margins", 10, 0, 40, unit: "mm"),
                .info("This tool loads the page from the internet."),
            ],
            run: webToPDF),
        .collage: FeatureSpec(
            title: "Create photo collage", subtitle: "Arrange several photos on one page",
            symbol: "rectangle.3.group", color: Palette.create, categories: [.create], accepts: .images,
            minFiles: 2, action: "Create collage",
            options: [
                .text("title", "Title", "", placeholder: "Optional"),
                .number("columns", "Columns", 0, 0, 8, hint: "0 picks the best number for you."),
                paperChoice,
                .choice("orientation", "Orientation", ["Landscape", "Portrait"]),
                .number("spacing", "Space between photos", 4, 0, 30, unit: "mm"),
                .choice("background", "Background", ["White", "Black", "Light grey", "Cream"]),
                .choice("fit", "Photos", ["Fill each cell", "Show whole photo"]),
            ],
            run: collage),
        .card: FeatureSpec(
            title: "Create card", subtitle: "A folded greeting card ready to print",
            symbol: "envelope.open", color: Palette.create, categories: [.create], accepts: .images, minFiles: 0,
            action: "Create card",
            options: [
                .info("Optional: add a photo for the front."),
                .text("front", "Front title", "Happy Birthday"),
                .text("frontSub", "Front line", "", placeholder: "Optional"),
                .area("inside", "Message inside", "Wishing you a wonderful day!", height: 90),
                .text("from", "From", "", placeholder: "Your name"),
                .choice("colour", "Colour", ["Teal", "Rose", "Gold", "Navy", "Forest"]),
                .choice("paper", "Paper", ["A4 (folds to A5)", "US Letter (folds in half)"]),
            ],
            run: card),
        .formCreate: FeatureSpec(
            title: "Create PDF form", subtitle: "A fillable form with text boxes, tick boxes and lists",
            symbol: "list.bullet.rectangle", color: Palette.create, categories: [.create], accepts: .none,
            minFiles: 0, action: "Create form",
            options: [
                .text("title", "Form title", "Registration form"),
                .area("intro", "Introduction", "Please fill out this form.", height: 50),
                .area("fields", "Fields, one per line",
                      "Full name\nEmail\nPhone\nDate of birth\nCountry [Germany, France, Spain, Other]\nComments [long]\nI agree to the terms [tick]",
                      height: 150,
                      hint: "Add [tick] for a tick box, [long] for a big text box, or [A, B, C] for a list."),
                paperChoice,
            ],
            run: formCreate),
        .jobApplication: FeatureSpec(
            title: "Create PDF job application", subtitle: "Cover page, letter, CV and certificates in one PDF",
            symbol: "person.text.rectangle", color: Palette.create, categories: [.create], accepts: .both,
            action: "Create application",
            options: [
                .info("Add your CV and certificates in the order they should appear."),
                .text("name", "Your name", "", placeholder: "Alex Example"),
                .text("position", "Position", "", placeholder: "Job title"),
                .text("company", "Company", "", placeholder: "Company name"),
                .area("contact", "Contact details", "", height: 50),
                .area("letter", "Cover letter", "", height: 120, hint: "Leave empty to skip the letter page."),
                .toggle("cover", "Add a cover page", true),
                .toggle("bookmarks", "Add bookmarks for each part", true),
            ],
            run: jobApplication),
        .qrCode: FeatureSpec(
            title: "Generate QR code", subtitle: "Turn a link or text into a QR code",
            symbol: "qrcode", color: Palette.create, categories: [.create], accepts: .none, minFiles: 0,
            action: "Create QR code",
            options: [
                .area("text", "Link or text", "https://example.com", height: 60),
                .choice("format", "Save as", ["PNG and PDF", "PNG", "PDF"]),
                .number("size", "Picture size", 1024, 128, 4096, step: 64, unit: "px"),
                .choice("level", "Error correction", ["Medium", "Low", "Quartile", "High"],
                        hint: "Higher levels still scan when part of the code is damaged."),
                .choice("colour", "Colour", ["Black", "Navy", "Teal", "Maroon"]),
            ],
            run: qrCode),
    ]

    // MARK: Write PDF

    static func font(_ name: String, _ size: CGFloat, bold: Bool = false) -> NSFont {
        switch name {
        case "Serif":
            return NSFont(name: bold ? "Times New Roman Bold" : "Times New Roman", size: size) ?? NSFont.systemFont(ofSize: size)
        case "Monospaced":
            return NSFont.monospacedSystemFont(ofSize: size, weight: bold ? .bold : .regular)
        default:
            return bold ? NSFont.boldSystemFont(ofSize: size) : NSFont.systemFont(ofSize: size)
        }
    }

    static func writePDF(_ c: FeatureContext) throws -> [URL] {
        let size = CGFloat(max(6, c.n("size")))
        let text = NSMutableAttributedString()
        let title = c.s("title").trimmingCharacters(in: .whitespaces)
        if !title.isEmpty {
            text.append(NSAttributedString(string: title + "\n\n", attributes: [
                .font: font(c.s("font"), size * 1.6, bold: true), .foregroundColor: NSColor.black]))
        }
        text.append(TextLayout.plain(c.s("body"), size: size, font: font(c.s("font"), size)))
        let out = c.out(title.isEmpty ? "Document" : title)
        try TextLayout.pdf([text], pageSize: PaperSize.named(c.s("paper")), margin: Units.mm(c.n("margin")), to: out)
        return [out]
    }

    // MARK: Straighten scans

    static func straighten(_ c: FeatureContext) throws -> [URL] {
        var pages: [(CGImage, URL)] = []
        var digital = Set<Int>()   // pages with real text aren't photos of paper; leave their shape alone
        for f in c.files {
            c.progress("Reading \(f.lastPathComponent)…")
            if PDFOps.isPDF(f) {
                let doc = try PDFOps.open(f)
                for i in 0..<doc.pageCount {
                    if let p = doc.page(at: i), let img = PDFOps.render(p, scale: 200.0 / 72) {
                        if (p.string?.trimmingCharacters(in: .whitespacesAndNewlines).count ?? 0) > 20 { digital.insert(pages.count) }
                        pages.append((img, f))
                    }
                }
            } else if let src = CGImageSourceCreateWithURL(f as CFURL, nil),
                      let img = CGImageSourceCreateImageAtIndex(src, 0,
                          [kCGImageSourceShouldAllowFloat: false] as CFDictionary) {
                pages.append((Images.upright(img, source: src), f))
            }
        }
        guard !pages.isEmpty else { throw PDFOpError.noPages }
        var found = 0
        let fixed: [(CGImage, URL)] = pages.enumerated().map { n, item in
            c.progress("Straightening page \(n + 1) of \(pages.count)…")
            var img = item.0
            if !digital.contains(n), let s = Scan.straighten(img) { img = s; found += 1 }
            return (Scan.look(img, c.s("look")), item.1)
        }
        func write(_ items: [(CGImage, URL)], to out: URL) throws {
            let w = try PDFWriter(out)
            for (img, _) in items {
                let natural = CGSize(width: CGFloat(img.width) * 72 / 200, height: CGFloat(img.height) * 72 / 200)
                var size = natural
                if c.s("paper") == "A4" || c.s("paper") == "US Letter" {
                    size = PaperSize.named(c.s("paper"), landscape: natural.width > natural.height)
                }
                let jpeg = Images.jpegImage(img, quality: 0.8) ?? img
                w.page(size) { ctx in
                    ctx.setFillColor(.white); ctx.fill(CGRect(origin: .zero, size: size))
                    let s = min(size.width / natural.width, size.height / natural.height)
                    let r = CGRect(x: (size.width - natural.width * s) / 2, y: (size.height - natural.height * s) / 2,
                                   width: natural.width * s, height: natural.height * s)
                    ctx.interpolationQuality = .high
                    ctx.draw(jpeg, in: r)
                }
            }
            w.close()
        }
        var outs: [URL] = []
        if c.b("combine") {
            let out = c.out(c.files.count == 1 ? PDFOps.baseName(c.files[0]) + " - straightened" : "Straightened scans")
            try write(fixed, to: out); outs = [out]
        } else {
            for f in c.files {
                let mine = fixed.filter { $0.1 == f }
                let out = c.out(for: f, " - straightened")
                try write(mine, to: out); outs.append(out)
            }
        }
        c.report = "Found and straightened the paper on \(found) of \(pages.count) page\(pages.count == 1 ? "" : "s")."
        return outs
    }

    // MARK: Webpage to PDF

    static func webToPDF(_ c: FeatureContext) throws -> [URL] {
        var text = c.s("url").trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { throw PDFOpError.message("Type a web address.") }
        if !text.contains("://") { text = "https://" + text }
        guard let url = URL(string: text), url.host != nil else { throw PDFOpError.message("That isn't a web address.") }
        let width: CGFloat = ["Tablet": 820, "Phone": 390][c.s("width")] ?? 1280
        c.progress("Loading \(url.host ?? text)…")
        let out = c.out(url.host ?? "Web page")
        try WebRender.pdf(url: url, width: width, pageSize: PaperSize.named(c.s("paper")),
                          margin: Units.mm(c.n("margin")), to: out, timeout: 60)
        return [out]
    }

    // MARK: Photo collage

    static func collage(_ c: FeatureContext) throws -> [URL] {
        let images = c.files.compactMap { Images.load($0) }
        guard !images.isEmpty else { throw PDFOpError.message("Couldn't read the photos.") }
        let page = PaperSize.named(c.s("paper"), landscape: c.s("orientation") != "Portrait")
        let gap = Units.mm(c.n("spacing"))
        let title = c.s("title").trimmingCharacters(in: .whitespaces)
        let titleH: CGFloat = title.isEmpty ? 0 : 44
        let area = CGRect(x: gap + 18, y: gap + 18, width: page.width - (gap + 18) * 2,
                          height: page.height - (gap + 18) * 2 - titleH)
        var cols = c.i("columns")
        if cols <= 0 {
            // the column count whose cells are closest to the photos' average shape
            let aspect = images.map { CGFloat($0.width) / CGFloat(max($0.height, 1)) }.reduce(0, +) / CGFloat(images.count)
            var best = (1, CGFloat.greatestFiniteMagnitude)
            for k in 1...min(8, images.count) {
                let rows = Int(ceil(Double(images.count) / Double(k)))
                let cw = (area.width - gap * CGFloat(k - 1)) / CGFloat(k)
                let ch = (area.height - gap * CGFloat(rows - 1)) / CGFloat(rows)
                let score = abs(log((cw / max(ch, 1)) / aspect)) + CGFloat(k * rows - images.count) * 0.15
                if score < best.1 { best = (k, score) }
            }
            cols = best.0
        }
        let rows = Int(ceil(Double(images.count) / Double(cols)))
        let cw = (area.width - gap * CGFloat(cols - 1)) / CGFloat(cols)
        let ch = (area.height - gap * CGFloat(rows - 1)) / CGFloat(rows)
        let bg: CGColor = ["Black": CGColor(gray: 0.05, alpha: 1), "Light grey": CGColor(gray: 0.92, alpha: 1),
                           "Cream": CGColor(red: 0.98, green: 0.96, blue: 0.9, alpha: 1)][c.s("background")] ?? .white
        let out = c.out(title.isEmpty ? "Collage" : title)
        let w = try PDFWriter(out)
        w.page(page) { ctx in
            ctx.setFillColor(bg); ctx.fill(CGRect(origin: .zero, size: page))
            if !title.isEmpty {
                let dark = c.s("background") == "Black"
                PDFOps.drawText(title, in: ctx, at: CGPoint(x: page.width / 2, y: page.height - gap - 18 - 20),
                                font: NSFont.boldSystemFont(ofSize: 22), color: dark ? .white : .black)
            }
            for (k, img) in images.enumerated() {
                let r = k / cols, col = k % cols
                let lastRowCount = images.count - (rows - 1) * cols
                let offset = r == rows - 1 ? (CGFloat(cols - lastRowCount) * (cw + gap)) / 2 : 0
                let cell = CGRect(x: area.minX + CGFloat(col) * (cw + gap) + offset,
                                  y: area.maxY - CGFloat(r + 1) * ch - CGFloat(r) * gap, width: cw, height: ch)
                Images.draw(img, in: cell, ctx: ctx, fill: c.s("fit") != "Show whole photo")
            }
        }
        w.close()
        return [out]
    }

    // MARK: Card

    static func cardColour(_ name: String) -> NSColor {
        switch name {
        case "Rose": return NSColor(srgbRed: 0.80, green: 0.33, blue: 0.45, alpha: 1)
        case "Gold": return NSColor(srgbRed: 0.78, green: 0.58, blue: 0.20, alpha: 1)
        case "Navy": return NSColor(srgbRed: 0.15, green: 0.22, blue: 0.45, alpha: 1)
        case "Forest": return NSColor(srgbRed: 0.18, green: 0.42, blue: 0.30, alpha: 1)
        default: return NSColor(srgbRed: 0.19, green: 0.47, blue: 0.53, alpha: 1)
        }
    }

    static func card(_ c: FeatureContext) throws -> [URL] {
        let sheet = c.s("paper").hasPrefix("US") ? CGSize(width: 792, height: 612) : CGSize(width: 841.89, height: 595.28)
        let half = sheet.width / 2
        let colour = cardColour(c.s("colour"))
        let photo = c.files.first.flatMap { Images.load($0) }
        let script = NSFont(name: "Snell Roundhand", size: 40) ?? NSFont.systemFont(ofSize: 34, weight: .light)
        let out = c.out("Card")
        let w = try PDFWriter(out)
        // Outside: back on the left, front on the right.
        w.page(sheet) { ctx in
            ctx.setFillColor(.white); ctx.fill(CGRect(origin: .zero, size: sheet))
            let front = CGRect(x: half, y: 0, width: half, height: sheet.height)
            ctx.setFillColor(colour.withAlphaComponent(0.10).cgColor); ctx.fill(front)
            ctx.setStrokeColor(colour.cgColor); ctx.setLineWidth(2)
            ctx.stroke(front.insetBy(dx: 22, dy: 22))
            if let photo {
                let r = CGRect(x: front.minX + 50, y: sheet.height * 0.40, width: half - 100, height: sheet.height * 0.45)
                Images.draw(photo, in: r, ctx: ctx, fill: true)
            }
            let titleY = photo == nil ? sheet.height * 0.55 : sheet.height * 0.28
            PDFOps.drawText(c.s("front"), in: ctx, at: CGPoint(x: front.midX, y: titleY), font: script, color: colour)
            if !c.s("frontSub").isEmpty {
                PDFOps.drawText(c.s("frontSub"), in: ctx, at: CGPoint(x: front.midX, y: titleY - 44),
                                font: NSFont.systemFont(ofSize: 15), color: .darkGray)
            }
            PDFOps.drawText("Made with pagecraft", in: ctx, at: CGPoint(x: half / 2, y: 40),
                            font: NSFont.systemFont(ofSize: 8), color: .lightGray)
            ctx.setStrokeColor(CGColor(gray: 0.85, alpha: 1)); ctx.setLineWidth(0.5)
            ctx.setLineDash(phase: 0, lengths: [4, 4])
            ctx.move(to: CGPoint(x: half, y: 0)); ctx.addLine(to: CGPoint(x: half, y: sheet.height)); ctx.strokePath()
        }
        // Inside: the message on the right half.
        w.page(sheet) { ctx in
            ctx.setFillColor(.white); ctx.fill(CGRect(origin: .zero, size: sheet))
            let para = NSMutableParagraphStyle(); para.alignment = .center; para.lineSpacing = 6
            let msg = NSAttributedString(string: c.s("inside"), attributes: [
                .font: NSFont(name: "Georgia", size: 18) ?? NSFont.systemFont(ofSize: 18),
                .foregroundColor: NSColor.black, .paragraphStyle: para])
            PDFWriter.appKit(ctx) {
                msg.draw(in: CGRect(x: half + 50, y: sheet.height * 0.30, width: half - 100, height: sheet.height * 0.45))
            }
            if !c.s("from").isEmpty {
                PDFOps.drawText(c.s("from"), in: ctx, at: CGPoint(x: half + half / 2, y: sheet.height * 0.24),
                                font: script.withSize(30), color: colour)
            }
        }
        w.close()
        c.report = "Print both pages on one sheet (double-sided, flip on the short edge), then fold in the middle."
        return [out]
    }

    // MARK: Form

    static func formCreate(_ c: FeatureContext) throws -> [URL] {
        struct Field { var label: String; var kind: String; var choices: [String] }
        let fields: [Field] = c.s("fields").split(separator: "\n").compactMap { raw in
            var line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { return nil }
            var kind = "text", choices: [String] = []
            if let open = line.lastIndex(of: "["), line.hasSuffix("]") {
                let inner = line[line.index(after: open)..<line.index(before: line.endIndex)]
                    .trimmingCharacters(in: .whitespaces)
                line = String(line[..<open]).trimmingCharacters(in: .whitespaces)
                switch inner.lowercased() {
                case "tick", "checkbox", "x": kind = "tick"
                case "long", "multiline": kind = "long"
                default:
                    kind = "list"; choices = inner.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
                }
            }
            return Field(label: line, kind: kind, choices: choices)
        }
        guard !fields.isEmpty else { throw PDFOpError.message("Add at least one field.") }
        let page = PaperSize.named(c.s("paper"))
        let margin: CGFloat = 56
        // Lay the fields out top to bottom, page after page.
        var layout: [[(Field, CGRect)]] = [[]]
        var y = page.height - margin - 70
        for f in fields {
            let h: CGFloat = f.kind == "long" ? 90 : 24
            let need = f.kind == "tick" ? 30 : h + 26
            if y - need < margin { layout.append([]); y = page.height - margin }
            let rect = f.kind == "tick" ? CGRect(x: margin, y: y - 18, width: 16, height: 16)
                                        : CGRect(x: margin, y: y - 18 - h, width: page.width - margin * 2, height: h)
            layout[layout.count - 1].append((f, rect))
            y -= need + 8
        }
        // Background pages with labels.
        let data = NSMutableData()
        var box = CGRect(origin: .zero, size: page)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: &box, nil) else { throw PDFOpError.noPages }
        for (n, items) in layout.enumerated() {
            ctx.beginPDFPage(nil)
            if n == 0 {
                PDFOps.drawText(c.s("title"), in: ctx, at: CGPoint(x: margin, y: page.height - margin - 10),
                                font: NSFont.boldSystemFont(ofSize: 20), color: .black, anchor: CGPoint(x: 0, y: 0.5))
                PDFOps.drawText(c.s("intro"), in: ctx, at: CGPoint(x: margin, y: page.height - margin - 40),
                                font: NSFont.systemFont(ofSize: 11), color: .darkGray, anchor: CGPoint(x: 0, y: 0.5))
            }
            for (f, r) in items {
                if f.kind == "tick" {
                    PDFOps.drawText(f.label, in: ctx, at: CGPoint(x: r.maxX + 10, y: r.midY), font: NSFont.systemFont(ofSize: 11),
                                    color: .black, anchor: CGPoint(x: 0, y: 0.5))
                } else {
                    PDFOps.drawText(f.label, in: ctx, at: CGPoint(x: r.minX, y: r.maxY + 10), font: NSFont.systemFont(ofSize: 10, weight: .semibold),
                                    color: .darkGray, anchor: CGPoint(x: 0, y: 0.5))
                }
            }
            ctx.endPDFPage()
        }
        ctx.closePDF()
        guard let doc = PDFDocument(data: data as Data) else { throw PDFOpError.noPages }
        for (n, items) in layout.enumerated() {
            guard let p = doc.page(at: n) else { continue }
            for (k, (f, r)) in items.enumerated() {
                let name = "field\(n)_\(k)_" + f.label.filter { $0.isLetter || $0.isNumber }.prefix(20)
                let a: PDFAnnotation
                switch f.kind {
                case "tick":
                    a = PDFAnnotation(bounds: r, forType: .widget, withProperties: nil)
                    a.widgetFieldType = .button
                    a.widgetControlType = .checkBoxControl
                    a.buttonWidgetState = .offState
                case "list":
                    a = PDFAnnotation(bounds: r, forType: .widget, withProperties: nil)
                    a.widgetFieldType = .choice
                    a.isListChoice = false
                    a.choices = f.choices
                    a.widgetStringValue = f.choices.first ?? ""
                default:
                    a = PDFAnnotation(bounds: r, forType: .widget, withProperties: nil)
                    a.widgetFieldType = .text
                    a.isMultiline = f.kind == "long"
                    a.widgetStringValue = ""
                }
                a.fieldName = name
                a.font = NSFont.systemFont(ofSize: 11)
                a.backgroundColor = NSColor(srgbRed: 0.93, green: 0.96, blue: 1, alpha: 1)
                let border = PDFBorder(); border.lineWidth = 1
                a.border = border
                a.color = NSColor(srgbRed: 0.6, green: 0.68, blue: 0.8, alpha: 1)
                p.addAnnotation(a)
            }
        }
        let out = c.out(c.s("title").isEmpty ? "Form" : c.s("title"))
        try PDFOps.write(doc, to: out)
        return [out]
    }

    // MARK: Job application

    static func jobApplication(_ c: FeatureContext) throws -> [URL] {
        let page = PaperSize.a4.size
        let tempCover = Temp.dir("job").appendingPathComponent("cover.pdf")
        var sections: [(String, [PDFPage])] = []
        let bag = PDFOps.PageBag()
        if c.b("cover") {
            let w = try PDFWriter(tempCover)
            w.page(page) { ctx in
                ctx.setFillColor(CGColor(red: 0.19, green: 0.47, blue: 0.53, alpha: 1))
                ctx.fill(CGRect(x: 0, y: page.height - 12, width: page.width, height: 12))
                PDFOps.drawText("Application", in: ctx, at: CGPoint(x: 72, y: page.height * 0.66), font: NSFont.systemFont(ofSize: 16),
                                color: .darkGray, anchor: CGPoint(x: 0, y: 0.5))
                if !c.s("position").isEmpty {
                    PDFOps.drawText("for the position of \(c.s("position"))", in: ctx, at: CGPoint(x: 72, y: page.height * 0.66 - 26),
                                    font: NSFont.systemFont(ofSize: 13), color: .darkGray, anchor: CGPoint(x: 0, y: 0.5))
                }
                if !c.s("company").isEmpty {
                    PDFOps.drawText("at \(c.s("company"))", in: ctx, at: CGPoint(x: 72, y: page.height * 0.66 - 46),
                                    font: NSFont.systemFont(ofSize: 13), color: .darkGray, anchor: CGPoint(x: 0, y: 0.5))
                }
                PDFOps.drawText(c.s("name"), in: ctx, at: CGPoint(x: 72, y: page.height * 0.55), font: NSFont.boldSystemFont(ofSize: 30),
                                color: .black, anchor: CGPoint(x: 0, y: 0.5))
                var y = page.height * 0.48
                for line in c.s("contact").split(separator: "\n") {
                    PDFOps.drawText(String(line), in: ctx, at: CGPoint(x: 72, y: y), font: NSFont.systemFont(ofSize: 12),
                                    color: .darkGray, anchor: CGPoint(x: 0, y: 0.5))
                    y -= 18
                }
                var contents = ["Contents:"]
                if !c.s("letter").isEmpty { contents.append("• Cover letter") }
                contents += c.files.map { "• " + PDFOps.baseName($0) }
                y = page.height * 0.30
                for line in contents {
                    PDFOps.drawText(line, in: ctx, at: CGPoint(x: 72, y: y), font: NSFont.systemFont(ofSize: 11),
                                    color: .gray, anchor: CGPoint(x: 0, y: 0.5))
                    y -= 16
                }
            }
            w.close()
            let d = try PDFOps.open(tempCover); bag.docs.append(d)
            sections.append(("Cover page", (0..<d.pageCount).compactMap { d.page(at: $0) }))
        }
        if !c.s("letter").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let letterURL = tempCover.deletingLastPathComponent().appendingPathComponent("letter.pdf")
            let header = NSMutableAttributedString(string: c.s("name") + "\n", attributes: [.font: NSFont.boldSystemFont(ofSize: 13)])
            header.append(TextLayout.plain(c.s("contact") + "\n\n" + DateFormatter.localizedString(from: Date(), dateStyle: .long, timeStyle: .none) + "\n\n", size: 10))
            header.append(TextLayout.plain(c.s("letter"), size: 11.5))
            try TextLayout.pdf([header], pageSize: page, margin: 72, to: letterURL)
            let d = try PDFOps.open(letterURL); bag.docs.append(d)
            sections.append(("Cover letter", (0..<d.pageCount).compactMap { d.page(at: $0) }))
        }
        for f in c.files {
            let b = PDFOps.PageBag()
            try PDFOps.loadPages(f, into: b)
            bag.docs += b.docs
            sections.append((PDFOps.baseName(f), b.pages))
        }
        let doc = PDFDocument()
        var marks: [(String, Int)] = []
        for (title, pages) in sections {
            marks.append((title, doc.pageCount))
            for p in pages { doc.insert((p.copy() as? PDFPage) ?? p, at: doc.pageCount) }
        }
        if c.b("bookmarks") { Bookmarks.set(doc, marks) }
        var attrs: [AnyHashable: Any] = [PDFDocumentAttribute.titleAttribute: "Application – \(c.s("name"))"]
        if !c.s("name").isEmpty { attrs[PDFDocumentAttribute.authorAttribute] = c.s("name") }
        doc.documentAttributes = attrs
        let out = c.out(c.s("name").isEmpty ? "Application" : "Application - \(c.s("name"))")
        try PDFOps.write(doc, to: out)
        _ = bag
        return [out]
    }

    // MARK: QR code

    static func qrMatrix(_ text: String, level: String) throws -> [[Bool]] {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { throw PDFOpError.message("QR codes aren't available.") }
        filter.setValue(Data(text.utf8), forKey: "inputMessage")
        filter.setValue(["Low": "L", "Quartile": "Q", "High": "H"][level] ?? "M", forKey: "inputCorrectionLevel")
        guard let img = filter.outputImage else { throw PDFOpError.message("That text is too long for a QR code.") }
        let ci = CIContext()
        guard let cg = ci.createCGImage(img, from: img.extent) else { throw PDFOpError.message("Couldn't draw the QR code.") }
        let w = cg.width, h = cg.height
        var pixels = [UInt8](repeating: 255, count: w * h)
        let g = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
        g.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        // CIQRCodeGenerator adds a 1-module quiet zone; keep the code itself.
        return (1..<(h - 1)).map { y in (1..<(w - 1)).map { x in pixels[y * w + x] < 128 } }
    }

    static func drawQR(_ m: [[Bool]], in rect: CGRect, ctx: CGContext, colour: CGColor) {
        let n = CGFloat(m.count + 8)
        let cell = min(rect.width, rect.height) / n
        let origin = CGPoint(x: rect.midX - cell * n / 2 + cell * 4, y: rect.midY - cell * n / 2 + cell * 4)
        ctx.setFillColor(.white); ctx.fill(rect)
        ctx.setFillColor(colour)
        for (y, row) in m.enumerated() {
            for (x, on) in row.enumerated() where on {
                // row 0 of the bitmap is the top
                ctx.fill(CGRect(x: origin.x + CGFloat(x) * cell, y: origin.y + CGFloat(m.count - 1 - y) * cell,
                                width: cell + 0.01, height: cell + 0.01))
            }
        }
    }

    static func qrCode(_ c: FeatureContext) throws -> [URL] {
        let text = c.s("text")
        if text.isEmpty { throw PDFOpError.message("Type the link or text for the code.") }
        let m = try qrMatrix(text, level: c.s("level"))
        let colour: CGColor = ["Navy": CGColor(red: 0.12, green: 0.18, blue: 0.40, alpha: 1),
                               "Teal": CGColor(red: 0.12, green: 0.40, blue: 0.45, alpha: 1),
                               "Maroon": CGColor(red: 0.45, green: 0.10, blue: 0.15, alpha: 1)][c.s("colour")] ?? .black
        let base = "QR code"
        var outs: [URL] = []
        if c.s("format") != "PDF" {
            let px = max(128, c.i("size"))
            let g = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            g.interpolationQuality = .none
            g.setShouldAntialias(false)
            drawQR(m, in: CGRect(x: 0, y: 0, width: px, height: px), ctx: g, colour: colour)
            if let img = g.makeImage(), let data = PDFOps.encode(img, type: .png) {
                let out = c.out(base, "png"); try data.write(to: out); outs.append(out)
            }
        }
        if c.s("format") != "PNG" {
            let out = c.out(base)
            let w = try PDFWriter(out)
            let size = CGSize(width: 288, height: 288)
            w.page(size) { ctx in
                ctx.setShouldAntialias(false)
                drawQR(m, in: CGRect(origin: .zero, size: size), ctx: ctx, colour: colour)
            }
            w.close(); outs.append(out)
        }
        c.report = "QR code with \(m.count)×\(m.count) squares for: \(text.prefix(200))"
        return outs
    }
}

// MARK: - Pictures

enum Images {
    static func load(_ url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            return NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
        }
        return upright(img, source: src)
    }

    /// Applies the photo's orientation tag so it isn't drawn on its side.
    static func upright(_ img: CGImage, source: CGImageSource) -> CGImage {
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let o = props[kCGImagePropertyOrientation] as? UInt32, o != 1,
              let orient = CGImagePropertyOrientation(rawValue: o) else { return img }
        let ci = CIImage(cgImage: img).oriented(orient)
        return CIContext().createCGImage(ci, from: ci.extent) ?? img
    }

    static func draw(_ img: CGImage, in rect: CGRect, ctx: CGContext, fill: Bool) {
        let iw = CGFloat(img.width), ih = CGFloat(img.height)
        let s = fill ? max(rect.width / iw, rect.height / ih) : min(rect.width / iw, rect.height / ih)
        let r = CGRect(x: rect.midX - iw * s / 2, y: rect.midY - ih * s / 2, width: iw * s, height: ih * s)
        ctx.saveGState()
        ctx.clip(to: rect)
        ctx.interpolationQuality = .high
        ctx.draw(img, in: r)
        ctx.restoreGState()
    }

    static func jpegImage(_ img: CGImage, quality: CGFloat) -> CGImage? {
        guard let data = PDFOps.encode(img, type: .jpeg, quality: quality),
              let p = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(jpegDataProviderSource: p, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

enum Scan {
    /// Finds the sheet of paper in a photo and returns it cropped and squared up.
    static func straighten(_ img: CGImage) -> CGImage? {
        let req = VNDetectRectanglesRequest()
        req.minimumConfidence = 0.75
        req.minimumSize = 0.3
        req.maximumObservations = 1
        req.quadratureTolerance = 35
        req.minimumAspectRatio = 0.3
        try? VNImageRequestHandler(cgImage: img, options: [:]).perform([req])
        guard let r = req.results?.first else { return nil }
        let w = CGFloat(img.width), h = CGFloat(img.height)
        let pt = { (p: CGPoint) in CIVector(x: p.x * w, y: p.y * h) }
        let ci = CIImage(cgImage: img)
        guard let f = CIFilter(name: "CIPerspectiveCorrection") else { return nil }
        f.setValue(ci, forKey: kCIInputImageKey)
        f.setValue(pt(r.topLeft), forKey: "inputTopLeft")
        f.setValue(pt(r.topRight), forKey: "inputTopRight")
        f.setValue(pt(r.bottomLeft), forKey: "inputBottomLeft")
        f.setValue(pt(r.bottomRight), forKey: "inputBottomRight")
        guard let out = f.outputImage else { return nil }
        return CIContext().createCGImage(out, from: out.extent)
    }

    static func look(_ img: CGImage, _ look: String) -> CGImage {
        guard look != "Original colours" else { return img }
        var ci = CIImage(cgImage: img)
        ci = ci.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0,
                                                               kCIInputContrastKey: look == "Greyscale" ? 1.05 : 1.6,
                                                               kCIInputBrightnessKey: look == "Greyscale" ? 0 : 0.08])
        return CIContext().createCGImage(ci, from: ci.extent) ?? img
    }
}

enum Bookmarks {
    /// Replaces the document's bookmarks with one entry per (title, page index).
    static func set(_ doc: PDFDocument, _ marks: [(String, Int)]) {
        let root = PDFOutline()
        for (k, (title, index)) in marks.enumerated() {
            guard let page = doc.page(at: min(max(0, index), doc.pageCount - 1)) else { continue }
            let item = PDFOutline()
            item.label = title
            let top = page.bounds(for: .cropBox).maxY
            item.destination = PDFDestination(page: page, at: CGPoint(x: 0, y: top))
            root.insertChild(item, at: k)
        }
        doc.outlineRoot = root
    }
}
