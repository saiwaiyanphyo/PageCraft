import AppKit
import Combine
import PDFKit
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

enum LiveState: Equatable {
    case idle
    case working
    case ready
    /// Something is missing before a preview can be made (the tool's own message).
    case needs(String)
    case failed(String)
    /// Too many or too large files to preview automatically; press the button instead.
    case tooBig
    /// Tools that print, go online or take long only show their result after the button.
    case manual
}

// MARK: - Making the live preview

extension Tool {
    /// Tools whose result is made again in a private folder whenever files or options change.
    var livePreviewable: Bool {
        if accepts == .none || opensOrganizer || spec?.screen != nil { return false }
        return ![.printPDF, .printMenu, .webToPDF, .ocr].contains(self)
    }
}

extension ToolSession {
    /// Everything that changes the result: tool, files, every option.
    func currentSignature() -> String {
        let job = Job(session: self, folder: URL(fileURLWithPath: "/"))
        let files = self.files.map(\.url.path).joined(separator: "|")
        let vals = values.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ";")
        return "\(tool.rawValue)#\(files)#\(vals)#\(signature.map { "\(ObjectIdentifier($0))" } ?? "")#\(job.optionText)"
    }

    /// The saved result, when it still matches the files and options on screen.
    var savedOutputsAreCurrent: Bool { !outputs.isEmpty && savedSignature == currentSignature() }

    func maybeLivePreview() {
        guard tool.accepts != .none, !isWorking else { return }
        if files.isEmpty {
            liveOutputs = []; liveReport = nil; liveState = .idle; liveSignature = ""
            return
        }
        guard tool.livePreviewable else { liveState = .manual; return }
        let sig = currentSignature()
        guard sig != liveSignature else { return }
        liveSignature = sig
        if savedOutputsAreCurrent { liveState = .ready; return }
        let total = files.reduce(Int64(0)) { $0 + $1.size }
        if files.count > 8 || total > 40 * 1024 * 1024 { liveState = .tooBig; liveOutputs = []; return }
        if let spec = tool.spec {
            if let problem = featureProblem(spec) { liveState = .needs(problem); liveOutputs = []; liveReport = nil; return }
        } else if let problem = validate() {
            liveState = .needs(problem); liveOutputs = []; liveReport = nil; return
        }
        liveGeneration += 1
        let gen = liveGeneration
        let dir = Temp.dir("live-\(tool.rawValue)")
        liveState = .working
        let tool = self.tool
        let job = Job(session: self, folder: dir)
        let ctx = FeatureContext(tool: tool, files: files.map(\.url), folder: dir, values: values, signature: signature)
        DispatchQueue.global(qos: .userInitiated).async {
            var outs: [URL] = []
            var failure: String?
            do {
                if let run = tool.spec?.run { outs = try run(ctx) } else { outs = try job.perform { _ in } }
            } catch { failure = error.localizedDescription }
            DispatchQueue.main.async {
                guard gen == self.liveGeneration else { try? FileManager.default.removeItem(at: dir); return }
                if let old = self.liveFolder, old != dir { try? FileManager.default.removeItem(at: old) }
                self.liveFolder = dir
                self.liveOutputs = outs
                self.liveReport = ctx.report
                self.liveState = failure.map { .failed($0) } ?? .ready
            }
        }
    }
}

extension Job {
    /// The legacy tools' options as text, so a change in any of them is noticed.
    var optionText: String {
        "\(mergeName)|\(splitMode)|\(splitEvery)|\(splitRanges)|\(pageRanges)|\(rotateAngle)|\(rotateRanges)|\(compressLevel)|" +
        "\(imagePageSize)|\(imageMargin)|\(imagesCombine)|\(imageFormat)|\(imageDPI)|\(password.count)|\(password.hashValue)|" +
        "\(allowPrinting)|\(allowCopying)|\(watermarkText)|\(watermarkSize)|\(watermarkOpacity)|\(watermarkDiagonal)|" +
        "\(watermarkColor)|\(numberFormat)|\(numberPosition)|\(numberStart)|\(numberSize)|\(metaTitle)|\(metaAuthor)|" +
        "\(metaSubject)|\(metaKeywords)"
    }
}

// MARK: - Showing any file

/// Loads a picture of a file: PDF pages, the picture itself, its text, or Quick Look's thumbnail.
final class FilePreviewModel: ObservableObject {
    enum Content { case loading, pages([NSImage], total: Int), image(NSImage), text(String), none(String) }
    @Published var content: Content = .loading
    private var loaded: URL?

    static let textTypes: Set<String> = ["txt", "text", "md", "markdown", "csv", "xml", "json", "log", "html", "htm"]

