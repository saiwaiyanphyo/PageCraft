import AppKit
import AVFoundation
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Options for tools described by a FeatureSpec

struct GenericOptions: View {
    @ObservedObject var session: ToolSession

    func binding(_ key: String) -> Binding<String> {
        Binding(get: { session.values[key] ?? "" }, set: { session.values[key] = $0 })
    }

    func visible(_ o: OptionSpec) -> Bool {
        guard let w = o.when else { return true }
        return w.values.contains(session.values[w.key] ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array((session.tool.spec?.options ?? []).enumerated()), id: \.offset) { _, o in
                if visible(o) { row(o) }
            }
        }
    }

    @ViewBuilder func row(_ o: OptionSpec) -> some View {
        switch o.kind {
        case .info:
            let parts = (o.hint ?? "").split(separator: "|", maxSplits: 1).map(String.init)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 7) {
                    Image(systemName: "info.circle").font(.system(size: 11.5)).foregroundColor(Theme.subtle)
                    if parts.count == 2 {
                        Text(parts[0]).font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.text)
                    } else {
                        Text(parts.first ?? "").font(.system(size: 11.5)).foregroundColor(Theme.subtle)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if parts.count == 2 {
                    Text(parts[1]).font(.system(size: 11.5)).foregroundColor(Theme.subtle)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.raised.opacity(0.55)))
        case .toggle:
            VStack(alignment: .leading, spacing: 4) {
                Toggle(o.label, isOn: Binding(get: { session.values[o.key] == "1" }, set: { session.values[o.key] = $0 ? "1" : "0" }))
                    .font(.system(size: 12))
                if let h = o.hint { Hint(h) }
            }
        default:
            OptionGroup(title: o.label) {
                control(o)
                if let h = o.hint { Hint(h) }
            }
        }
    }

    @ViewBuilder func control(_ o: OptionSpec) -> some View {
        switch o.kind {
        case .text(let placeholder):
            TextField(placeholder, text: binding(o.key)).textFieldStyle(.roundedBorder)
        case .secure:
            SecureField("", text: binding(o.key)).textFieldStyle(.roundedBorder)
        case .area(let height):
            TextEditor(text: binding(o.key))
                .font(.system(size: 12))
                .frame(height: height)
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(Theme.border))
        case .number(let min, let max, let step, let unit):
            let value = Binding<Double>(get: { Num.parse(session.values[o.key] ?? "") ?? min },
                                        set: { session.values[o.key] = Num.text(($0 / step).rounded() * step) })
            HStack {
                TextField("", value: value, format: .number).textFieldStyle(.roundedBorder).frame(width: 80)
                Stepper("", value: value, in: min...max, step: step).labelsHidden()
                Text(unit).font(.system(size: 12)).foregroundColor(Theme.subtle)
                Spacer()
            }
        case .choice(let choices):
            Picker("", selection: binding(o.key)) {
                ForEach(choices, id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden()
            .frame(maxWidth: .infinity)
        case .signature:
            SignaturePad(session: session)
        case .toggle, .info:
            EmptyView()
        }
    }
}

/// A box to draw a signature with the mouse or trackpad.
struct SignaturePad: View {
    @ObservedObject var session: ToolSession
    @StateObject private var model = SignatureModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 8).fill(Color.white)
                RoundedRectangle(cornerRadius: 8).stroke(Theme.border)
                Path { p in
                    for stroke in model.strokes + [model.current] where stroke.count > 1 {
                        p.move(to: stroke[0]); for pt in stroke.dropFirst() { p.addLine(to: pt) }
                    }
                }
                .stroke(Color(red: 0.08, green: 0.2, blue: 0.6), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                if model.strokes.isEmpty && model.current.isEmpty {
                    Text("Sign here").font(.system(size: 13)).foregroundColor(.gray)
                }
            }
            .frame(height: 110)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { model.current.append($0.location) }
                .onEnded { _ in
                    model.strokes.append(model.current); model.current = []
                    session.signature = model.image(size: CGSize(width: 288, height: 110))
                })
            Button("Clear") { model.strokes = []; model.current = []; session.signature = nil }
                .buttonStyle(.link).font(.system(size: 11))
        }
    }
}

