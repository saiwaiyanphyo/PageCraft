import AppKit
import PDFKit
import SwiftUI
import UniformTypeIdentifiers
import WebKit

// MARK: - Describing a tool

enum OptionKind {
    case text(placeholder: String)
    case area(height: CGFloat)
    case secure
    case number(min: Double, max: Double, step: Double, unit: String)
    case choice([String])
    case toggle
    case signature
    case info
}

/// One setting a tool shows in its Options panel. Values are kept as text.
struct OptionSpec {
    var key: String
    var label: String
    var kind: OptionKind
    var value: String
    var hint: String?
    var when: (key: String, values: [String])?

    static func text(_ key: String, _ label: String, _ value: String = "", placeholder: String = "", hint: String? = nil) -> OptionSpec {
        OptionSpec(key: key, label: label, kind: .text(placeholder: placeholder), value: value, hint: hint)
    }
    static func area(_ key: String, _ label: String, _ value: String = "", height: CGFloat = 110, hint: String? = nil) -> OptionSpec {
        OptionSpec(key: key, label: label, kind: .area(height: height), value: value, hint: hint)
    }
    static func secure(_ key: String, _ label: String, hint: String? = nil) -> OptionSpec {
        OptionSpec(key: key, label: label, kind: .secure, value: "", hint: hint)
    }
    static func number(_ key: String, _ label: String, _ value: Double, _ min: Double, _ max: Double,
                       step: Double = 1, unit: String = "", hint: String? = nil) -> OptionSpec {
        OptionSpec(key: key, label: label, kind: .number(min: min, max: max, step: step, unit: unit),
                   value: Num.text(value), hint: hint)
    }
    static func choice(_ key: String, _ label: String, _ options: [String], _ value: String? = nil, hint: String? = nil) -> OptionSpec {
        OptionSpec(key: key, label: label, kind: .choice(options), value: value ?? options.first ?? "", hint: hint)
    }
    static func toggle(_ key: String, _ label: String, _ on: Bool, hint: String? = nil) -> OptionSpec {
        OptionSpec(key: key, label: label, kind: .toggle, value: on ? "1" : "0", hint: hint)
    }
    static func signature(hint: String? = nil) -> OptionSpec {
        OptionSpec(key: "", label: "Draw your signature", kind: .signature, value: "", hint: hint)
    }
    static func info(_ text: String) -> OptionSpec {
        OptionSpec(key: "", label: "", kind: .info, value: "", hint: text)
    }
    func when(_ key: String, _ values: String...) -> OptionSpec {
        var c = self; c.when = (key, values); return c
    }
}

enum EditorMode: String { case reader, edit, annotate, fill, copy }

enum FeatureScreen { case editor(EditorMode), camera }

struct FeatureSpec {
    var title: String
    var subtitle: String
    var symbol: String
    var color: Color
    var categories: [ToolCategory]
    var accepts: InputKind = .pdf
    var minFiles = 1
    var action = "Start"
    var options: [OptionSpec] = []
    var screen: FeatureScreen? = nil
    /// Re-render into a preview as the options change (Create invoice visually).
    var livePreview = false
    var run: ((FeatureContext) throws -> [URL])? = nil
}

/// Colours for the tool tiles, one per group so the grid stays calm.
enum Palette {
    static let create = Color(red: 0.93, green: 0.40, blue: 0.40)
    static let invoice = Color(red: 0.16, green: 0.55, blue: 0.48)
    static let edit = Color(red: 0.70, green: 0.45, blue: 0.20)
    static let organize = Color(red: 0.55, green: 0.36, blue: 0.85)
    static let optimize = Color(red: 0.20, green: 0.62, blue: 0.35)
    static let security = Color(red: 0.25, green: 0.33, blue: 0.65)
    static let view = Color(red: 0.12, green: 0.55, blue: 0.75)
    static let convertTo = Color(red: 0.85, green: 0.30, blue: 0.25)
    static let convertFrom = Color(red: 0.20, green: 0.45, blue: 0.85)
    static let images = Color(red: 0.90, green: 0.50, blue: 0.15)
    static let desktop = Color(red: 0.42, green: 0.47, blue: 0.55)
}

enum FeatureCatalog {
    static let specs: [Tool: FeatureSpec] = {
        var all: [Tool: FeatureSpec] = [:]
        for part in [CreateOps.specs, InvoiceOps.specs, EditOps.specs, OrganizeOps.specs, OptimizeOps.specs,
                     SecurityOps.specs, CheckOps.specs, ConvertTo.specs, ConvertFrom.specs, ImageOps.specs,
                     DesktopOps.specs] {
            all.merge(part) { a, _ in a }
        }
        return all
    }()
}

