import AppKit
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

// MARK: - Errors

enum PDFOpError: LocalizedError {
    case cannotOpen(String)
    case locked(String)
    case wrongPassword(String)
    case noPages
    case badRange(String)
    case writeFailed(String)
    case message(String)

    var errorDescription: String? {
        switch self {
        case .cannotOpen(let n): return "“\(n)” could not be opened as a PDF or picture."
        case .locked(let n): return "“\(n)” is password protected. Unlock it first with the Unlock tool."
        case .wrongPassword(let n): return "The password for “\(n)” is not correct."
        case .noPages: return "There are no pages left to save."
        case .badRange(let t): return "The page list “\(t)” isn't understood. Use something like 1-3, 5, 8-10."
        case .writeFailed(let n): return "Couldn't save “\(n)”. Check that the folder can be written to."
        case .message(let m): return m
        }
    }
}

// MARK: - Page ranges

enum PageRanges {
    /// Parses text like "1-3, 5, 8-" into zero-based page indexes (in the order written).
    /// Empty text or "all" means every page.
    static func parse(_ text: String, pageCount: Int) throws -> [Int] {
        let groups = try parseGroups(text, pageCount: pageCount)
        return groups.flatMap { $0 }
    }

    /// Each comma-separated part becomes its own group (used by "split by ranges").
    static func parseGroups(_ text: String, pageCount: Int) throws -> [[Int]] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.isEmpty || trimmed == "all" {
            return [Array(0..<pageCount)]
        }
        var result: [[Int]] = []
        for rawPart in trimmed.split(whereSeparator: { $0 == "," || $0 == ";" }) {
            let part = rawPart.trimmingCharacters(in: .whitespaces)
            if part.isEmpty { continue }
            if part == "last" {
                result.append([pageCount - 1])
                continue
            }
            if part.contains("-") {
                let bits = part.split(separator: "-", omittingEmptySubsequences: false).map {
                    $0.trimmingCharacters(in: .whitespaces)
                }
                guard bits.count == 2 else { throw PDFOpError.badRange(text) }
                let start = bits[0].isEmpty ? 1 : Int(bits[0])
                let end = (bits[1].isEmpty || bits[1] == "last") ? pageCount : Int(bits[1])
                guard let s = start, let e = end, s >= 1, e >= 1 else { throw PDFOpError.badRange(text) }
                let lo = min(s, e), hi = min(max(s, e), pageCount)
                if lo > pageCount { continue }
                var group = Array((lo - 1)...(hi - 1))
                if s > e { group.reverse() }
                result.append(group)
            } else {
                guard let n = Int(part), n >= 1 else { throw PDFOpError.badRange(text) }
                if n <= pageCount { result.append([n - 1]) }
            }
        }
        if result.isEmpty { throw PDFOpError.badRange(text) }
        return result
    }
}

// MARK: - Option types

enum SplitMode: String, CaseIterable, Identifiable {
    case everyPage = "Every page"
    case everyN = "Every few pages"
    case ranges = "By page groups"
    var id: String { rawValue }
}

enum CompressLevel: String, CaseIterable, Identifiable {
    case light = "Light — keep text sharp"
    case balanced = "Balanced"
    case strong = "Strong — smallest file"
    var id: String { rawValue }

    var shortTitle: String { self == .light ? "Light" : self == .balanced ? "Balanced" : "Strong" }
    var detail: String { self == .light ? "Keep text sharp" : self == .balanced ? "Recommended" : "Smallest file" }

    var note: String {
        switch self {
        case .light: return "Shrinks pictures inside the PDF. Text stays selectable."
        case .balanced: return "Turns pages into good-quality pictures (150 dpi)."
        case .strong: return "Turns pages into small pictures (96 dpi). Best for e-mail."
        }
    }
}

enum ImagePageSize: String, CaseIterable, Identifiable {
    case fit = "Same as picture"
    case a4 = "A4"
    case letter = "US Letter"
    var id: String { rawValue }