final class SignatureModel: ObservableObject {
    @Published var strokes: [[CGPoint]] = []
    @Published var current: [CGPoint] = []

    /// The drawing as a vector picture, cropped to the ink.
    func image(size: CGSize) -> NSImage? {
        let pts = strokes.flatMap { $0 }
        guard pts.count > 1 else { return nil }
        let minX = pts.map(\.x).min()! - 4, maxX = pts.map(\.x).max()! + 4
        let minY = pts.map(\.y).min()! - 4, maxY = pts.map(\.y).max()! + 4
        let box = CGRect(x: minX, y: minY, width: max(8, maxX - minX), height: max(8, maxY - minY))
        let strokes = self.strokes
        return NSImage(size: box.size, flipped: true) { _ in
            let path = NSBezierPath()
            for s in strokes where s.count > 1 {
                path.move(to: CGPoint(x: s[0].x - box.minX, y: s[0].y - box.minY))
                for p in s.dropFirst() { path.line(to: CGPoint(x: p.x - box.minX, y: p.y - box.minY)) }
            }
            path.lineWidth = 2.2; path.lineCapStyle = .round; path.lineJoinStyle = .round
            NSColor(srgbRed: 0.08, green: 0.2, blue: 0.6, alpha: 1).setStroke()
            path.stroke()
            return true
        }
    }
}

// MARK: - Results

struct ReportPanel: View {
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Result").font(.system(size: 13, weight: .semibold))
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                } label: { Label("Copy", systemImage: "doc.on.doc") }
                .buttonStyle(SecondaryButtonStyle())
            }
            ScrollView {
                Text(text).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(12)
            }
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border))
        }
    }
}

struct PDFPreview: NSViewRepresentable {
    let url: URL
    func makeNSView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.backgroundColor = .clear
        return v
    }
    func updateNSView(_ v: PDFView, context: Context) {
        if v.document?.documentURL != url { v.document = PDFDocument(url: url) }
    }
}

/// The pages of a PDF drawn as pictures, one under the other.
struct PagesPreview: View {
    let url: URL
    var pages: [NSImage] {
        guard let doc = PDFDocument(url: url) else { return [] }
        return (0..<min(doc.pageCount, 12)).compactMap { i in
            guard let p = doc.page(at: i) else { return nil }
            let s = PDFOps.displaySize(p)
            return p.thumbnail(of: CGSize(width: 900, height: 900 * s.height / max(s.width, 1)), for: .cropBox)
        }
    }
    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 14) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { _, img in
                        Image(nsImage: img).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                            .frame(maxWidth: max(100, geo.size.width - 40))
                            .shadow(color: .black.opacity(0.18), radius: 4, y: 1)
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity)
            }
        }
    }
}

/// The left side of tools that make something new: the result, or what to expect.
struct CreatedPanel: View {
    @ObservedObject var session: ToolSession

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(session.tool.spec?.livePreview == true ? "Preview" : "Result").font(.system(size: 13, weight: .semibold))
            if let url = session.previewURL, url.pathExtension.lowercased() == "pdf" {
                PagesPreview(url: url)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.border))
            } else if let url = session.previewURL, let img = NSImage(contentsOf: url) {
                Image(nsImage: img).resizable().interpolation(.none).aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card))
            } else if let r = session.report {
                ReportPanel(text: r)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.dash, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    VStack(spacing: 0) {
                        ToolIcon(tool: session.tool, size: 50).padding(.bottom, 14)
                        Text("Fill in the options on the right").font(.system(size: 15, weight: .semibold))
                        Text("then press “\(session.tool.actionTitle)”.").font(.system(size: 12.5)).foregroundColor(Theme.subtle).padding(.top, 4)
                    }
                }
            }
            if session.report != nil && session.previewURL != nil, let r = session.report {
                ReportPanel(text: r).frame(height: 120)
            }
        }
    }
}

// MARK: - Viewer, editor and form filler

