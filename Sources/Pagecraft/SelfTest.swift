import AppKit
import PDFKit

/// Runs every tool on generated sample files and prints what happened.
enum SelfTest {
    static func makeSample(_ url: URL, pages: Int, label: String) {
        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
        for i in 1...pages {
            ctx.beginPDFPage(nil)
            ctx.setFillColor(NSColor(calibratedHue: CGFloat(i) / CGFloat(pages + 1), saturation: 0.4, brightness: 0.95, alpha: 1).cgColor)
            ctx.fill(CGRect(x: 40, y: 600, width: 515, height: 200))
            PDFOps.drawText("\(label) page \(i)", in: ctx, at: CGPoint(x: 297, y: 700),
                            font: .boldSystemFont(ofSize: 40), color: .black)
            PDFOps.drawText("Some body text for the extract-text tool.", in: ctx, at: CGPoint(x: 297, y: 400),
                            font: .systemFont(ofSize: 16), color: .darkGray)
            ctx.endPDFPage()
        }
        ctx.closePDF()
    }

    static func makeImage(_ url: URL) {
        let img = NSImage(size: NSSize(width: 800, height: 600))
        img.lockFocus()
        NSGradient(colors: [.systemTeal, .systemIndigo])!.draw(in: NSRect(x: 0, y: 0, width: 800, height: 600), angle: 30)
        img.unlockFocus()
        if let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: url)
        }
    }

    static func pages(_ url: URL, password: String? = nil) -> Int {
        guard let d = PDFDocument(url: url) else { return -1 }
        if d.isLocked { if let p = password, d.unlock(withPassword: p) { return d.pageCount }; return -2 }
        return d.pageCount
    }

    static func run(in dir: URL) -> Bool {
        let fm = FileManager.default
        try? fm.removeItem(at: dir)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let a = dir.appendingPathComponent("A.pdf"), b = dir.appendingPathComponent("B.pdf")
        let pic = dir.appendingPathComponent("pic.png")
        makeSample(a, pages: 5, label: "Alpha")
        makeSample(b, pages: 3, label: "Beta")
        makeImage(pic)
        var allOK = true
        func check(_ name: String, _ ok: Bool, _ detail: String = "") {
            print("\(ok ? "PASS" : "FAIL")  \(name) \(detail)")
            if !ok { allOK = false }
        }
        func attempt(_ name: String, _ body: () throws -> Void) {
            do { try body() } catch { check(name, false, error.localizedDescription) }
        }

        attempt("merge") {
            let o = dir.appendingPathComponent("merged.pdf")
            try PDFOps.merge([a, b, pic], to: o)
            check("merge", pages(o) == 9, "pages=\(pages(o))")
        }
        attempt("split") {
            let d = dir.appendingPathComponent("split"); try fm.createDirectory(at: d, withIntermediateDirectories: true)
            let outs = try PDFOps.split(a, mode: .everyN, every: 2, ranges: "", outDir: d)
            check("split every 2", outs.count == 3 && pages(outs[2]) == 1, "files=\(outs.count)")
            let outs2 = try PDFOps.split(a, mode: .ranges, every: 1, ranges: "1-2, 3-5", outDir: d)
            check("split ranges", outs2.count == 2 && pages(outs2[1]) == 3)
        }
        attempt("extract") {
            let o = dir.appendingPathComponent("extract.pdf")
            try PDFOps.extract(a, ranges: "1, 3-4", to: o)
            check("extract", pages(o) == 3)
        }
        attempt("remove") {
            let o = dir.appendingPathComponent("remove.pdf")
            try PDFOps.remove(a, ranges: "2-3", to: o)
            check("remove", pages(o) == 3)
        }
        attempt("rotate") {
            let o = dir.appendingPathComponent("rotate.pdf")
            try PDFOps.rotate(a, angle: 90, ranges: "1", to: o)
            let r = PDFDocument(url: o)?.page(at: 0)?.rotation ?? -1
            check("rotate", r == 90, "rotation=\(r)")
            // render the rotated page to check orientation
            if let rd = PDFDocument(url: o), let p = rd.page(at: 0), let img = PDFOps.render(p, scale: 0.5),
               let png = PDFOps.encode(img, type: .png) {
                try png.write(to: dir.appendingPathComponent("rotate-render.png"))
                check("rotate render landscape", img.width > img.height, "\(img.width)x\(img.height)")
            }
        }
        attempt("compress") {
            for level in CompressLevel.allCases {
                let o = dir.appendingPathComponent("compress-\(level == .light ? "light" : level == .balanced ? "balanced" : "strong").pdf")
                try PDFOps.compress(merged(dir), level: level, to: o)
                check("compress \(level)", pages(o) == 9 && PDFOps.fileSize(o) <= PDFOps.fileSize(merged(dir)), "size \(PDFOps.fileSize(merged(dir))) -> \(PDFOps.fileSize(o))")
            }
        }
        attempt("images to pdf") {
            let o = dir.appendingPathComponent("images.pdf")
            try PDFOps.imagesToPDF([pic, pic], pageSize: .a4, margin: 20, to: o)
            let size = PDFDocument(url: o)?.page(at: 0)?.bounds(for: .mediaBox).size ?? .zero
            check("images to pdf", pages(o) == 2, "page size \(size)")
        }
        attempt("pdf to images") {
            let d = dir.appendingPathComponent("imgs"); try fm.createDirectory(at: d, withIntermediateDirectories: true)
            let outs = try PDFOps.pdfToImages(b, format: .png, dpi: 72, outDir: d)
            check("pdf to images", outs.count == 3)
        }
        attempt("protect/unlock") {
            let o = dir.appendingPathComponent("protected.pdf")
            try PDFOps.protect(a, password: "secret", allowPrinting: false, allowCopying: false, to: o)
            check("protect locked", pages(o) == -2)
            check("protect opens with pw", pages(o, password: "secret") == 5)
            let u = dir.appendingPathComponent("unlocked.pdf")
            try PDFOps.unlock(o, password: "secret", to: u)
            check("unlock", pages(u) == 5 && PDFDocument(url: u)?.isEncrypted == false)
            do { try PDFOps.unlock(o, password: "nope", to: dir.appendingPathComponent("bad.pdf")); check("wrong pw rejected", false) }
            catch { check("wrong pw rejected", true) }
        }
        attempt("watermark") {
            let o = dir.appendingPathComponent("watermark.pdf")
            try PDFOps.watermark(a, text: "DRAFT", fontSize: 90, opacity: 0.3, diagonal: true, color: .red, to: o)
            check("watermark", pages(o) == 5)
            if let wd = PDFDocument(url: o), let p = wd.page(at: 0), let img = PDFOps.render(p, scale: 0.6),
               let png = PDFOps.encode(img, type: .png) { try png.write(to: dir.appendingPathComponent("watermark-render.png")) }
        }
        attempt("page numbers") {
            let o = dir.appendingPathComponent("numbered.pdf")
            try PDFOps.pageNumbers(a, format: .pageOfTotal, position: .bottomCenter, start: 1, fontSize: 12, to: o)
            let text = PDFDocument(url: o)?.page(at: 1)?.string ?? ""
            check("page numbers", text.contains("Page 2 of 5"), "")
        }
        attempt("text") {
            let o = dir.appendingPathComponent("A.txt")
            try PDFOps.extractText(a, to: o)
            let t = (try? String(contentsOf: o)) ?? ""
            check("extract text", t.contains("Alpha page 3"))
        }
        attempt("metadata") {
            let o = dir.appendingPathComponent("info.pdf")
            try PDFOps.setInfo(a, title: "My Title", author: "Me", subject: "Test", keywords: "one, two", to: o)
            let info = PDFOps.readInfo(o)
            check("metadata", info.title == "My Title" && info.author == "Me", "\(info)")
        }
        attempt("ranges") {
            check("range parse", try PageRanges.parse("1-3, 5, 8-", pageCount: 9) == [0, 1, 2, 4, 7, 8])
            check("range last", try PageRanges.parse("last", pageCount: 4) == [3])
        }
        attempt("size text") {
            check("size KB", SizeText.format(512) == "0.50 KB", SizeText.format(512))
            check("size KB edge", SizeText.format(0xFFFFF) == "1024.00 KB", SizeText.format(0xFFFFF))
            check("size MB", SizeText.format(0x100000) == "1.00 MB", SizeText.format(0x100000))
            check("size MB 2.5", SizeText.format(2_621_440) == "2.50 MB", SizeText.format(2_621_440))
            check("size unknown", SizeText.format(-1) == "?")
        }
        print(allOK ? "ALL PASSED" : "SOME FAILED")
        return allOK
    }

    static func merged(_ dir: URL) -> URL { dir.appendingPathComponent("merged.pdf") }
}