// MARK: - Running a tool

enum Num {
    static func text(_ v: Double) -> String {
        v.rounded() == v ? String(Int(v)) : String(v)
    }
    static func parse(_ s: String) -> Double? {
        Double(s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
    }
}

final class FeatureContext {
    static var defaultFolder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
    }

    let tool: Tool
    let files: [URL]
    let folder: URL
    let values: [String: String]
    let signature: NSImage?
    let progress: (String) -> Void
    var report: String?

    init(tool: Tool, files: [URL], folder: URL, values: [String: String], signature: NSImage? = nil,
         progress: @escaping (String) -> Void = { _ in }) {
        self.tool = tool; self.files = files; self.folder = folder; self.values = values
        self.signature = signature; self.progress = progress
    }

    func s(_ key: String) -> String { values[key] ?? "" }
    func n(_ key: String) -> Double { Num.parse(s(key)) ?? 0 }
    func i(_ key: String) -> Int { Int(n(key).rounded()) }
    func b(_ key: String) -> Bool { s(key) == "1" }

    /// A new file in the output folder that doesn't overwrite anything.
    func out(_ base: String, _ ext: String = "pdf") -> URL {
        PDFOps.uniqueURL(in: folder, base: base, ext: ext)
    }
    func out(for file: URL, _ suffix: String, _ ext: String = "pdf") -> URL {
        out(PDFOps.baseName(file) + suffix, ext)
    }

    /// Runs `body` for each input file with a progress line.
    func each(_ body: (URL) throws -> [URL]) throws -> [URL] {
        var outs: [URL] = []
        for (n, f) in files.enumerated() {
            progress("File \(n + 1) of \(files.count): \(f.lastPathComponent)")
            outs += try body(f)
        }
        return outs
    }
}

extension ToolSession {
    func runFeature() {
        guard let spec = tool.spec else { return }
        if let screenProblem = featureProblem(spec) { status = .failure(screenProblem); return }
        guard let run = spec.run, let folder = effectiveFolder else { return }
        isWorking = true
        status = nil
        outputs = []
        report = nil
        progressText = "Working…"
        let ctx = FeatureContext(tool: tool, files: files.map(\.url), folder: folder, values: values,
                                 signature: signature) { text in
            DispatchQueue.main.async { self.progressText = text }
        }
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let outs = try run(ctx)
                DispatchQueue.main.async {
                    self.isWorking = false
                    self.outputs = outs
                    self.report = ctx.report
                    self.previewURL = outs.first
                    if outs.isEmpty {
                        self.status = .success(ctx.report == nil ? "Done." : "Done — see the result below.")
                    } else {
                        self.status = .success(outs.count == 1 ? "Done — saved “\(outs[0].lastPathComponent)”."
                                                               : "Done — saved \(outs.count) files.")
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    self.isWorking = false
                    self.report = ctx.report
                    self.status = .failure(error.localizedDescription)
                }
            }
        }
    }

    func featureProblem(_ spec: FeatureSpec) -> String? {
        if spec.accepts != .none && files.count < spec.minFiles {
            return spec.minFiles <= 1 ? "Add a file first — drop it in the box or click Add files."
                                      : "Add at least \(spec.minFiles) files."
        }
        if let locked = files.first(where: { $0.isLocked }) {
            return "“\(locked.name)” is password protected. Unlock it first with Unlock PDF."
        }
        return nil
    }

    @objc func previewSoon() { refreshPreview() }

    /// Live preview: render into a private folder whenever the options change.
    func refreshPreview() {
        guard let spec = tool.spec, spec.livePreview, let run = spec.run else { return }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pagecraft-preview-\(tool.rawValue)")
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let ctx = FeatureContext(tool: tool, files: files.map(\.url), folder: dir, values: values, signature: signature)
        DispatchQueue.global(qos: .userInitiated).async {
            let outs = (try? run(ctx)) ?? []
            DispatchQueue.main.async { self.previewURL = outs.first { $0.pathExtension == "pdf" } ?? outs.first }
        }
    }
}

// MARK: - Shared helpers

enum Main {
    /// Runs UI work (WebKit, printing, text layout) on the main thread.
    static func run<T>(_ work: () throws -> T) rethrows -> T {
        if Thread.isMainThread { return try work() }
        return try DispatchQueue.main.sync { try work() }
    }