final class EditorPDFView: PDFView {
    /// Called with a page point when the person clicks to place something.
    var placing: ((PDFPage, CGPoint) -> Void)?
    var added: Set<ObjectIdentifier> = []
    private var dragging: (PDFAnnotation, PDFPage, CGPoint)?

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        guard let page = page(for: p, nearest: true) else { super.mouseDown(with: event); return }
        let pt = convert(p, to: page)
        if let place = placing {
            placing = nil
            NSCursor.arrow.set()
            place(page, pt)
            return
        }
        if let a = page.annotation(at: pt), added.contains(ObjectIdentifier(a)) {
            dragging = (a, page, pt)
            return
        }
        super.mouseDown(with: event)
    }
    override func mouseDragged(with event: NSEvent) {
        guard let (a, page, last) = dragging else { super.mouseDragged(with: event); return }
        let pt = convert(convert(event.locationInWindow, from: nil), to: page)
        a.bounds = a.bounds.offsetBy(dx: pt.x - last.x, dy: pt.y - last.y)
        dragging = (a, page, pt)
    }
    override func mouseUp(with event: NSEvent) {
        if dragging != nil { dragging = nil; return }
        super.mouseUp(with: event)
    }
}

final class EditorModel: ObservableObject {
    let mode: EditorMode
    @Published var doc: PDFDocument?
    @Published var url: URL?
    @Published var message: String?
    @Published var search = ""
    @Published var colour: String = "Yellow"
    weak var view: EditorPDFView?
    var history: [(PDFAnnotation, PDFPage)] = []

    init(mode: EditorMode) { self.mode = mode }

    func open(_ u: URL) {
        var file = u
        if !PDFOps.isPDF(u) {
            let tmp = Temp.dir("view").appendingPathComponent(PDFOps.baseName(u) + ".pdf")
            do { try ConvertTo.toPDF(u, out: tmp) } catch { message = error.localizedDescription; return }
            file = tmp
        }
        guard let d = PDFDocument(url: file) else { message = "“\(u.lastPathComponent)” couldn't be opened."; return }
        if d.isLocked, !(askPassword().map { d.unlock(withPassword: $0) } ?? false) {
            message = "That password didn't open “\(u.lastPathComponent)”."; return
        }
        doc = d; url = u; message = nil; history = []
    }

    func askPassword() -> String? {
        let a = NSAlert()
        a.messageText = "This PDF has a password"
        let f = NSSecureTextField(frame: CGRect(x: 0, y: 0, width: 240, height: 24))
        a.accessoryView = f
        a.addButton(withTitle: "Open"); a.addButton(withTitle: "Cancel")
        return a.runModal() == .alertFirstButtonReturn ? f.stringValue : nil
    }

    func ask(_ title: String, _ initial: String = "") -> String? {
        let a = NSAlert()
        a.messageText = title
        let f = NSTextField(frame: CGRect(x: 0, y: 0, width: 300, height: 60))
        f.stringValue = initial
        a.accessoryView = f
        a.addButton(withTitle: "OK"); a.addButton(withTitle: "Cancel")
        a.window.initialFirstResponder = f
        return a.runModal() == .alertFirstButtonReturn ? f.stringValue : nil
    }

    var nsColour: NSColor {
        switch colour {
        case "Green": return NSColor.systemGreen
        case "Blue": return NSColor.systemBlue
        case "Pink": return NSColor.systemPink
        case "Red": return NSColor.systemRed
        default: return NSColor.systemYellow
        }
    }

    func remember(_ a: PDFAnnotation, _ p: PDFPage) {
        p.addAnnotation(a); history.append((a, p)); view?.added.insert(ObjectIdentifier(a))
    }

    func mark(_ type: PDFAnnotationSubtype) {
        guard let sel = view?.currentSelection, !(sel.string ?? "").isEmpty else {
            message = "Select some text on the page first, then press the button."; return
        }
        for line in sel.selectionsByLine() {
            for page in line.pages {
                let a = PDFAnnotation(bounds: line.bounds(for: page), forType: type, withProperties: nil)
                a.color = type == .highlight ? nsColour.withAlphaComponent(0.5) : (colour == "Yellow" ? .systemRed : nsColour)
                remember(a, page)
            }
        }
        view?.clearSelection(); message = nil
    }

