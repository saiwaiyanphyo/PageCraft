import AppKit
import PDFKit
import SwiftUI

enum ToolCategory: String, CaseIterable, Identifiable {
    case all = "All tools"
    case create = "Create"
    case invoices = "Invoices"
    case edit = "Edit"
    case organize = "Organize"
    case optimize = "Optimize & repair"
    case security = "Security & privacy"
    case view = "View & check"
    case convertTo = "Convert to PDF"
    case convertFrom = "Convert from PDF"
    case images = "Convert images"
    case desktop = "Desktop"
    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .create: return "plus.square.on.square"
        case .invoices: return "doc.text.below.ecg"
        case .edit: return "pencil.and.outline"
        case .organize: return "square.on.square"
        case .optimize: return "wrench.and.screwdriver"
        case .security: return "lock.shield"
        case .view: return "eye"
        case .convertTo: return "arrow.right.doc.on.clipboard"
        case .convertFrom: return "arrow.up.doc"
        case .images: return "photo.stack"
        case .desktop: return "desktopcomputer"
        }
    }
}

enum InputKind: Equatable {
    case pdf, images, both
    /// Files with these extensions (lower case, without the dot).
    case files([String])
    /// The tool makes something new and takes no files.
    case none
}

enum Tool: String, CaseIterable, Identifiable {
    // The first fifteen tools (their own option screens).
    case merge, split, organize, extract, remove, rotate, compress
    case imagesToPDF, pdfToImages, extractText
    case protect, unlock
    case watermark, pageNumbers, metadata
    // Create
    case createPDF, writePDF, cameraPDF, straighten, webToPDF, collage, card, formCreate, jobApplication, qrCode
    // Invoices
    case invoice, invoiceVisual, eInvoice, pdfToEInvoice, eInvoiceToPDF, eInvoiceValidate
    // Edit
    case editPDF, annotate, fillForm, makeFillable, overlay, crop, pageSize, pdfInfo
    // Organize
    case assemble, nUp, printPDF, booklet, poster, halve, bookmarks, extractImages, copyText
    // Optimize & repair
    case grayscale, invert, webOptimize, ocr, repair, rasterize, flatten
    // Security & privacy
    case sign, redact, stripMetadata, passwordGen
    // View & check
    case viewPDF, compare, searchPDFs, checkPDFA, verifySignatures
    // Convert to PDF
    case wordToPDF, powerPointToPDF, excelToPDF, jpgToPDF, pngToPDF, webpToPDF, heicToPDF
    case svgToPDF, tiffToPDF, docxToPDF, pptxToPDF, xlsxToPDF, docToPDF, pptToPDF, xlsToPDF, odtToPDF, odgToPDF
    case odsToPDF, odpToPDF, textToPDF, rtfToPDF, epubToPDF, psToPDF, markdownToPDF, pubToPDF, emlToPDF, htmlToPDF
    case publisherToPDF, convertToPDF
    // Convert from PDF
    case convertFromPDF, pdfToWord, pdfToPowerPoint, pdfToExcel, pdfToJPG, pdfToPNG, pdfToSVG, pdfToTIFF
    case pdfToDOCX, pdfToPPTX, pdfToXLSX, pdfToODT, pdfToODS, pdfToODP, pdfToRTF, pdfToEPUB, pdfToHTML, pdfToMarkdown
    // Convert images
    case compressImages, heicToJPG, heicToPNG, webpToJPG, webpToPNG, svgToJPG, svgToPNG
    // Desktop
    case printMenu
    var id: String { rawValue }

    /// The declarative description of every tool added after the first fifteen.
    var spec: FeatureSpec? { FeatureCatalog.specs[self] }

    /// Tools that open the page organizer instead of a files-and-options screen.
    var opensOrganizer: Bool { self == .organize || self == .assemble }