    static func pages(of pdf: URL) -> Content? {
        guard let doc = PDFDocument(url: pdf), doc.pageCount > 0 else { return nil }
        let pages: [NSImage] = (0..<min(doc.pageCount, 12)).compactMap { i in
            guard let p = doc.page(at: i) else { return nil }
            let s = PDFOps.displaySize(p)
            return p.thumbnail(of: CGSize(width: 900, height: 900 * s.height / max(s.width, 1)), for: .cropBox)
        }
        return .pages(pages, total: doc.pageCount)
    }

    func load(_ url: URL) {
        guard loaded != url else { return }
        loaded = url
        content = .loading
        let ext = url.pathExtension.lowercased()
        DispatchQueue.global(qos: .userInitiated).async {
            var result: Content = .none("No preview for this file.")
            if ext == "pdf" {
                if let doc = PDFDocument(url: url) {
                    _ = doc
                    if doc.isLocked {
                        result = .none("This PDF is password protected, so its pages can't be shown.")
                    } else {
                        let pages: [NSImage] = (0..<min(doc.pageCount, 12)).compactMap { i in
                            guard let p = doc.page(at: i) else { return nil }
                            let s = PDFOps.displaySize(p)
                            return p.thumbnail(of: CGSize(width: 900, height: 900 * s.height / max(s.width, 1)), for: .cropBox)
                        }
                        result = pages.isEmpty ? .none("This PDF has no pages.") : .pages(pages, total: doc.pageCount)
                    }
                }
            } else if Self.textTypes.contains(ext), let text = try? String(contentsOf: url, encoding: .utf8) {
                result = .text(String(text.prefix(40_000)))
            } else if let type = UTType(filenameExtension: ext), type.conforms(to: .image),
                      let img = NSImage(contentsOf: url), img.isValid {
                result = .image(img)
            }
            // Documents, sheets and e-books: lay them out as PDF pages with pagecraft's own converters.
            if case .none = result, ["doc", "docx", "odt", "rtf", "rtfd", "xlsx", "ods", "epub", "eml"].contains(ext) {
                let tmp = Temp.dir("preview").appendingPathComponent("p.pdf")
                if (try? ConvertTo.toPDF(url, out: tmp, paper: "A4")) != nil { result = Self.pages(of: tmp) ?? result }
                try? FileManager.default.removeItem(at: tmp.deletingLastPathComponent())
            }
            // Slides made by pagecraft hold one picture per slide.
            if case .none = result, ["pptx", "odp"].contains(ext), let dir = try? Zip.unpack(url) {
                let media = dir.appendingPathComponent(ext == "pptx" ? "ppt/media" : "Pictures")
                let files = ((try? FileManager.default.contentsOfDirectory(at: media, includingPropertiesForKeys: nil)) ?? [])
                    .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
                let imgs = files.prefix(12).compactMap { NSImage(contentsOf: $0) }
                if !imgs.isEmpty { result = .pages(imgs, total: files.count) }
                try? FileManager.default.removeItem(at: dir)
            }
            if case .none = result, ext != "pdf" {
                let done = Box<NSImage?>(nil), finished = Box(false)
                let req = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 1000, height: 1300),
                                                       scale: 2, representationTypes: .thumbnail)
                QLThumbnailGenerator.shared.generateBestRepresentation(for: req) { rep, _ in
                    done.value = rep?.nsImage; finished.value = true
                }
                let end = Date().addingTimeInterval(4)
                while !finished.value && Date() < end { Thread.sleep(forTimeInterval: 0.05) }
                if let img = done.value { result = .image(img) }
            }
            DispatchQueue.main.async { if self.loaded == url { self.content = result } }
        }
    }
}

struct FilePreview: View {
    let url: URL
    @StateObject private var model = FilePreviewModel()