    func place(_ hint: String, _ make: @escaping (PDFPage, CGPoint) -> PDFAnnotation?) {
        message = hint
        NSCursor.crosshair.set()
        view?.placing = { [weak self] page, pt in
            guard let self else { return }
            if let a = make(page, pt) { self.remember(a, page) }
            self.message = "Drag what you added to move it. Press Save when you're done."
        }
    }

    func addNote() {
        place("Click on the page where the note should go.") { [weak self] page, pt in
            guard let text = self?.ask("Note text") , !text.isEmpty else { return nil }
            let a = PDFAnnotation(bounds: CGRect(x: pt.x - 10, y: pt.y - 10, width: 20, height: 20), forType: .text, withProperties: nil)
            a.contents = text; a.color = self?.nsColour ?? .systemYellow; a.iconType = .comment
            return a
        }
    }

    func addText() {
        place("Click where the text should start.") { [weak self] page, pt in
            guard let text = self?.ask("Text to add"), !text.isEmpty else { return nil }
            let font = NSFont.systemFont(ofSize: 13)
            let size = (text as NSString).boundingRect(with: CGSize(width: 400, height: 1000), options: .usesLineFragmentOrigin,
                                                       attributes: [.font: font]).size
            let a = PDFAnnotation(bounds: CGRect(x: pt.x, y: pt.y - size.height - 6, width: size.width + 12, height: size.height + 8),
                                  forType: .freeText, withProperties: nil)
            a.contents = text; a.font = font; a.fontColor = .black; a.color = .clear
            let b = PDFBorder(); b.lineWidth = 0; a.border = b
            return a
        }
    }

    func addShape(_ type: PDFAnnotationSubtype) {
        place("Click where the shape should go.") { [weak self] page, pt in
            let a = PDFAnnotation(bounds: CGRect(x: pt.x - 60, y: pt.y - 30, width: 120, height: 60), forType: type, withProperties: nil)
            a.color = self?.colour == "Yellow" ? .systemRed : (self?.nsColour ?? .systemRed)
            let b = PDFBorder(); b.lineWidth = 2; a.border = b
            return a
        }
    }

    func whiteOut() {
        if let sel = view?.currentSelection, !(sel.string ?? "").isEmpty {
            for line in sel.selectionsByLine() { for page in line.pages {
                let a = PDFAnnotation(bounds: line.bounds(for: page).insetBy(dx: -1, dy: -1), forType: .square, withProperties: nil)
                a.color = .white; a.interiorColor = .white
                remember(a, page)
            } }
            view?.clearSelection(); return
        }
        place("Click on what to cover with white (or select text first).") { page, pt in
            let a = PDFAnnotation(bounds: CGRect(x: pt.x - 50, y: pt.y - 10, width: 100, height: 20), forType: .square, withProperties: nil)
            a.color = .white; a.interiorColor = .white
            return a
        }
    }

    func undo() {
        guard let (a, p) = history.popLast() else { return }
        p.removeAnnotation(a)
    }

    func save() {
        guard let doc, let url else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = PDFOps.baseName(url) + (mode == .fill ? " - filled" : " - edited") + ".pdf"
        panel.directoryURL = url.deletingLastPathComponent()
        guard panel.runModal() == .OK, let dest = panel.url else { return }
        message = doc.write(to: dest) ? "Saved “\(dest.lastPathComponent)”." : "Couldn't save the PDF."
    }

    func find() {
        guard let doc, !search.isEmpty else { view?.highlightedSelections = nil; return }
        let found = doc.findString(search, withOptions: .caseInsensitive)
        found.forEach { $0.color = .systemYellow }
        view?.highlightedSelections = found
        if let first = found.first { view?.go(to: first) }
        message = found.isEmpty ? "“\(search)” wasn't found." : "Found \(found.count) time\(found.count == 1 ? "" : "s")."
    }