    var title: String {
        switch self {
        case .merge: return "Merge PDF"
        case .split: return "Split PDF"
        case .organize: return "Rearrange pages"
        case .extract: return "Extract pages"
        case .remove: return "Remove pages"
        case .rotate: return "Rotate pages"
        case .compress: return "Compress PDF"
        case .imagesToPDF: return "Images to PDF"
        case .pdfToImages: return "PDF to Images"
        case .extractText: return "PDF to Text"
        case .protect: return "Protect PDF"
        case .unlock: return "Unlock PDF"
        case .watermark: return "Add watermark"
        case .pageNumbers: return "Add page numbers"
        case .metadata: return "Change document info"
        default: return spec?.title ?? rawValue
        }
    }

    var subtitle: String {
        switch self {
        case .merge: return "Join several PDFs and pictures into one file"
        case .split: return "Break a PDF into single pages or parts"
        case .organize: return "Reorder, rotate and delete pages visually"
        case .extract: return "Save chosen pages as a new PDF"
        case .remove: return "Take unwanted pages out of a PDF"
        case .rotate: return "Turn pages a quarter or half turn"
        case .compress: return "Make PDFs smaller for e-mail and upload"
        case .imagesToPDF: return "Turn photos and scans into a PDF"
        case .pdfToImages: return "Save every page as a PNG or JPEG"
        case .extractText: return "Pull out all the text as a plain text file"
        case .protect: return "Require a password to open the PDF"
        case .unlock: return "Remove the password from a PDF you own"
        case .watermark: return "Stamp text like DRAFT across every page"
        case .pageNumbers: return "Number the pages at the top or bottom"
        case .metadata: return "Change title, author, subject and keywords"
        default: return spec?.subtitle ?? ""
        }
    }

    var symbol: String {
        switch self {
        case .merge: return "rectangle.stack.badge.plus"
        case .split: return "scissors"
        case .organize: return "square.grid.3x3.square"
        case .extract: return "doc.on.doc"
        case .remove: return "trash"
        case .rotate: return "rotate.right"
        case .compress: return "arrow.down.right.and.arrow.up.left"
        case .imagesToPDF: return "photo.on.rectangle.angled"
        case .pdfToImages: return "photo"
        case .extractText: return "text.alignleft"
        case .protect: return "lock.fill"
        case .unlock: return "lock.open.fill"
        case .watermark: return "seal.fill"
        case .pageNumbers: return "number"
        case .metadata: return "info.circle.fill"
        default: return spec?.symbol ?? "doc"
        }
    }

    var color: Color {
        switch self {
        case .merge: return Color(red: 0.89, green: 0.27, blue: 0.24)
        case .split: return Color(red: 0.95, green: 0.55, blue: 0.15)
        case .organize: return Color(red: 0.55, green: 0.36, blue: 0.85)
        case .extract: return Color(red: 0.16, green: 0.62, blue: 0.56)
        case .remove: return Color(red: 0.78, green: 0.22, blue: 0.40)
        case .rotate: return Color(red: 0.20, green: 0.50, blue: 0.90)
        case .compress: return Color(red: 0.20, green: 0.68, blue: 0.35)
        case .imagesToPDF: return Color(red: 0.93, green: 0.40, blue: 0.55)
        case .pdfToImages: return Color(red: 0.10, green: 0.62, blue: 0.80)
        case .extractText: return Color(red: 0.42, green: 0.47, blue: 0.55)
        case .protect: return Color(red: 0.25, green: 0.30, blue: 0.62)
        case .unlock: return Color(red: 0.36, green: 0.55, blue: 0.75)
        case .watermark: return Color(red: 0.70, green: 0.45, blue: 0.20)
        case .pageNumbers: return Color(red: 0.30, green: 0.55, blue: 0.45)
        case .metadata: return Color(red: 0.50, green: 0.50, blue: 0.62)
        default: return spec?.color ?? Theme.accent
        }
    }

    /// The groups a tool is listed in, as in the original (some tools sit in two groups).
    var categories: [ToolCategory] {
        switch self {
        case .merge, .split, .organize, .extract, .remove, .rotate: return [.organize]
        case .compress: return [.optimize]
        case .imagesToPDF: return [.create, .convertTo]
        case .pdfToImages, .extractText: return [.convertFrom]
        case .protect, .unlock: return [.security]
        case .watermark, .pageNumbers, .metadata: return [.edit]
        default: return spec?.categories ?? [.create]
        }
    }

