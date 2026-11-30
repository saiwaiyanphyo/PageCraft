import AppKit
import CoreImage
import CoreText
import PDFKit
import Vision

enum OptimizeOps {
    static let dpiChoice = OptionSpec.choice("dpi", "Quality", ["150 dpi (smaller)", "200 dpi", "300 dpi (sharper)"], "200 dpi")

    static let specs: [Tool: FeatureSpec] = [
        .grayscale: FeatureSpec(
            title: "PDF to grayscale", subtitle: "Turn colour pages black and white",
            symbol: "circle.lefthalf.filled", color: Palette.optimize, categories: [.optimize], action: "Make greyscale",
            options: [dpiChoice, .info("Pages are redrawn as greyscale pictures, so text can no longer be selected. Run PDF OCR afterwards if you need that.")],
            run: { c in try raster(c, suffix: " - greyscale") { $0.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0]) } }),
        .invert: FeatureSpec(
            title: "Invert PDF colors", subtitle: "White text on black, easier on the eyes",
            symbol: "circle.righthalf.filled.inverse", color: Palette.optimize, categories: [.optimize], action: "Invert",
            options: [dpiChoice, .toggle("keepHue", "Keep colours' hue (only swap light and dark)", true)],
            run: { c in
                try raster(c, suffix: " - inverted") { img in
                    var out = img.applyingFilter("CIColorInvert")
                    if c.b("keepHue") { out = out.applyingFilter("CIHueAdjust", parameters: [kCIInputAngleKey: Double.pi]) }
                    return out
                }
            }),
        .webOptimize: FeatureSpec(
            title: "Web optimize PDF", subtitle: "Lighter PDFs that open quickly online",
            symbol: "bolt.horizontal", color: Palette.optimize, categories: [.optimize], action: "Optimize",
            options: [.info("Re-saves the PDF lean: pictures are reduced to screen quality and unused data is dropped. Text stays sharp.")],
            run: webOptimize),
        .ocr: FeatureSpec(
            title: "PDF OCR", subtitle: "Make scanned PDFs searchable and copyable",
            symbol: "text.viewfinder", color: Palette.optimize, categories: [.optimize], accepts: .both, action: "Recognise text",
            options: [
                .choice("lang", "Language", ["Automatic", "English", "German", "French", "Spanish", "Italian", "Portuguese",
                                             "Dutch", "Chinese", "Japanese", "Korean"]),
                .toggle("skip", "Leave pages that already have text as they are", true),
                .toggle("txt", "Also save the text as a .txt file", false),
            ],
            run: ocr),
        .repair: FeatureSpec(
            title: "Repair PDF", subtitle: "Rescue what can be read from a damaged PDF",
            symbol: "bandage", color: Palette.optimize, categories: [.optimize], action: "Repair", run: repair),
        .rasterize: FeatureSpec(
            title: "Rasterize PDF", subtitle: "Turn every page into a picture",
            symbol: "squareshape.split.3x3", color: Palette.optimize, categories: [.optimize], action: "Rasterize",
            options: [dpiChoice, .info("Useful to lock content in place. Text can't be selected afterwards.")],
            run: { c in try raster(c, suffix: " - rasterized") { $0 } }),
        .flatten: FeatureSpec(
            title: "Flatten PDF", subtitle: "Make form entries and comments part of the page",
            symbol: "square.3.layers.3d.down.right", color: Palette.optimize, categories: [.optimize, .security],
            action: "Flatten",
            options: [
                .choice("how", "How", ["Keep text selectable", "Pages become pictures (nothing can be changed)"]),
                dpiChoice.when("how", "Pages become pictures (nothing can be changed)"),
            ],
            run: flatten),
    ]

    static func dpi(_ c: FeatureContext) -> CGFloat {
        CGFloat(Int(c.s("dpi").prefix(3)) ?? 200)
    }

    /// Redraws each page as a JPEG picture passed through `filter`.
    static func raster(_ c: FeatureContext, suffix: String, filter: @escaping (CIImage) -> CIImage) throws -> [URL] {
        let ci = CIContext()
        let scale = dpi(c) / 72
        return try c.each { f in
            let doc = try PDFOps.open(f)
            let out = c.out(for: f, suffix)
            let w = try PDFWriter(out)
            for i in 0..<doc.pageCount {
                guard let p = doc.page(at: i), let img = PDFOps.render(p, scale: scale) else { continue }
                c.progress("Page \(i + 1) of \(doc.pageCount)…")
                let filtered = filter(CIImage(cgImage: img))
                let cg = ci.createCGImage(filtered, from: CIImage(cgImage: img).extent) ?? img
                let jpeg = Images.jpegImage(cg, quality: 0.82) ?? cg
                let size = PDFOps.displaySize(p)
                w.page(size) { ctx in ctx.interpolationQuality = .high; ctx.draw(jpeg, in: CGRect(origin: .zero, size: size)) }
            }
            w.close()
            return [out]
        }
    }

    static func webOptimize(_ c: FeatureContext) throws -> [URL] {
        var lines: [String] = []
        let outs = try c.each { f in
            let doc = try PDFOps.open(f)
            let out = c.out(for: f, " - web")
            try PDFOps.write(doc, to: out, options: [.optimizeImagesForScreenOption: true, .saveImagesAsJPEGOption: true])
            if PDFOps.fileSize(out) >= PDFOps.fileSize(f) {
                try? FileManager.default.removeItem(at: out)
                try FileManager.default.copyItem(at: f, to: out)
            }
            lines.append("\(f.lastPathComponent): \(SizeText.format(PDFOps.fileSize(f))) → \(SizeText.format(PDFOps.fileSize(out)))")
            return [out]
        }
        c.report = lines.joined(separator: "\n")
        return outs
    }

    // MARK: OCR

    static let languageCodes: [String: [String]] = [
        "English": ["en-US"], "German": ["de-DE"], "French": ["fr-FR"], "Spanish": ["es-ES"], "Italian": ["it-IT"],
        "Portuguese": ["pt-BR"], "Dutch": ["nl-NL"], "Chinese": ["zh-Hans", "zh-Hant"], "Japanese": ["ja-JP"], "Korean": ["ko-KR"],
    ]

    struct Line { var text: String; var box: CGRect }

    static func recognise(_ img: CGImage, language: String) -> [Line] {
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.usesLanguageCorrection = true
        if let codes = languageCodes[language] { req.recognitionLanguages = codes }
        else { req.automaticallyDetectsLanguage = true }
        try? VNImageRequestHandler(cgImage: img, options: [:]).perform([req])
        return (req.results ?? []).compactMap { o in
            guard let t = o.topCandidates(1).first?.string, !t.isEmpty else { return nil }
            return Line(text: t, box: o.boundingBox)
        }
    }

    /// Draws text the reader can't see but can search, select and copy.
    static func drawInvisible(_ lines: [Line], in rect: CGRect, ctx: CGContext) {
        ctx.saveGState()
        ctx.setTextDrawingMode(.invisible)
        for l in lines {
            let r = CGRect(x: rect.minX + l.box.minX * rect.width, y: rect.minY + l.box.minY * rect.height,
                           width: l.box.width * rect.width, height: l.box.height * rect.height)
            guard r.height > 1, r.width > 1 else { continue }
            let font = CTFontCreateWithName("Helvetica" as CFString, r.height * 0.85, nil)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: l.text, attributes: [.font: font]))
            let width = CTLineGetTypographicBounds(line, nil, nil, nil)
            guard width > 0 else { continue }
            ctx.saveGState()
            // stretch the line horizontally so it covers the word boxes the reader sees
            ctx.textMatrix = CGAffineTransform(a: r.width / CGFloat(width), b: 0, c: 0, d: 1, tx: 0, ty: 0)
            ctx.textPosition = CGPoint(x: r.minX, y: r.minY + r.height * 0.18)
            CTLineDraw(line, ctx)
            ctx.restoreGState()
        }
        ctx.restoreGState()
    }

    static func ocr(_ c: FeatureContext) throws -> [URL] {
        var recognisedPages = 0
        let outs = try c.each { f in
            let bag = PDFOps.PageBag()
            try PDFOps.loadPages(f, into: bag)
            let out = c.out(for: f, " - OCR")
            let w = try PDFWriter(out)
            var allText: [String] = []
            for (i, p) in bag.pages.enumerated() {
                c.progress("Reading page \(i + 1) of \(bag.pages.count) of \(f.lastPathComponent)…")
                let size = PDFOps.displaySize(p)
                let existing = p.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if c.b("skip") && existing.count > 20 && !PDFOps.isImage(f) {
                    w.page(size) { ctx in p.draw(with: .cropBox, to: ctx) }
                    allText.append(existing)
                    continue
                }
                guard let img = PDFOps.render(p, scale: 300.0 / 72) else { continue }
                let lines = recognise(img, language: c.s("lang"))
                recognisedPages += 1
                let picture = Images.jpegImage(img, quality: 0.75) ?? img
                w.page(size) { ctx in
                    ctx.interpolationQuality = .high
                    ctx.draw(picture, in: CGRect(origin: .zero, size: size))
                    drawInvisible(lines, in: CGRect(origin: .zero, size: size), ctx: ctx)
                }
                allText.append(lines.map(\.text).joined(separator: "\n"))
            }
            w.close()
            var outs = [out]
            if c.b("txt") {
                let t = c.out(for: f, " - OCR", "txt")
                try allText.joined(separator: "\n\n").write(to: t, atomically: true, encoding: .utf8)
                outs.append(t)
            }
            return outs
        }
        c.report = "Recognised text on \(recognisedPages) page\(recognisedPages == 1 ? "" : "s"). You can now search and copy it."
        return outs
    }

    // MARK: Repair

    static func repair(_ c: FeatureContext) throws -> [URL] {
        var lines: [String] = []
        let outs = try c.each { f in
            var data = try Data(contentsOf: f)
            var doc = PDFDocument(data: data)
            var how = "The file opened normally; it was re-saved cleanly."
            if doc == nil || doc!.pageCount == 0 {
                // Common damage: junk before the header or after the end marker.
                if let start = data.range(of: Data("%PDF-".utf8)) { data = data.subdata(in: start.lowerBound..<data.count) }
                if let end = data.range(of: Data("%%EOF".utf8), options: .backwards) {
                    data = data.subdata(in: 0..<end.upperBound)
                }
                doc = PDFDocument(data: data)
                how = "Removed damaged bytes around the document."
            }
            if doc == nil || doc!.pageCount == 0, let provider = CGDataProvider(data: data as CFData),
               let cg = CGPDFDocument(provider), cg.numberOfPages > 0 {
                let tmp = Temp.dir("repair").appendingPathComponent("r.pdf")
                let w = try PDFWriter(tmp)
                for i in 1...cg.numberOfPages {
                    guard let p = cg.page(at: i) else { continue }
                    w.page(p.getBoxRect(.mediaBox).size) { ctx in ctx.drawPDFPage(p) }
                }
                w.close()
                doc = PDFDocument(url: tmp)
                how = "Rebuilt the pages one by one."
            }
            guard let good = doc, good.pageCount > 0 else {
                lines.append("✗ \(f.lastPathComponent): too damaged — no pages could be recovered.")
                return []
            }
            if good.isLocked { throw PDFOpError.locked(f.lastPathComponent) }
            let fresh = PDFDocument()
            var lost = 0
            for i in 0..<good.pageCount {
                if let p = good.page(at: i)?.copy() as? PDFPage { fresh.insert(p, at: fresh.pageCount) } else { lost += 1 }
            }
            fresh.documentAttributes = good.documentAttributes
            let out = c.out(for: f, " - repaired")
            try PDFOps.write(fresh, to: out)
            lines.append("✓ \(f.lastPathComponent): \(how) \(fresh.pageCount) page\(fresh.pageCount == 1 ? "" : "s") saved" + (lost > 0 ? ", \(lost) lost." : "."))
            return [out]
        }
        c.report = lines.joined(separator: "\n")
        if outs.isEmpty { throw PDFOpError.message(lines.first ?? "Couldn't repair the file.") }
        return outs
    }

    // MARK: Flatten

    static func flatten(_ c: FeatureContext) throws -> [URL] {
        if c.s("how").hasPrefix("Pages become") {
            return try raster(c, suffix: " - flattened") { $0 }
        }
        return try c.each { f in
            let doc = try PDFOps.open(f)
            let out = c.out(for: f, " - flattened")
            let w = try PDFWriter(out)
            for i in 0..<doc.pageCount {
                guard let p = doc.page(at: i) else { continue }
                // Draws the page with its form entries and comments into fixed page content.
                w.page(PDFOps.displaySize(p)) { ctx in p.draw(with: .cropBox, to: ctx) }
            }
            w.close()
            return [out]
        }
    }
}