    func copyAll() {
        guard let doc else { return }
        let text = (0..<doc.pageCount).compactMap { doc.page(at: $0)?.string }.joined(separator: "\n\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        message = text.isEmpty ? "This PDF has no text to copy (scanned? try PDF OCR)." : "Copied all the text (\(text.count) characters)."
    }

    func printDoc() {
        guard let doc else { return }
        doc.printOperation(for: NSPrintInfo.shared, scalingMode: .pageScaleToFit, autoRotate: true)?.run()
    }
}

struct EditorPDFRep: NSViewRepresentable {
    @ObservedObject var model: EditorModel
    func makeNSView(context: Context) -> EditorPDFView {
        let v = EditorPDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.backgroundColor = NSColor.windowBackgroundColor
        model.view = v
        return v
    }
    func updateNSView(_ v: EditorPDFView, context: Context) {
        if v.document !== model.doc { v.document = model.doc }
        model.view = v
    }
}

struct ThumbnailRep: NSViewRepresentable {
    @ObservedObject var model: EditorModel
    func makeNSView(context: Context) -> PDFThumbnailView {
        let t = PDFThumbnailView()
        t.thumbnailSize = CGSize(width: 90, height: 120)
        t.backgroundColor = .clear
        return t
    }
    func updateNSView(_ t: PDFThumbnailView, context: Context) {
        if t.pdfView !== model.view { t.pdfView = model.view }
    }
}

struct EditorScreen: View {
    @EnvironmentObject var state: AppState
    let tool: Tool
    @StateObject var model: EditorModel
    @StateObject private var targetedFlag = Flag()

    init(tool: Tool, mode: EditorMode) {
        self.tool = tool
        _model = StateObject(wrappedValue: EditorModel(mode: mode))
    }

    var types: [UTType] {
        if case .files(let exts) = tool.accepts { return exts.compactMap { UTType(filenameExtension: $0) } }
        return [.pdf]
    }

    var body: some View {
        VStack(spacing: 0) {
            ToolHeader(title: tool.title, subtitle: model.url?.lastPathComponent ?? tool.subtitle) {
                Button { if let u = FilePicker.pick(types: types, multiple: false).first { model.open(u) } } label: {
                    Label("Open…", systemImage: "folder")
                }.buttonStyle(SecondaryButtonStyle())
            }
            if model.doc != nil { toolbar; Rectangle().fill(Theme.border).frame(height: 1) }
            if model.doc == nil {
                drop.padding(26)
            } else {
                HStack(spacing: 0) {
                    ThumbnailRep(model: model).frame(width: 130)
                    Rectangle().fill(Theme.border).frame(width: 1)
                    EditorPDFRep(model: model)
                }
            }
            if let m = model.message {
                HStack {
                    Image(systemName: "info.circle").foregroundColor(tool.color)
                    Text(m).font(.system(size: 12))
                    Spacer()
                }
                .padding(.horizontal, 20).padding(.vertical, 9)
                .background(Theme.panel)
                .overlay(Rectangle().fill(Theme.border).frame(height: 1), alignment: .top)
            }
        }
        .onDrop(of: [UTType.fileURL], isTargeted: $targetedFlag.on) { providers in
            FileDrop.load(providers) { urls in if let u = urls.first { model.open(u) } }
            return true
        }
        .onAppear {
            if let u = state.pendingFile { state.pendingFile = nil; model.open(u) }
        }
    }

    /// What this screen can do, shown under the button (reference picture-15).
    var features: [(String, String)] {
        switch model.mode {
        case .edit: return [("textformat", "Add text"), ("square", "Shapes"), ("eraser", "Cover up")]
        case .annotate: return [("highlighter", "Highlight"), ("underline", "Underline"), ("note.text", "Notes")]
        case .fill: return [("character.cursor.ibeam", "Text fields"), ("checkmark.square", "Tick boxes"), ("list.bullet", "Lists")]
        case .reader: return [("magnifyingglass", "Search"), ("doc.richtext", "Other files as PDF"), ("printer", "Print")]
        case .copy: return [("text.cursor", "Select text"), ("doc.on.clipboard", "Copy all")]
        }
    }