    var accepts: InputKind {
        switch self {
        case .merge: return .both
        case .imagesToPDF: return .images
        case .split, .organize, .extract, .remove, .rotate, .compress, .pdfToImages, .extractText,
             .protect, .unlock, .watermark, .pageNumbers, .metadata: return .pdf
        default: return spec?.accepts ?? .pdf
        }
    }

    var actionTitle: String {
        switch self {
        case .merge: return "Merge into one PDF"
        case .split: return "Split"
        case .extract: return "Extract pages"
        case .remove: return "Remove pages"
        case .rotate: return "Rotate"
        case .compress: return "Compress"
        case .imagesToPDF: return "Create PDF"
        case .pdfToImages: return "Save pictures"
        case .extractText: return "Save text"
        case .protect: return "Protect"
        case .unlock: return "Unlock"
        case .watermark: return "Add watermark"
        case .pageNumbers: return "Add numbers"
        case .metadata: return "Save info"
        case .organize: return "Save"
        default: return spec?.action ?? "Start"
        }
    }
}

// MARK: - Input files

struct InputFile: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    let isImage: Bool
    let pageCount: Int
    let isLocked: Bool
    let size: Int64

    init(url: URL) {
        self.url = url
        self.isImage = PDFOps.isImage(url)
        self.size = PDFOps.fileSize(url)
        if isImage {
            pageCount = 1
            isLocked = false
        } else if let doc = PDFDocument(url: url) {
            isLocked = doc.isLocked
            pageCount = doc.isLocked ? 0 : doc.pageCount
        } else {
            pageCount = 0
            isLocked = false
        }
    }

    var name: String { url.lastPathComponent }

    var detail: String {
        let sizeText = SizeText.format(size)
        if isImage { return "Picture · \(sizeText)" }
        if isLocked { return "Password protected · \(sizeText)" }
        return "\(pageCount) page\(pageCount == 1 ? "" : "s") · \(sizeText)"
    }
}

// MARK: - Session per tool

enum RunStatus: Equatable {
    case success(String)
    case failure(String)
}

final class ToolSession: NSObject, ObservableObject {
    let tool: Tool
    init(tool: Tool) {
        self.tool = tool
        super.init()
        for o in tool.spec?.options ?? [] where !o.key.isEmpty { values[o.key] = o.value }
    }

    /// Option values of the tools described by a FeatureSpec, by option key.
    @Published var values: [String: String] = [:]
    /// A hand-drawn signature (Sign PDF).
    @Published var signature: NSImage?
    /// Text a tool reports (PDF info, search results, checks, passwords...).
    @Published var report: String?
    /// The newest result shown in the preview (live-preview tools).
    @Published var previewURL: URL?

    // Live preview of files-in tools: what the result will look like before anything is saved.
    @Published var liveOutputs: [URL] = []
    @Published var liveReport: String?
    @Published var liveState: LiveState = .idle
    var liveSignature = ""
    var liveGeneration = 0
    var liveFolder: URL?
    /// The settings the last saved result was made with.
    var savedSignature = ""

    @Published var files: [InputFile] = []
    @Published var isWorking = false
    @Published var progressText = ""
    @Published var status: RunStatus?
    @Published var outputs: [URL] = []
    @Published var outputFolder: URL?