    var size: CGSize? {
        switch self {
        case .fit: return nil
        case .a4: return CGSize(width: 595.28, height: 841.89)
        case .letter: return CGSize(width: 612, height: 792)
        }
    }
}

enum ImageFormat: String, CaseIterable, Identifiable {
    case png = "PNG"
    case jpeg = "JPEG"
    var id: String { rawValue }
    var ext: String { self == .png ? "png" : "jpg" }
}

enum NumberFormat: String, CaseIterable, Identifiable {
    case plain = "1"
    case pageN = "Page 1"
    case pageOfTotal = "Page 1 of 9"
    case slash = "1 / 9"
    var id: String { rawValue }

    func text(_ n: Int, _ total: Int) -> String {
        switch self {
        case .plain: return "\(n)"
        case .pageN: return "Page \(n)"
        case .pageOfTotal: return "Page \(n) of \(total)"
        case .slash: return "\(n) / \(total)"
        }
    }
}

enum NumberPosition: String, CaseIterable, Identifiable {
    case bottomCenter = "Bottom centre"
    case bottomRight = "Bottom right"
    case bottomLeft = "Bottom left"
    case topCenter = "Top centre"
    case topRight = "Top right"
    case topLeft = "Top left"
    var id: String { rawValue }
}

enum StampColor: String, CaseIterable, Identifiable {
    case red = "Red", gray = "Grey", blue = "Blue", black = "Black"
    var id: String { rawValue }
    var nsColor: NSColor {
        switch self {
        case .red: return NSColor(calibratedRed: 0.85, green: 0.12, blue: 0.15, alpha: 1)
        case .gray: return NSColor(calibratedWhite: 0.45, alpha: 1)
        case .blue: return NSColor(calibratedRed: 0.12, green: 0.35, blue: 0.85, alpha: 1)
        case .black: return NSColor.black
        }
    }
}

// MARK: - Operations

enum PDFOps {
    static let imageTypes: [UTType] = [.png, .jpeg, .tiff, .heic, .gif, .bmp, .image]