    var drop: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10).fill(targetedFlag.on ? Theme.accent.opacity(0.06) : Color.clear)
            RoundedRectangle(cornerRadius: 10).strokeBorder(targetedFlag.on ? Theme.accent : Theme.dash,
                                                            style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            VStack(spacing: 0) {
                ToolIcon(tool: tool, size: 50).padding(.bottom, 14)
                Text(model.mode == .reader ? "Drop a PDF or another document here" : "Drop a PDF here")
                    .font(.system(size: 15, weight: .semibold))
                Text("or choose from your Mac").font(.system(size: 12.5)).foregroundColor(Theme.subtle).padding(.top, 4)
                Button("Choose a file…") { if let u = FilePicker.pick(types: types, multiple: false).first { model.open(u) } }
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.top, 18)
                HStack(spacing: 18) {
                    ForEach(features, id: \.1) { f in
                        HStack(spacing: 5) {
                            Image(systemName: f.0).font(.system(size: 11))
                            Text(f.1).font(.system(size: 12))
                        }
                        .foregroundColor(Theme.faint)
                    }
                }
                .padding(.top, 22)
                if let m = model.message { Text(m).font(.system(size: 12)).foregroundColor(.orange).padding(.top, 14) }
            }
        }
    }

    @ViewBuilder var toolbar: some View {
        HStack(spacing: 8) {
            switch model.mode {
            case .annotate, .edit:
                if model.mode == .edit {
                    Button { model.addText() } label: { Label("Text", systemImage: "character.textbox") }
                    Button { model.whiteOut() } label: { Label("White-out", systemImage: "rectangle.fill") }
                    Button { model.addShape(.square) } label: { Label("Box", systemImage: "rectangle") }
                    Button { model.addShape(.circle) } label: { Label("Circle", systemImage: "circle") }
                }
                Button { model.mark(.highlight) } label: { Label("Highlight", systemImage: "highlighter") }
                Button { model.mark(.underline) } label: { Label("Underline", systemImage: "underline") }
                Button { model.mark(.strikeOut) } label: { Label("Strike", systemImage: "strikethrough") }
                Button { model.addNote() } label: { Label("Note", systemImage: "note.text") }
                Picker("", selection: $model.colour) {
                    ForEach(["Yellow", "Green", "Blue", "Pink", "Red"], id: \.self) { Text($0).tag($0) }
                }.labelsHidden().frame(width: 90)
                Button { model.undo() } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
            case .fill:
                Text("Click into the form's fields and type. Tick boxes and lists work too.")
                    .font(.system(size: 12)).foregroundColor(Theme.subtle)
            case .reader, .copy:
                Image(systemName: "magnifyingglass").foregroundColor(Theme.subtle)
                TextField("Search in this PDF", text: $model.search).textFieldStyle(.roundedBorder).frame(width: 220)
                    .onSubmit { model.find() }
                if model.mode == .copy {
                    Button { model.copyAll() } label: { Label("Copy all text", systemImage: "doc.on.clipboard") }
                }
                Button { model.printDoc() } label: { Label("Print…", systemImage: "printer") }
            }
            Spacer()
            if model.mode != .reader && model.mode != .copy {
                Button { model.save() } label: { Text("Save…").frame(minWidth: 70) }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut("s", modifiers: [.command])
            }
        }
        .buttonStyle(SecondaryButtonStyle())
        .padding(.horizontal, 20).padding(.vertical, 9)
        .background(Theme.panel)
    }
}

// MARK: - Camera