    /// Waits for `done`, keeping the main run loop turning when called on it.
    @discardableResult
    static func wait(timeout: TimeInterval, until done: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while !done() {
            if Date() > end { return false }
            if Thread.isMainThread {
                RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.02))
            } else {
                Thread.sleep(forTimeInterval: 0.02)
            }
        }
        return true
    }
}

/// A flag shared between threads.
final class Box<T> {
    private let lock = NSLock()
    private var _value: T
    init(_ v: T) { _value = v }
    var value: T {
        get { lock.lock(); defer { lock.unlock() }; return _value }
        set { lock.lock(); _value = newValue; lock.unlock() }
    }
}

enum PaperSize: String, CaseIterable {
    case a4 = "A4", a3 = "A3", a5 = "A5", letter = "US Letter", legal = "US Legal"
    static let names = allCases.map(\.rawValue)

    var size: CGSize {
        switch self {
        case .a4: return CGSize(width: 595.28, height: 841.89)
        case .a3: return CGSize(width: 841.89, height: 1190.55)
        case .a5: return CGSize(width: 419.53, height: 595.28)
        case .letter: return CGSize(width: 612, height: 792)
        case .legal: return CGSize(width: 612, height: 1008)
        }
    }
    static func named(_ s: String, landscape: Bool = false) -> CGSize {
        let base = (PaperSize(rawValue: s) ?? .a4).size
        return landscape ? CGSize(width: base.height, height: base.width) : base
    }
    /// A friendly name for a page size in points, or its size in millimetres.
    static func describe(_ s: CGSize) -> String {
        let mm = { (p: CGFloat) in Int((p / 72 * 25.4).rounded()) }
        for p in allCases {
            let z = p.size
            if abs(z.width - s.width) < 3 && abs(z.height - s.height) < 3 { return "\(p.rawValue) portrait" }
            if abs(z.height - s.width) < 3 && abs(z.width - s.height) < 3 { return "\(p.rawValue) landscape" }
        }
        return "\(mm(s.width)) × \(mm(s.height)) mm"
    }
}

enum Units {
    static func mm(_ v: Double) -> CGFloat { CGFloat(v / 25.4 * 72) }
}

/// Writing PDFs page by page with Core Graphics.
final class PDFWriter {
    let ctx: CGContext
    let url: URL
    init(_ url: URL, info: [CFString: Any] = [:]) throws {
        guard let c = CGContext(url as CFURL, mediaBox: nil, info as CFDictionary) else {
            throw PDFOpError.writeFailed(url.lastPathComponent)
        }
        ctx = c; self.url = url
    }
    func page(_ size: CGSize, _ draw: (CGContext) -> Void) {
        var box = CGRect(origin: .zero, size: size)
        ctx.beginPage(mediaBox: &box)
        ctx.saveGState()
        draw(ctx)
        ctx.restoreGState()
        ctx.endPage()
    }
    func close() { ctx.closePDF() }

    /// Draws an AppKit-coordinate (unflipped) block with NSGraphicsContext set up.
    static func appKit(_ ctx: CGContext, _ draw: () -> Void) {
        let prev = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        draw()
        NSGraphicsContext.current = prev
    }
}

extension PDFPage {
    /// Draws the page's visible area into `rect` (keeping its proportions), rotation applied.
    func draw(in ctx: CGContext, fitting rect: CGRect, fill: Bool = false) {
        let size = PDFOps.displaySize(self)
        guard size.width > 0, size.height > 0 else { return }
        let s = fill ? max(rect.width / size.width, rect.height / size.height)
                     : min(rect.width / size.width, rect.height / size.height)
        let w = size.width * s, h = size.height * s
        ctx.saveGState()
        ctx.translateBy(x: rect.midX - w / 2, y: rect.midY - h / 2)
        ctx.scaleBy(x: s, y: s)
        draw(with: .cropBox, to: ctx)
        ctx.restoreGState()
    }
}