    // Options
    @Published var mergeName = "Merged"
    @Published var splitMode: SplitMode = .everyPage
    @Published var splitEvery = 2
    @Published var splitRanges = "1-3, 4-6"
    @Published var pageRanges = "1-2"
    @Published var rotateAngle = 90
    @Published var rotateRanges = ""
    @Published var compressLevel: CompressLevel = .balanced
    @Published var imagePageSize: ImagePageSize = .a4
    @Published var imageMargin: Double = 20
    @Published var imagesCombine = true
    @Published var imageFormat: ImageFormat = .png
    @Published var imageDPI = 150
    @Published var password = ""
    @Published var password2 = ""
    @Published var allowPrinting = true
    @Published var allowCopying = true
    @Published var watermarkText = "CONFIDENTIAL"
    @Published var watermarkSize: Double = 64
    @Published var watermarkOpacity: Double = 0.25
    @Published var watermarkDiagonal = true
    @Published var watermarkColor: StampColor = .red
    @Published var numberFormat: NumberFormat = .pageOfTotal
    @Published var numberPosition: NumberPosition = .bottomCenter
    @Published var numberStart = 1
    @Published var numberSize: Double = 11
    @Published var metaTitle = ""
    @Published var metaAuthor = ""
    @Published var metaSubject = ""
    @Published var metaKeywords = ""

    func accepts(_ url: URL) -> Bool {
        switch tool.accepts {
        case .pdf: return PDFOps.isPDF(url)
        case .images: return PDFOps.isImage(url)
        case .both: return PDFOps.isPDF(url) || PDFOps.isImage(url)
        case .files(let exts): return exts.contains(url.pathExtension.lowercased())
        case .none: return false
        }
    }

    func add(_ urls: [URL]) {
        var rejected: [String] = []
        for u in urls {
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: u.path, isDirectory: &isDir), isDir.boolValue {
                let inside = (try? FileManager.default.contentsOfDirectory(at: u, includingPropertiesForKeys: nil)) ?? []
                add(inside.filter { accepts($0) }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending })
                continue
            }
            guard accepts(u) else { rejected.append(u.lastPathComponent); continue }
            if files.contains(where: { $0.url == u }) { continue }
            files.append(InputFile(url: u))
        }
        if tool == .metadata, let first = files.first, metaTitle.isEmpty && metaAuthor.isEmpty {
            let info = PDFOps.readInfo(first.url)
            metaTitle = info.title; metaAuthor = info.author; metaSubject = info.subject; metaKeywords = info.keywords
        }
        if !rejected.isEmpty {
            let kind: String
            switch tool.accepts {
            case .images: kind = "pictures"
            case .pdf: kind = "PDF files"
            case .both: kind = "PDFs or pictures"
            case .files(let exts): kind = exts.prefix(8).map { "." + $0 }.joined(separator: " ") + " files"
            case .none: kind = "no files"
            }
            status = .failure("This tool takes \(kind). Skipped: \(rejected.joined(separator: ", "))")
        } else {
            status = nil
        }
        outputs = []
    }

    func remove(_ file: InputFile) {
        files.removeAll { $0.id == file.id }
    }

    func move(_ file: InputFile, by delta: Int) {
        guard let i = files.firstIndex(of: file) else { return }
        let j = i + delta
        guard j >= 0 && j < files.count else { return }
        files.swapAt(i, j)
    }

    var effectiveFolder: URL? {
        outputFolder ?? files.first?.url.deletingLastPathComponent() ?? FeatureContext.defaultFolder
    }

    var folderLabel: String {
        if let f = outputFolder { return f.lastPathComponent }
        if let f = files.first?.url.deletingLastPathComponent() { return "Same folder (\(f.lastPathComponent))" }
        if tool.accepts == .none { return FeatureContext.defaultFolder.lastPathComponent }
        return "Same folder as the files"
    }

    func validate() -> String? {
        if files.isEmpty { return "Add a file first — drop it in the box or click Add files." }
        switch tool {
        case .protect:
            if password.isEmpty { return "Type a password." }
            if password != password2 { return "The two passwords don't match." }
        case .watermark:
            if watermarkText.trimmingCharacters(in: .whitespaces).isEmpty { return "Type the watermark text." }
        case .merge:
            if files.count < 2 { return "Add at least two files to merge." }
        default: break
        }
        if tool != .unlock, let locked = files.first(where: { $0.isLocked }) {
            return "“\(locked.name)” is password protected. Unlock it first with the Unlock tool."
        }
        return nil
    }

    func run() {
        savedSignature = currentSignature()
        if tool.spec != nil { runFeature(); return }
        if let problem = validate() { status = .failure(problem); return }
        guard let folder = effectiveFolder else { return }
        isWorking = true
        status = nil
        outputs = []
        progressText = "Working…"
        let job = Job(session: self, folder: folder)
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let outs = try job.perform { text in
                    DispatchQueue.main.async { self.progressText = text }
                }
                DispatchQueue.main.async {
                    self.isWorking = false
                    self.outputs = outs
                    self.status = .success(job.summary(outs))
                }
            } catch {
                DispatchQueue.main.async {
                    self.isWorking = false
                    self.status = .failure(error.localizedDescription)
                }
            }
        }
    }
}