    static func isImage(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension.lowercased()) else { return false }
        return type.conforms(to: .image)
    }

    static func isPDF(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == "pdf"
    }

    static func open(_ url: URL, password: String? = nil) throws -> PDFDocument {
        guard let doc = PDFDocument(url: url) else { throw PDFOpError.cannotOpen(url.lastPathComponent) }
        if doc.isLocked {
            if let pw = password, !pw.isEmpty {
                if !doc.unlock(withPassword: pw) { throw PDFOpError.wrongPassword(url.lastPathComponent) }
            } else {
                throw PDFOpError.locked(url.lastPathComponent)
            }
        }
        return doc
    }

    /// A one-page PDF made from a picture. Keep the document alive while its page is used.
    static func imageDocument(_ url: URL, pageSize: ImagePageSize = .fit, margin: CGFloat = 0) throws -> PDFDocument {
        guard let image = NSImage(contentsOf: url), image.isValid else {
            throw PDFOpError.cannotOpen(url.lastPathComponent)
        }
        // Use the real pixel size at 72 dpi-ish so pages aren't tiny.
        var imgSize = image.size
        if let rep = image.representations.first, rep.pixelsWide > 0 {
            let w = CGFloat(rep.pixelsWide), h = CGFloat(rep.pixelsHigh)
            // keep within a sensible page size (max 1600pt on the long edge)
            let scale = min(1, 1600 / max(w, h))
            imgSize = CGSize(width: w * scale, height: h * scale)
            image.size = imgSize
        }
        var box = CGRect(origin: .zero, size: imgSize)
        if let target = pageSize.size {
            let landscape = imgSize.width > imgSize.height
            box = CGRect(origin: .zero, size: landscape ? CGSize(width: target.height, height: target.width) : target)
        } else if margin > 0 {
            box = CGRect(origin: .zero, size: CGSize(width: imgSize.width + margin * 2, height: imgSize.height + margin * 2))
        }
        // Draw the picture centred in the page box with a margin.
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: &box, nil),
              let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        else { throw PDFOpError.cannotOpen(url.lastPathComponent) }
        ctx.beginPDFPage(nil)
        let avail = box.insetBy(dx: margin, dy: margin)
        let s = min(avail.width / imgSize.width, avail.height / imgSize.height)
        let drawSize = CGSize(width: imgSize.width * s, height: imgSize.height * s)
        let rect = CGRect(x: avail.midX - drawSize.width / 2, y: avail.midY - drawSize.height / 2,
                          width: drawSize.width, height: drawSize.height)
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: rect)
        ctx.endPDFPage()
        ctx.closePDF()
        guard let doc = PDFDocument(data: data as Data), doc.pageCount == 1 else {
            throw PDFOpError.cannotOpen(url.lastPathComponent)
        }
        return doc
    }

    /// Keeps the source documents alive while copied pages are in use.
    final class PageBag {
        var docs: [PDFDocument] = []
        var pages: [PDFPage] = []
    }

    static func loadPages(_ url: URL, into bag: PageBag) throws {
        if isImage(url) {
            let doc = try imageDocument(url)
            bag.docs.append(doc)
            if let p = doc.page(at: 0) { bag.pages.append(p) }
            return
        }
        let doc = try open(url)
        bag.docs.append(doc)
        for i in 0..<doc.pageCount {
            if let p = doc.page(at: i)?.copy() as? PDFPage { bag.pages.append(p) }
        }
    }

    static func makeDocument(_ pages: [PDFPage]) -> PDFDocument {
        let doc = PDFDocument()
        for (i, p) in pages.enumerated() {
            let copy = (p.copy() as? PDFPage) ?? p
            doc.insert(copy, at: i)
        }
        return doc
    }

    static func write(_ doc: PDFDocument, to url: URL, options: [PDFDocumentWriteOption: Any] = [:]) throws {
        guard doc.pageCount > 0 else { throw PDFOpError.noPages }
        let ok = options.isEmpty ? doc.write(to: url) : doc.write(to: url, withOptions: options)
        if !ok { throw PDFOpError.writeFailed(url.lastPathComponent) }
    }

    static func uniqueURL(in dir: URL, base: String, ext: String) -> URL {
        let fm = FileManager.default
        var url = dir.appendingPathComponent(base).appendingPathExtension(ext)
        var n = 2
        while fm.fileExists(atPath: url.path) {
            url = dir.appendingPathComponent("\(base) (\(n))").appendingPathExtension(ext)
            n += 1
        }
        return url
    }

    static func baseName(_ url: URL) -> String {
        url.deletingPathExtension().lastPathComponent
    }

    // MARK: Merge

    static func merge(_ urls: [URL], to out: URL) throws {
        let bag = PageBag()
        for u in urls { try loadPages(u, into: bag) }
        try write(makeDocument(bag.pages), to: out)
    }

    // MARK: Split

    static func split(_ url: URL, mode: SplitMode, every: Int, ranges: String, outDir: URL) throws -> [URL] {
        let doc = try open(url)
        let count = doc.pageCount
        var groups: [[Int]] = []
        switch mode {
        case .everyPage:
            groups = (0..<count).map { [$0] }
        case .everyN:
            let n = max(1, every)
            groups = stride(from: 0, to: count, by: n).map { Array($0..<min($0 + n, count)) }
        case .ranges:
            groups = try PageRanges.parseGroups(ranges, pageCount: count)
        }
        let base = baseName(url)
        var outs: [URL] = []
        for (i, g) in groups.enumerated() {
            let pages = g.compactMap { doc.page(at: $0) }
            let label: String
            if g.count == 1 { label = "\(base) - page \(g[0] + 1)" }
            else { label = "\(base) - part \(i + 1) (pages \(g.first! + 1)-\(g.last! + 1))" }
            let out = uniqueURL(in: outDir, base: label, ext: "pdf")
            try write(makeDocument(pages), to: out)
            outs.append(out)
        }
        return outs
    }

    // MARK: Extract / remove / rotate

    static func extract(_ url: URL, ranges: String, to out: URL) throws {
        let doc = try open(url)
        let idx = try PageRanges.parse(ranges, pageCount: doc.pageCount)
        try write(makeDocument(idx.compactMap { doc.page(at: $0) }), to: out)
    }

    static func remove(_ url: URL, ranges: String, to out: URL) throws {
        let doc = try open(url)
        let drop = Set(try PageRanges.parse(ranges, pageCount: doc.pageCount))
        let keep = (0..<doc.pageCount).filter { !drop.contains($0) }
        if keep.isEmpty { throw PDFOpError.message("That would remove every page. Leave at least one page.") }
        try write(makeDocument(keep.compactMap { doc.page(at: $0) }), to: out)
    }

    static func rotate(_ url: URL, angle: Int, ranges: String, to out: URL) throws {
        let doc = try open(url)
        let which = Set(try PageRanges.parse(ranges, pageCount: doc.pageCount))
        for i in 0..<doc.pageCount where which.contains(i) {
            if let p = doc.page(at: i) { p.rotation = ((p.rotation + angle) % 360 + 360) % 360 }
        }
        try write(doc, to: out)
    }

    // MARK: Rendering

    static func displaySize(_ page: PDFPage) -> CGSize {
        let b = page.bounds(for: .cropBox)
        let r = ((page.rotation % 360) + 360) % 360
        return (r == 90 || r == 270) ? CGSize(width: b.height, height: b.width) : b.size
    }

    static func render(_ page: PDFPage, scale: CGFloat) -> CGImage? {
        let size = displaySize(page)
        let w = max(1, Int((size.width * scale).rounded())), h = max(1, Int((size.height * scale).rounded()))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.interpolationQuality = .high
        ctx.scaleBy(x: scale, y: scale)
        page.draw(with: .cropBox, to: ctx)
        return ctx.makeImage()
    }

    static func encode(_ image: CGImage, type: UTType, quality: CGFloat = 0.85) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data as CFMutableData, type.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }

    // MARK: Compress

    static func fileSize(_ url: URL) -> Int64 {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? 0
    }

    static func compress(_ url: URL, level: CompressLevel, to out: URL) throws {
        let doc = try open(url)
        switch level {
        case .light:
            try write(doc, to: out, options: [.saveImagesAsJPEGOption: true, .optimizeImagesForScreenOption: true])
        case .balanced, .strong:
            let dpi: CGFloat = level == .balanced ? 150 : 96
            let quality: CGFloat = level == .balanced ? 0.7 : 0.5
            try rasterize(doc, scale: dpi / 72, quality: quality, to: out)
            // Text-only PDFs can grow when turned into pictures; fall back to the gentle method.
            if fileSize(out) >= fileSize(url) {
                try? FileManager.default.removeItem(at: out)
                try write(doc, to: out, options: [.saveImagesAsJPEGOption: true, .optimizeImagesForScreenOption: true])
            }
        }
        // Never hand back a bigger file: when nothing could be saved, keep the original as it was.
        if fileSize(out) >= fileSize(url) {
            try? FileManager.default.removeItem(at: out)
            try FileManager.default.copyItem(at: url, to: out)
        }
    }

    static func rasterize(_ doc: PDFDocument, scale: CGFloat, quality: CGFloat, to out: URL) throws {
        guard doc.pageCount > 0 else { throw PDFOpError.noPages }
        guard let ctx = CGContext(out as CFURL, mediaBox: nil, nil) else { throw PDFOpError.writeFailed(out.lastPathComponent) }
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i) else { continue }
            var box = CGRect(origin: .zero, size: displaySize(page))
            ctx.beginPage(mediaBox: &box)
            if let img = render(page, scale: scale),
               let jpeg = encode(img, type: .jpeg, quality: quality),
               let provider = CGDataProvider(data: jpeg as CFData),
               let jimg = CGImage(jpegDataProviderSource: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) {
                ctx.draw(jimg, in: box)
            }
            ctx.endPage()
        }
        ctx.closePDF()
    }

    // MARK: Images <-> PDF

    static func imagesToPDF(_ urls: [URL], pageSize: ImagePageSize, margin: CGFloat, to out: URL) throws {
        let bag = PageBag()
        for u in urls {
            let doc = try imageDocument(u, pageSize: pageSize, margin: margin)
            bag.docs.append(doc)
            if let p = doc.page(at: 0) { bag.pages.append(p) }
        }
        try write(makeDocument(bag.pages), to: out)
    }

    static func pdfToImages(_ url: URL, format: ImageFormat, dpi: Int, outDir: URL) throws -> [URL] {
        let doc = try open(url)
        let base = baseName(url)
        var outs: [URL] = []
        let type: UTType = format == .png ? .png : .jpeg
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i), let img = render(page, scale: CGFloat(dpi) / 72),
                  let data = encode(img, type: type, quality: 0.9) else { continue }
            let out = uniqueURL(in: outDir, base: "\(base) - page \(i + 1)", ext: format.ext)
            do { try data.write(to: out) } catch { throw PDFOpError.writeFailed(out.lastPathComponent) }
            outs.append(out)
        }
        return outs
    }

    // MARK: Security

    static func protect(_ url: URL, password: String, allowPrinting: Bool, allowCopying: Bool, to out: URL) throws {
        let doc = try open(url)
        var opts: [PDFDocumentWriteOption: Any] = [
            .userPasswordOption: password,
            .ownerPasswordOption: password + "-owner-" + UUID().uuidString.prefix(8),
        ]
        opts[PDFDocumentWriteOption(rawValue: kCGPDFContextAllowsPrinting as String)] = allowPrinting
        opts[PDFDocumentWriteOption(rawValue: kCGPDFContextAllowsCopying as String)] = allowCopying
        try write(doc, to: out, options: opts)
    }

    static func unlock(_ url: URL, password: String, to out: URL) throws {
        guard let doc = PDFDocument(url: url) else { throw PDFOpError.cannotOpen(url.lastPathComponent) }
        if doc.isLocked && !doc.unlock(withPassword: password) {
            throw PDFOpError.wrongPassword(url.lastPathComponent)
        }
        let fresh = PDFDocument()
        for i in 0..<doc.pageCount {
            if let p = doc.page(at: i)?.copy() as? PDFPage { fresh.insert(p, at: fresh.pageCount) }
        }
        if let attrs = doc.documentAttributes { fresh.documentAttributes = attrs }
        try write(fresh, to: out)
    }

    // MARK: Stamping (watermark, page numbers)

    static func stamp(_ url: URL, to out: URL, overlay: (CGContext, CGRect, Int, Int) -> Void) throws {
        let doc = try open(url)
        guard doc.pageCount > 0 else { throw PDFOpError.noPages }
        var info: [CFString: Any] = [:]
        if let t = doc.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String { info[kCGPDFContextTitle] = t }
        if let a = doc.documentAttributes?[PDFDocumentAttribute.authorAttribute] as? String { info[kCGPDFContextAuthor] = a }
        guard let ctx = CGContext(out as CFURL, mediaBox: nil, info as CFDictionary) else {
            throw PDFOpError.writeFailed(out.lastPathComponent)
        }
        let total = doc.pageCount
        for i in 0..<total {
            guard let page = doc.page(at: i) else { continue }
            var box = CGRect(origin: .zero, size: displaySize(page))
            ctx.beginPage(mediaBox: &box)
            ctx.saveGState()
            page.draw(with: .cropBox, to: ctx)
            ctx.restoreGState()
            ctx.saveGState()
            overlay(ctx, box, i, total)
            ctx.restoreGState()
            ctx.endPage()
        }
        ctx.closePDF()
    }

    static func drawText(_ text: String, in ctx: CGContext, at point: CGPoint, font: NSFont, color: NSColor,
                         anchor: CGPoint = CGPoint(x: 0.5, y: 0.5), angle: CGFloat = 0) {
        let attr = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
        let size = attr.size()
        let prev = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        ctx.saveGState()
        ctx.translateBy(x: point.x, y: point.y)
        ctx.rotate(by: angle)
        attr.draw(at: CGPoint(x: -size.width * anchor.x, y: -size.height * anchor.y))
        ctx.restoreGState()
        NSGraphicsContext.current = prev
    }

    static func watermark(_ url: URL, text: String, fontSize: CGFloat, opacity: CGFloat, diagonal: Bool,
                          color: StampColor, to out: URL) throws {
        try stamp(url, to: out) { ctx, box, _, _ in
            let size = min(fontSize, box.width * 0.9 / max(1, CGFloat(text.count) * 0.6))
            let font = NSFont.boldSystemFont(ofSize: max(8, size))
            let angle: CGFloat = diagonal ? atan2(box.height, box.width) : 0
            drawText(text, in: ctx, at: CGPoint(x: box.midX, y: box.midY), font: font,
                     color: color.nsColor.withAlphaComponent(opacity), angle: angle)
        }
    }

    static func pageNumbers(_ url: URL, format: NumberFormat, position: NumberPosition, start: Int,
                            fontSize: CGFloat, to out: URL) throws {
        try stamp(url, to: out) { ctx, box, index, total in
            let text = format.text(index + start, total + start - 1)
            let font = NSFont.systemFont(ofSize: fontSize)
            let m: CGFloat = 24
            let p: CGPoint
            let anchor: CGPoint
            switch position {
            case .bottomCenter: p = CGPoint(x: box.midX, y: m); anchor = CGPoint(x: 0.5, y: 0)
            case .bottomRight: p = CGPoint(x: box.maxX - m, y: m); anchor = CGPoint(x: 1, y: 0)
            case .bottomLeft: p = CGPoint(x: m, y: m); anchor = CGPoint(x: 0, y: 0)
            case .topCenter: p = CGPoint(x: box.midX, y: box.maxY - m); anchor = CGPoint(x: 0.5, y: 1)
            case .topRight: p = CGPoint(x: box.maxX - m, y: box.maxY - m); anchor = CGPoint(x: 1, y: 1)
            case .topLeft: p = CGPoint(x: m, y: box.maxY - m); anchor = CGPoint(x: 0, y: 1)
            }
            drawText(text, in: ctx, at: p, font: font, color: NSColor(calibratedWhite: 0.2, alpha: 1), anchor: anchor)
        }
    }

    // MARK: Text & info

    static func extractText(_ url: URL, to out: URL) throws {
        let doc = try open(url)
        var text = ""
        for i in 0..<doc.pageCount {
            if i > 0 { text += "\n\n— Page \(i + 1) —\n\n" }
            text += doc.page(at: i)?.string ?? ""
        }
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw PDFOpError.message("No text was found in “\(url.lastPathComponent)”. It may be a scan made of pictures.")
        }
        do { try text.write(to: out, atomically: true, encoding: .utf8) }
        catch { throw PDFOpError.writeFailed(out.lastPathComponent) }
    }

    static func readInfo(_ url: URL) -> (title: String, author: String, subject: String, keywords: String) {
        guard let doc = PDFDocument(url: url), !doc.isLocked else { return ("", "", "", "") }
        let a = doc.documentAttributes ?? [:]
        let kw: String
        if let arr = a[PDFDocumentAttribute.keywordsAttribute] as? [String] { kw = arr.joined(separator: ", ") }
        else { kw = a[PDFDocumentAttribute.keywordsAttribute] as? String ?? "" }
        return (a[PDFDocumentAttribute.titleAttribute] as? String ?? "",
                a[PDFDocumentAttribute.authorAttribute] as? String ?? "",
                a[PDFDocumentAttribute.subjectAttribute] as? String ?? "",
                kw)
    }

    static func setInfo(_ url: URL, title: String, author: String, subject: String, keywords: String, to out: URL) throws {
        let doc = try open(url)
        var a = doc.documentAttributes ?? [:]
        a[PDFDocumentAttribute.titleAttribute] = title
        a[PDFDocumentAttribute.authorAttribute] = author
        a[PDFDocumentAttribute.subjectAttribute] = subject
        a[PDFDocumentAttribute.keywordsAttribute] = keywords
            .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        doc.documentAttributes = a
        try write(doc, to: out)
    }
}