enum Shell {
    /// Runs a program and returns its exit status and output.
    @discardableResult
    static func run(_ path: String, _ args: [String], in dir: URL? = nil, timeout: TimeInterval = 300) throws -> (Int32, String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        if let dir { p.currentDirectoryURL = dir }
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        try p.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let deadline = Date().addingTimeInterval(timeout)
        while p.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
        if p.isRunning { p.terminate() }
        p.waitUntilExit()
        return (p.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}

enum Temp {
    static func dir(_ name: String = "work") -> URL {
        let d = FileManager.default.temporaryDirectory
            .appendingPathComponent("pagecraft-\(name)-\(UUID().uuidString.prefix(8))")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
}

/// Zip packages (OpenDocument, EPUB, Office Open XML) built with the system's zip tool.
enum Zip {
    /// Writes `files` (relative path → bytes) as a zip at `out`. A `mimetype` entry goes first, stored.
    static func write(_ files: [(String, Data)], to out: URL) throws {
        let dir = Temp.dir("zip")
        defer { try? FileManager.default.removeItem(at: dir) }
        for (path, data) in files {
            let u = dir.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: u)
        }
        try? FileManager.default.removeItem(at: out)
        if files.contains(where: { $0.0 == "mimetype" }) {
            try Shell.run("/usr/bin/zip", ["-X0", "-q", out.path, "mimetype"], in: dir)
            try Shell.run("/usr/bin/zip", ["-rX9", "-q", out.path, ".", "-x", "mimetype", "-x", ".*"], in: dir)
        } else {
            try Shell.run("/usr/bin/zip", ["-rX9", "-q", out.path, ".", "-x", ".*"], in: dir)
        }
        guard FileManager.default.fileExists(atPath: out.path) else { throw PDFOpError.writeFailed(out.lastPathComponent) }
    }

    static func unpack(_ file: URL) throws -> URL {
        let dir = Temp.dir("unzip")
        let (code, msg) = try Shell.run("/usr/bin/ditto", ["-x", "-k", file.path, dir.path])
        if code != 0 { throw PDFOpError.message("Couldn't open “\(file.lastPathComponent)”: \(msg.prefix(120))") }
        return dir
    }
}

enum XML {
    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
    static func load(_ url: URL) throws -> XMLDocument {
        do { return try XMLDocument(contentsOf: url, options: [.nodePreserveWhitespace]) } catch {
            throw PDFOpError.message("“\(url.lastPathComponent)” isn't readable XML.")
        }
    }
    /// Nodes matching a path of local names (namespace-free), e.g. "//*[local-name()='Name']".
    static func nodes(_ node: XMLNode, _ localPath: String) -> [XMLNode] {
        let xpath = localPath.split(separator: "/", omittingEmptySubsequences: false).map { part -> String in
            if part.isEmpty || part == "." || part == ".." || part.hasPrefix("@") || part.contains("(") { return String(part) }
            return "*[local-name()='\(part)']"
        }.joined(separator: "/")
        return (try? node.nodes(forXPath: xpath)) ?? []
    }
    static func text(_ node: XMLNode, _ localPath: String) -> String {
        nodes(node, localPath).first?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
}

/// Lays out rich text over as many pages as it needs (TextKit), images and tables included.
enum TextLayout {
    static func pdf(_ parts: [NSAttributedString], pageSize: CGSize, margin: CGFloat, to out: URL,
                    footer: Bool = false) throws {
        try Main.run {
            let writer = try PDFWriter(out)
            let content = CGSize(width: pageSize.width - margin * 2, height: pageSize.height - margin * 2)
            var pageNo = 0
            for text in parts {
                let storage = NSTextStorage(attributedString: text.length > 0 ? text : NSAttributedString(string: " "))
                let layout = NSLayoutManager()
                storage.addLayoutManager(layout)
                var containers: [NSTextContainer] = []
                repeat {
                    let c = NSTextContainer(size: content)
                    c.lineFragmentPadding = 0
                    layout.addTextContainer(c)
                    containers.append(c)
                    _ = layout.glyphRange(for: c)
                } while NSMaxRange(layout.glyphRange(for: containers.last!)) < layout.numberOfGlyphs && containers.count < 5000
                for c in containers {
                    let range = layout.glyphRange(for: c)
                    pageNo += 1
                    let n = pageNo
                    writer.page(pageSize) { ctx in
                        ctx.translateBy(x: 0, y: pageSize.height)
                        ctx.scaleBy(x: 1, y: -1)
                        let prev = NSGraphicsContext.current
                        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
                        let origin = CGPoint(x: margin, y: margin)
                        layout.drawBackground(forGlyphRange: range, at: origin)
                        layout.drawGlyphs(forGlyphRange: range, at: origin)
                        if footer {
                            let s = NSAttributedString(string: "\(n)", attributes: [
                                .font: NSFont.systemFont(ofSize: 9), .foregroundColor: NSColor.gray])
                            s.draw(at: CGPoint(x: pageSize.width / 2 - s.size().width / 2, y: pageSize.height - margin / 2))
                        }
                        NSGraphicsContext.current = prev
                    }
                }
            }
            writer.close()
        }
    }

    static func plain(_ text: String, size: CGFloat = 11, font: NSFont? = nil) -> NSAttributedString {
        let para = NSMutableParagraphStyle()
        para.lineSpacing = size * 0.25
        return NSAttributedString(string: text, attributes: [
            .font: font ?? NSFont.systemFont(ofSize: size), .foregroundColor: NSColor.black, .paragraphStyle: para])
    }
}

/// Renders web content (a page on the internet, an HTML file or text) to PDF with WebKit.
enum WebRender {
    static func pdf(url: URL? = nil, html: String? = nil, base: URL? = nil, width: CGFloat = 800,
                    pageSize: CGSize, margin: CGFloat, to out: URL, timeout: TimeInterval = 45) throws {
        let data = try tallPDF(url: url, html: html, base: base, width: width, timeout: timeout)
        try paginate(data, pageSize: pageSize, margin: margin, to: out)
    }

    /// The whole page as one tall PDF page.
    static func tallPDF(url: URL?, html: String?, base: URL?, width: CGFloat, timeout: TimeInterval) throws -> Data {
        let result = Box<Result<Data, Error>?>(nil)
        let loader = Main.run { WebLoader(width: width) }
        Main.run {
            loader.onDone = { r in result.value = r }
            if let html { loader.web.loadHTMLString(html, baseURL: base) }
            else if let url {
                if url.isFileURL { loader.web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent()) }
                else { loader.web.load(URLRequest(url: url)) }
            }
        }
        if !Main.wait(timeout: timeout, until: { result.value != nil }) {
            Main.run { loader.web.stopLoading() }
            throw PDFOpError.message("The page took too long to load.")
        }
        switch result.value! {
        case .success(let d): return d
        case .failure(let e): throw e
        }
    }

    /// Cuts a tall page into printed pages of `pageSize`, scaled to the content width.
    static func paginate(_ data: Data, pageSize: CGSize, margin: CGFloat, to out: URL) throws {
        guard let doc = PDFDocument(data: data), let page = doc.page(at: 0) else { throw PDFOpError.noPages }
        let src = page.bounds(for: .mediaBox)
        let content = CGSize(width: pageSize.width - margin * 2, height: pageSize.height - margin * 2)
        let scale = content.width / max(src.width, 1)
        let sliceH = content.height / scale
        let count = max(1, Int(ceil(src.height / sliceH)))
        let writer = try PDFWriter(out)
        for i in 0..<count {
            writer.page(pageSize) { ctx in
                ctx.clip(to: CGRect(x: margin, y: margin, width: content.width, height: content.height))
                // slice i covers src y from top: top = src.maxY - i*sliceH
                let top = src.maxY - CGFloat(i) * sliceH
                ctx.translateBy(x: margin, y: margin + content.height)
                ctx.scaleBy(x: scale, y: scale)
                ctx.translateBy(x: -src.minX, y: -top)
                page.draw(with: .mediaBox, to: ctx)
            }
        }
        writer.close()
    }
}

final class WebLoader: NSObject, WKNavigationDelegate {
    let web: WKWebView
    let window: NSWindow
    var onDone: ((Result<Data, Error>) -> Void)?

    init(width: CGFloat) {
        let config = WKWebViewConfiguration()
        web = WKWebView(frame: CGRect(x: 0, y: 0, width: width, height: 1000), configuration: config)
        window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: width, height: 1000),
                          styleMask: [.borderless], backing: .buffered, defer: true)
        window.contentView = web
        super.init()
        web.navigationDelegate = self
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // Give scripts and late images a moment, then print the full height.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            webView.evaluateJavaScript("Math.max(document.body ? document.body.scrollHeight : 0, document.documentElement.scrollHeight)") { h, _ in
                let height = max(200, (h as? CGFloat) ?? 1000)
                let cfg = WKPDFConfiguration()
                cfg.rect = CGRect(x: 0, y: 0, width: webView.frame.width, height: min(height, 200_000))
                webView.createPDF(configuration: cfg) { r in
                    self.onDone?(r)
                    self.onDone = nil
                }
            }
        }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        onDone?(.failure(error)); onDone = nil
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        onDone?(.failure(PDFOpError.message("Couldn't open the page: \(error.localizedDescription)"))); onDone = nil
    }
}