/// An immutable copy of a session's settings that runs off the main thread.
struct Job {
    let tool: Tool
    let files: [InputFile]
    let folder: URL
    let mergeName: String
    let splitMode: SplitMode, splitEvery: Int, splitRanges: String
    let pageRanges: String
    let rotateAngle: Int, rotateRanges: String
    let compressLevel: CompressLevel
    let imagePageSize: ImagePageSize, imageMargin: Double, imagesCombine: Bool
    let imageFormat: ImageFormat, imageDPI: Int
    let password: String, allowPrinting: Bool, allowCopying: Bool
    let watermarkText: String, watermarkSize: Double, watermarkOpacity: Double, watermarkDiagonal: Bool
    let watermarkColor: StampColor
    let numberFormat: NumberFormat, numberPosition: NumberPosition, numberStart: Int, numberSize: Double
    let metaTitle: String, metaAuthor: String, metaSubject: String, metaKeywords: String

    init(session s: ToolSession, folder: URL) {
        tool = s.tool; files = s.files; self.folder = folder
        mergeName = s.mergeName
        splitMode = s.splitMode; splitEvery = s.splitEvery; splitRanges = s.splitRanges
        pageRanges = s.pageRanges
        rotateAngle = s.rotateAngle; rotateRanges = s.rotateRanges
        compressLevel = s.compressLevel
        imagePageSize = s.imagePageSize; imageMargin = s.imageMargin; imagesCombine = s.imagesCombine
        imageFormat = s.imageFormat; imageDPI = s.imageDPI
        password = s.password; allowPrinting = s.allowPrinting; allowCopying = s.allowCopying
        watermarkText = s.watermarkText; watermarkSize = s.watermarkSize; watermarkOpacity = s.watermarkOpacity
        watermarkDiagonal = s.watermarkDiagonal; watermarkColor = s.watermarkColor
        numberFormat = s.numberFormat; numberPosition = s.numberPosition; numberStart = s.numberStart
        numberSize = s.numberSize
        metaTitle = s.metaTitle; metaAuthor = s.metaAuthor; metaSubject = s.metaSubject; metaKeywords = s.metaKeywords
    }

    private func out(_ file: InputFile, _ suffix: String, ext: String = "pdf") -> URL {
        PDFOps.uniqueURL(in: folder, base: PDFOps.baseName(file.url) + suffix, ext: ext)
    }