final class CameraModel: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    @Published var shots: [CGImage] = []
    @Published var message: String? = "Starting the camera…"
    @Published var cameras: [AVCaptureDevice] = []
    @Published var cameraID: String = ""
    @Published var straighten = true
    private var input: AVCaptureDeviceInput?

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: configure()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { ok in
                DispatchQueue.main.async { ok ? self.configure() : (self.message = "pagecraft may not use the camera. Allow it in System Settings › Privacy & Security › Camera.") }
            }
        default:
            message = "pagecraft may not use the camera. Allow it in System Settings › Privacy & Security › Camera."
        }
    }

    func configure() {
        var types: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera]
        if #available(macOS 14.0, *) { types += [.external, .continuityCamera] } else { types.append(.externalUnknown) }
        cameras = AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: .unspecified).devices
        guard let device = cameras.first(where: { $0.uniqueID == cameraID }) ?? cameras.first else {
            message = "No camera was found. Connect one, or bring an iPhone close to use it as a camera."; return
        }
        cameraID = device.uniqueID
        session.beginConfiguration()
        session.sessionPreset = .photo
        if let input { session.removeInput(input) }
        if let i = try? AVCaptureDeviceInput(device: device), session.canAddInput(i) { session.addInput(i); input = i }
        if !session.outputs.contains(output), session.canAddOutput(output) { session.addOutput(output) }
        session.commitConfiguration()
        DispatchQueue.global().async { self.session.startRunning() }
        message = "Hold the paper flat in view, then press Take photo."
    }

    func stop() { DispatchQueue.global().async { self.session.stopRunning() } }

    func capture() {
        guard session.isRunning else { return }
        output.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard let img = photo.cgImageRepresentation() else { return }
        let fixed = straighten ? (Scan.straighten(img) ?? img) : img
        DispatchQueue.main.async {
            self.shots.append(fixed)
            self.message = "\(self.shots.count) page\(self.shots.count == 1 ? "" : "s") taken."
        }
    }

    func save() {
        guard !shots.isEmpty else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = "Scan.pdf"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let w = try PDFWriter(url)
            for img in shots {
                let natural = CGSize(width: CGFloat(img.width), height: CGFloat(img.height))
                let size = PaperSize.named("A4", landscape: natural.width > natural.height)
                let jpeg = Images.jpegImage(img, quality: 0.8) ?? img
                w.page(size) { ctx in
                    ctx.setFillColor(.white); ctx.fill(CGRect(origin: .zero, size: size))
                    Images.draw(jpeg, in: CGRect(origin: .zero, size: size).insetBy(dx: 12, dy: 12), ctx: ctx, fill: false)
                }
            }
            w.close()
            message = "Saved “\(url.lastPathComponent)”."
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch { message = error.localizedDescription }
    }
}

struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        v.wantsLayer = true
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspect
        layer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        v.layer = layer
        return v
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

struct CameraScreen: View {
    @EnvironmentObject var state: AppState
    let tool: Tool
    @StateObject private var model = CameraModel()

    var body: some View {
        VStack(spacing: 0) {
            ToolHeader(title: tool.title, subtitle: tool.subtitle, back: { model.stop() }) {
                if model.cameras.count > 1 {
                    Picker("", selection: $model.cameraID) {
                        ForEach(model.cameras, id: \.uniqueID) { Text($0.localizedName).tag($0.uniqueID) }
                    }.labelsHidden().frame(width: 200)
                    .onChange(of: model.cameraID) { _ in model.configure() }
                }
            }

            HStack(spacing: 18) {
                CameraPreview(session: model.session)
                    .background(Color.black)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 12) {
                    Toggle("Find and straighten the paper", isOn: $model.straighten).font(.system(size: 12))
                    Button { model.capture() } label: { Label("Take photo", systemImage: "camera.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(PrimaryButtonStyle())
                        .keyboardShortcut(" ", modifiers: [])
                    Text("Pages").font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.subtle)
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 80))], spacing: 8) {
                            ForEach(Array(model.shots.enumerated()), id: \.offset) { i, img in
                                ZStack(alignment: .topTrailing) {
                                    Image(decorative: img, scale: 1).resizable().aspectRatio(contentMode: .fit).frame(height: 100)
                                    Button { model.shots.remove(at: i) } label: { Image(systemName: "xmark.circle.fill") }
                                        .buttonStyle(.plain).foregroundColor(.white).shadow(radius: 2)
                                }
                            }
                        }
                    }
                    Button { model.save() } label: { Text("Save as PDF…").frame(maxWidth: .infinity) }
                        .buttonStyle(SecondaryButtonStyle()).disabled(model.shots.isEmpty)
                }
                .frame(width: 280)
            }
            .padding(20)
            if let m = model.message {
                HStack { Image(systemName: "info.circle").foregroundColor(tool.color); Text(m).font(.system(size: 12)); Spacer() }
                    .padding(.horizontal, 20).padding(.vertical, 9).background(Theme.card)
            }
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }
}