    var body: some View {
        Group {
            switch model.content {
            case .loading:
                VStack { ProgressView().controlSize(.small) }.frame(maxWidth: .infinity, maxHeight: .infinity)
            case .pages(let pages, let total):
                GeometryReader { geo in
                    ScrollView {
                        VStack(spacing: 16) {
                            ForEach(Array(pages.enumerated()), id: \.offset) { i, img in
                                VStack(spacing: 6) {
                                    Image(nsImage: img).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                                        .frame(maxWidth: min(geo.size.width - 48, 760))
                                        .shadow(color: .black.opacity(0.3), radius: 5, y: 2)
                                    Text("Page \(i + 1)").font(.system(size: 11)).foregroundColor(Theme.faint)
                                }
                            }
                            if total > pages.count {
                                Text("+ \(total - pages.count) more pages").font(.system(size: 12)).foregroundColor(Theme.subtle)
                            }
                        }
                        .padding(24)
                        .frame(maxWidth: .infinity)
                    }
                }
            case .image(let img):
                Image(nsImage: img).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .text(let s):
                ScrollView {
                    Text(s).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(18)
                }
            case .none(let msg):
                Text(msg).font(.system(size: 13)).foregroundColor(Theme.subtle)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear { model.load(url) }
        .onChange(of: url) { model.load($0) }
    }
}

// MARK: - The preview area of a tool screen

final class PreviewChoice: ObservableObject {
    @Published var before = false
    @Published var index = 0
}

struct PreviewPanel: View {
    @ObservedObject var session: ToolSession
    @StateObject private var choice = PreviewChoice()

    var saved: Bool { session.savedOutputsAreCurrent }
    var results: [URL] { saved ? session.outputs : session.liveOutputs }
    var report: String? { saved ? session.report : (session.liveReport ?? session.report) }
    var shown: [URL] { choice.before ? session.files.map(\.url) : results }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Rectangle().fill(Theme.border).frame(height: 1)
            ZStack {
                content
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.canvas.opacity(0.6))
        }
        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.card.opacity(0.5)))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border))
        .onChange(of: results) { _ in choice.index = 0 }
    }

    var status: String {
        if choice.before { return "Your original" }
        if saved { return "Saved result" }
        switch session.liveState {
        case .working: return "Updating…"
        case .ready: return "Live preview · not saved yet"
        default: return ""
        }
    }

    var header: some View {
        HStack(spacing: 12) {
            Text("Preview").font(.system(size: 13, weight: .semibold))
            Picker("", selection: $choice.before) {
                Text("Before").tag(true)
                Text("After").tag(false)
            }
            .pickerStyle(.segmented).labelsHidden().frame(width: 140)
            if session.liveState == .working && !choice.before && !saved { ProgressView().controlSize(.small) }
            Text(status).font(.system(size: 12)).foregroundColor(Theme.subtle).lineLimit(1)
            Spacer()
            if shown.count > 1 {
                Button { choice.index = max(0, choice.index - 1) } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.plain).disabled(choice.index == 0)
                Text("\(min(choice.index, shown.count - 1) + 1) of \(shown.count)").font(.system(size: 12)).foregroundColor(Theme.subtle)
                Button { choice.index = min(shown.count - 1, choice.index + 1) } label: { Image(systemName: "chevron.right") }
                    .buttonStyle(.plain).disabled(choice.index >= shown.count - 1)
            }
            if let u = current {
                Text(u.lastPathComponent).font(.system(size: 12, weight: .medium)).lineLimit(1).truncationMode(.middle)
                    .frame(maxWidth: 220, alignment: .trailing)
                Text(SizeText.format(PDFOps.fileSize(u))).font(.system(size: 12)).foregroundColor(Theme.faint)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 46)
    }

    var current: URL? {
        guard !shown.isEmpty else { return nil }
        return shown[min(choice.index, shown.count - 1)]
    }

    @ViewBuilder var content: some View {
        if let u = current {
            VStack(spacing: 0) {
                FilePreview(url: u).id(u)
                if !choice.before, let r = report {
                    Rectangle().fill(Theme.border).frame(height: 1)
                    ScrollView { Text(r).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(14) }
                    .frame(maxHeight: 150)
                }
            }
        } else if !choice.before, let r = report {
            ReportPanel(text: r).padding(16)
        } else {
            VStack(spacing: 10) {
                switch session.liveState {
                case .working:
                    ProgressView().controlSize(.small)
                    Text("Making the preview…").font(.system(size: 13)).foregroundColor(Theme.subtle)
                case .needs(let msg):
                    Image(systemName: "slider.horizontal.3").font(.system(size: 20)).foregroundColor(Theme.faint)
                    Text(msg).font(.system(size: 13)).foregroundColor(Theme.subtle).multilineTextAlignment(.center)
                case .failed(let msg):
                    Image(systemName: "exclamationmark.triangle").font(.system(size: 20)).foregroundColor(.orange)
                    Text(msg).font(.system(size: 13)).foregroundColor(Theme.subtle).multilineTextAlignment(.center)
                case .tooBig:
                    Image(systemName: "eye.slash").font(.system(size: 20)).foregroundColor(Theme.faint)
                    Text("These files are large, so there's no automatic preview.\nPress “\(session.tool.actionTitle)” to see the result here.")
                        .font(.system(size: 13)).foregroundColor(Theme.subtle).multilineTextAlignment(.center)
                case .manual:
                    Image(systemName: "eye").font(.system(size: 20)).foregroundColor(Theme.faint)
                    Text("Press “\(session.tool.actionTitle)” to see the result here.")
                        .font(.system(size: 13)).foregroundColor(Theme.subtle)
                default:
                    Text("Nothing to show yet.").font(.system(size: 13)).foregroundColor(Theme.subtle)
                }
            }
            .padding(30)
        }
    }
}