    func perform(progress: (String) -> Void) throws -> [URL] {
        let urls = files.map(\.url)
        switch tool {
        case .merge:
            let name = mergeName.trimmingCharacters(in: .whitespaces).isEmpty ? "Merged" : mergeName
            let dest = PDFOps.uniqueURL(in: folder, base: name, ext: "pdf")
            progress("Merging \(files.count) files…")
            try PDFOps.merge(urls, to: dest)
            return [dest]
        case .imagesToPDF:
            if imagesCombine {
                let dest = PDFOps.uniqueURL(in: folder, base: files.count == 1 ? PDFOps.baseName(urls[0]) : "Pictures", ext: "pdf")
                try PDFOps.imagesToPDF(urls, pageSize: imagePageSize, margin: imageMargin, to: dest)
                return [dest]
            }
            var outs: [URL] = []
            for f in files {
                let dest = out(f, "")
                try PDFOps.imagesToPDF([f.url], pageSize: imagePageSize, margin: imageMargin, to: dest)
                outs.append(dest)
            }
            return outs
        default:
            break
        }
        var outs: [URL] = []
        for (n, f) in files.enumerated() {
            progress("File \(n + 1) of \(files.count): \(f.name)")
            switch tool {
            case .split:
                outs += try PDFOps.split(f.url, mode: splitMode, every: splitEvery, ranges: splitRanges, outDir: folder)
            case .extract:
                let d = out(f, " - extracted"); try PDFOps.extract(f.url, ranges: pageRanges, to: d); outs.append(d)
            case .remove:
                let d = out(f, " - pages removed"); try PDFOps.remove(f.url, ranges: pageRanges, to: d); outs.append(d)
            case .rotate:
                let d = out(f, " - rotated"); try PDFOps.rotate(f.url, angle: rotateAngle, ranges: rotateRanges, to: d); outs.append(d)
            case .compress:
                let d = out(f, " - compressed"); try PDFOps.compress(f.url, level: compressLevel, to: d); outs.append(d)
            case .pdfToImages:
                outs += try PDFOps.pdfToImages(f.url, format: imageFormat, dpi: imageDPI, outDir: folder)
            case .extractText:
                let d = out(f, "", ext: "txt"); try PDFOps.extractText(f.url, to: d); outs.append(d)
            case .protect:
                let d = out(f, " - protected")
                try PDFOps.protect(f.url, password: password, allowPrinting: allowPrinting, allowCopying: allowCopying, to: d)
                outs.append(d)
            case .unlock:
                let d = out(f, " - unlocked"); try PDFOps.unlock(f.url, password: password, to: d); outs.append(d)
            case .watermark:
                let d = out(f, " - watermarked")
                try PDFOps.watermark(f.url, text: watermarkText, fontSize: watermarkSize, opacity: watermarkOpacity,
                                     diagonal: watermarkDiagonal, color: watermarkColor, to: d)
                outs.append(d)
            case .pageNumbers:
                let d = out(f, " - numbered")
                try PDFOps.pageNumbers(f.url, format: numberFormat, position: numberPosition, start: numberStart,
                                       fontSize: numberSize, to: d)
                outs.append(d)
            case .metadata:
                let d = out(f, " - info")
                try PDFOps.setInfo(f.url, title: metaTitle, author: metaAuthor, subject: metaSubject, keywords: metaKeywords, to: d)
                outs.append(d)
            default:
                break
            }
        }
        return outs
    }

    func summary(_ outs: [URL]) -> String {
        let count = outs.count
        if tool == .compress {
            let before = files.reduce(Int64(0)) { $0 + $1.size }
            let after = outs.reduce(Int64(0)) { $0 + PDFOps.fileSize($1) }
            let fmt = { (b: Int64) in SizeText.format(b) }
            if after >= before {
                return "Done, but the file didn't get smaller (\(fmt(before)) → \(fmt(after))). Try a stronger level."
            }
            let pct = before > 0 ? Int((1 - Double(after) / Double(before)) * 100) : 0
            return "Done: \(fmt(before)) → \(fmt(after)) (\(pct)% smaller)."
        }
        return count == 1 ? "Done — saved “\(outs[0].lastPathComponent)”." : "Done — saved \(count) files."
    }
}

/// File sizes written the way the original writes amounts (function 0x402460): below 1 MiB
/// (0x100000 bytes) as KB with two decimals, otherwise as MB with two decimals; one KB is
/// 1024 bytes (constant 0.0009765625 at 0x48b660); a negative amount shows "?".
enum SizeText {
    static let mebibyte: Int64 = 0x100000
    static let perKilo = 0.0009765625

    static func format(_ bytes: Int64) -> String {
        if bytes < 0 { return "?" }
        if bytes < mebibyte { return String(format: "%.2f KB", Double(bytes) * perKilo) }
        return String(format: "%.2f MB", Double(bytes) * perKilo * perKilo)
    }
}
