import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Theme

enum Theme {
    /// A colour with one value for Light and one for Dark appearance (the original's `light-dark(a, b)`).
    static func lightDark(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: ns(light, dark))
    }
    static func ns(_ light: UInt32, _ dark: UInt32) -> NSColor {
        func c(_ hex: UInt32) -> NSColor {
            NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        return NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? c(dark) : c(light)
        }
    }

    // Measured from the reference pictures (dark) with a matching light version.
    static let canvas = lightDark(0xFAFAFA, 0x141414)
    static let sidebar = lightDark(0xF2F2F2, 0x171717)
    static let panel = lightDark(0xF5F5F5, 0x181818)
    static let card = lightDark(0xFFFFFF, 0x1B1B1B)
    static let raised = lightDark(0xE9E9E9, 0x262626)
    static let border = lightDark(0xE2E2E2, 0x2A2A2A)
    static let dash = lightDark(0xCFCFCF, 0x343434)
    static let text = lightDark(0x1E1E1E, 0xEDEDED)
    static let subtle = lightDark(0x6E6E6E, 0x8E8E8E)
    static let faint = lightDark(0x9A9A9A, 0x6B6B6B)
    static let accent = lightDark(0x2F7E8E, 0x6CB6CA)
    static let onAccent = lightDark(0xFFFFFF, 0x0D2A31)
    static let online = Color(red: 0.24, green: 0.76, blue: 0.42)
    static var canvasGradient: Color { canvas }
    /// Hover and pressed tints that work on both backgrounds.
    static let tint = Color.primary
}

// MARK: - App state

final class AppState: ObservableObject {
    @Published var tool: Tool?
    @Published var category: ToolCategory = .all
    @Published var search = ""
    @Published var homeDropTarget = false
    /// A file for the viewer or editor to open when it appears.
    var pendingFile: URL?
    private var sessions: [Tool: ToolSession] = [:]
    let organizer = OrganizerModel()

    func session(_ tool: Tool) -> ToolSession {
        if let s = sessions[tool] { return s }
        let s = ToolSession(tool: tool)
        sessions[tool] = s
        return s
    }

    var visibleTools: [Tool] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        return Tool.allCases.filter { t in
            (category == .all || !q.isEmpty || t.categories.contains(category)) &&
                (q.isEmpty || t.title.lowercased().contains(q) || t.subtitle.lowercased().contains(q))
        }
    }

    /// Files opened from Finder, the Dock or the print menu go to the page organizer.
    func openFiles(_ urls: [URL]) {
        let usable = urls.filter { PDFOps.isPDF($0) || PDFOps.isImage($0) }
        guard !usable.isEmpty else { return }
        organizer.add(usable)
        tool = .organize
    }
}

// MARK: - Root

struct RootView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        HStack(spacing: 0) {
            Sidebar()
                .frame(width: 232)
            Rectangle().fill(Theme.border).frame(width: 1)
            ZStack {
                Theme.canvasGradient
                if let tool = state.tool {
                    if tool.opensOrganizer {
                        OrganizerView(model: state.organizer)
                    } else if case .editor(let mode)? = tool.spec?.screen {
                        EditorScreen(tool: tool, mode: mode).id(tool)
                    } else if case .camera? = tool.spec?.screen {
                        CameraScreen(tool: tool).id(tool)
                    } else {
                        ToolScreen(session: state.session(tool))
                            .id(tool)
                    }
                } else {
                    HomeView()
                }
            }
        }
        .foregroundColor(Theme.text)
        .frame(minWidth: 940, minHeight: 620)
    }
}

// MARK: - Sidebar

struct Sidebar: View {
    @EnvironmentObject var state: AppState
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                AppMark(size: 24)
                Text("pagecraft").font(.system(size: 15, weight: .semibold))
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 16)

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundColor(Theme.subtle)
                TextField("Find a tool", text: $state.search)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($searchFocused)
                    .onSubmit {
                        if let first = state.visibleTools.first { state.tool = first }
                    }
                if !state.search.isEmpty {
                    Button { state.search = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(Theme.subtle)
                    }.buttonStyle(.plain)
                } else {
                    Text("⌘K").font(.system(size: 11)).foregroundColor(Theme.faint)
                }
                Button("") { searchFocused = true }.keyboardShortcut("k", modifiers: [.command]).hidden().frame(width: 0)
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.border))
            .padding(.horizontal, 11)
            .padding(.bottom, 18)
            .onChange(of: state.search) { q in
                if !q.isEmpty { state.tool = nil }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SectionLabel("Tools")
                    ForEach(ToolCategory.allCases) { cat in
                        SidebarRow(symbol: cat.lineSymbol, title: cat.rawValue,
                                   count: cat == .all ? Tool.allCases.count : Tool.allCases.filter { $0.categories.contains(cat) }.count,
                                   selected: state.tool == nil && state.category == cat) {
                            state.category = cat
                            state.tool = nil
                        }
                    }

                    SectionLabel("Quick start").padding(.top, 20)
                    ForEach([Tool.merge, .compress, .editPDF, .convertToPDF], id: \.self) { t in
                        SidebarRow(symbol: t == .editPDF ? "textformat" : (t == .convertToPDF ? "arrow.right.doc.on.clipboard" : t.lineSymbol),
                                   title: t.title, count: nil, selected: state.tool == t) {
                            state.tool = t
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                Circle().fill(Theme.online).frame(width: 7, height: 7)
                Text("Offline · files stay on this Mac").font(.system(size: 11.5)).foregroundColor(Theme.faint)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.sidebar)
    }
}

struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10.5, weight: .medium))
            .tracking(0.7)
            .foregroundColor(Theme.faint)
            .padding(.horizontal, 20)
            .padding(.bottom, 6)
    }
}

struct SidebarRow: View {
    let symbol: String
    let title: String
    let count: Int?
    let selected: Bool
    var tint: Color? = nil
    let action: () -> Void
    @StateObject private var hoverFlag = Flag()
    private var hover: Bool { get { hoverFlag.on } nonmutating set { hoverFlag.on = newValue } }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .regular))
                    .foregroundColor(selected ? Theme.accent : Theme.subtle)
                    .frame(width: 18)
                Text(title).font(.system(size: 13)).foregroundColor(Theme.text)
                Spacer()
                if let c = count {
                    Text("\(c)").font(.system(size: 12)).foregroundColor(Theme.faint)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 7)
                .fill(selected ? Theme.raised : (hover ? Theme.raised.opacity(0.5) : Color.clear)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 11)
        .onHover { hover = $0 }
    }
}

// MARK: - Home

struct HomeView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                let searching = !state.search.isEmpty
                VStack(alignment: .leading, spacing: 8) {
                    Text(searching ? "Results for “\(state.search)”" : state.category.rawValue)
                        .font(.system(size: 30, weight: .bold))
                    Text(state.category == .all && !searching ? "Pick a tool, add your files, save the result. Nothing is uploaded."
                         : searching ? "\(state.visibleTools.count) tools match."
                         : state.category.intro(count: state.visibleTools.count))
                        .font(.system(size: 15))
                        .foregroundColor(Theme.subtle)
                }
                .padding(.bottom, 32)

                if state.category == .all && !searching {
                    HomeDropBanner().padding(.bottom, 34)
                    ForEach(ToolCategory.allCases.filter { $0 != .all }) { cat in
                        let tools = Tool.allCases.filter { $0.categories.first == cat }
                        if !tools.isEmpty {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(cat.rawValue).font(.system(size: 15, weight: .semibold))
                                Text("\(tools.count)").font(.system(size: 13)).foregroundColor(Theme.faint)
                            }
                            .padding(.bottom, 12)
                            ToolGrid(tools: tools, category: cat, twoLine: true)
                                .padding(.bottom, 40)
                        }
                    }
                } else if state.visibleTools.isEmpty {
                    Text("No tool matches that search.").foregroundColor(Theme.subtle).padding(.top, 8)
                } else {
                    ToolGrid(tools: state.visibleTools, category: state.category, twoLine: false)
                }
            }
            .padding(.leading, 64)
            .padding(.trailing, 64)
            .padding(.top, 52)
            .padding(.bottom, 40)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Three columns of tools separated by thin lines (reference pictures 1–12).
struct ToolGrid: View {
    @EnvironmentObject var state: AppState
    let tools: [Tool]
    let category: ToolCategory
    let twoLine: Bool

    var body: some View {
        let rows = stride(from: 0, to: tools.count, by: 3).map { Array(tools[$0..<min($0 + 3, tools.count)]) }
        VStack(spacing: 0) {
            Rectangle().fill(Theme.border).frame(height: 1)
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .center, spacing: 12) {
                    ForEach(0..<3, id: \.self) { i in
                        if i < row.count {
                            ToolRow(tool: row[i], category: category, twoLine: twoLine) { state.tool = row[i] }
                        } else {
                            Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                        }
                    }
                }
                Rectangle().fill(Theme.border).frame(height: 1)
            }
        }
    }
}

struct ToolRow: View {
    let tool: Tool
    let category: ToolCategory
    let twoLine: Bool
    let action: () -> Void
    @StateObject private var hoverFlag = Flag()
    private var hover: Bool { get { hoverFlag.on } nonmutating set { hoverFlag.on = newValue } }

    var body: some View {
        Button(action: action) {
            HStack(alignment: twoLine ? .top : .center, spacing: 14) {
                Image(systemName: tool.lineSymbol)
                    .font(.system(size: 15, weight: .regular))
                    .foregroundColor(hover ? Theme.accent : Theme.subtle)
                    .frame(width: 22)
                    .padding(.top, twoLine ? 1 : 0)
                if twoLine {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tool.title).font(.system(size: 15, weight: .medium)).foregroundColor(Theme.text).lineLimit(1)
                        Text(tool.listSubtitle).font(.system(size: 14)).foregroundColor(Theme.subtle).lineLimit(1)
                    }
                } else {
                    Text(tool.title).font(.system(size: 14, weight: .medium)).foregroundColor(Theme.text)
                        .lineLimit(1).fixedSize()
                    Text(tool.shortSubtitle(in: category)).font(.system(size: 13)).foregroundColor(Theme.subtle)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, twoLine ? 15 : 11)
            .frame(maxWidth: .infinity, minHeight: twoLine ? 72 : 44, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 6).fill(hover ? Theme.raised.opacity(0.45) : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

struct HomeDropBanner: View {
    @EnvironmentObject var state: AppState
    @StateObject private var targetedFlag = Flag()
    private var targeted: Bool { targetedFlag.on }

    var body: some View {
        HStack(spacing: 18) {
            Image(systemName: "arrow.down.to.line").font(.system(size: 18, weight: .regular)).foregroundColor(Theme.subtle)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text("Drop PDFs or pictures here").font(.system(size: 15, weight: .medium))
                Text("They open in the page organizer, where you can reorder, rotate, delete and save pages.")
                    .font(.system(size: 14)).foregroundColor(Theme.subtle)
            }
            Spacer()
            Button("Choose files…") {
                let urls = FilePicker.pick(types: [.pdf, .image], multiple: true)
                state.openFiles(urls)
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
        .background(RoundedRectangle(cornerRadius: 12).fill(targeted ? Theme.accent.opacity(0.07) : Theme.card.opacity(0.5)))
        .overlay(RoundedRectangle(cornerRadius: 12)
            .strokeBorder(targeted ? Theme.accent : Theme.dash, style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
        .onDrop(of: [UTType.fileURL], isTargeted: $targetedFlag.on) { providers in
            FileDrop.load(providers) { state.openFiles($0) }
            return true
        }
    }
}

/// A tool's line icon in a soft round badge (drop zones and headers).
struct ToolIcon: View {
    let tool: Tool
    var size: CGFloat = 42
    var body: some View {
        ZStack {
            Circle().fill(Theme.raised)
            Image(systemName: tool.lineSymbol)
                .font(.system(size: size * 0.40, weight: .regular))
                .foregroundColor(Theme.text)
        }
        .frame(width: size, height: size)
    }
}

struct ToolTile: View {
    let tool: Tool
    let action: () -> Void
    var body: some View { ToolRow(tool: tool, category: tool.categories.first ?? .all, twoLine: true, action: action) }
}

// MARK: - Buttons

/// The soft teal button of the reference; `dimmed` when it can't be used yet.
struct PrimaryButtonStyle: ButtonStyle {
    var color: Color? = nil
    var dimmed = false
    var wide = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(dimmed ? Theme.onAccent.opacity(0.75) : Theme.onAccent)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: wide ? .infinity : nil, minHeight: wide ? 24 : nil)
            .background(RoundedRectangle(cornerRadius: 7).fill(Theme.accent.opacity(dimmed ? 0.4 : (configuration.isPressed ? 0.8 : 1))))
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .medium))
            .foregroundColor(Theme.text)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7).fill(configuration.isPressed ? Theme.raised : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.border))
    }
}

/// A filled grey button ("Choose files…" in the drop area).
struct SoftButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(Theme.text)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 7).fill(Theme.raised.opacity(configuration.isPressed ? 0.7 : 1)))
    }
}

/// The thin header of every tool screen: back link, divider, title and description.
struct ToolHeader<Trailing: View>: View {
    @EnvironmentObject var state: AppState
    let title: String
    let subtitle: String
    var back: () -> Void = {}
    @ViewBuilder var trailing: Trailing

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 18) {
                Button { back(); state.tool = nil } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "chevron.left").font(.system(size: 11, weight: .medium))
                        Text("All tools").font(.system(size: 13))
                    }
                    .foregroundColor(Theme.subtle)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Rectangle().fill(Theme.border).frame(width: 1, height: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 15, weight: .semibold))
                    Text(subtitle).font(.system(size: 12)).foregroundColor(Theme.subtle).lineLimit(1)
                }
                Spacer()
                trailing
            }
            .padding(.horizontal, 28)
            .frame(height: 64)
            Rectangle().fill(Theme.border).frame(height: 1)
        }
    }
}

// MARK: - File helpers

enum FilePicker {
    static func pick(types: [UTType], multiple: Bool) -> [URL] {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = types
        panel.allowsMultipleSelection = multiple
        panel.canChooseDirectories = false
        return panel.runModal() == .OK ? panel.urls : []
    }

    static func folder() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Use this folder"
        return panel.runModal() == .OK ? panel.url : nil
    }

    static func save(name: String) -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = name
        panel.canCreateDirectories = true
        return panel.runModal() == .OK ? panel.url : nil
    }
}

enum FileDrop {
    static func load(_ providers: [NSItemProvider], done: @escaping ([URL]) -> Void) {
        let group = DispatchGroup()
        var urls: [(Int, URL)] = []
        let lock = NSLock()
        for (i, p) in providers.enumerated() {
            group.enter()
            p.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                var url: URL?
                if let d = item as? Data { url = URL(dataRepresentation: d, relativeTo: nil) }
                else if let u = item as? URL { url = u }
                if let u = url { lock.lock(); urls.append((i, u)); lock.unlock() }
                group.leave()
            }
        }
        group.notify(queue: .main) { done(urls.sorted { $0.0 < $1.0 }.map(\.1)) }
    }
}

// MARK: - Tool screen

struct ToolScreen: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var session: ToolSession

    var tool: Tool { session.tool }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ToolHeader(title: tool.title, subtitle: tool.subtitle) { EmptyView() }
            HStack(alignment: .top, spacing: 0) {
                Group {
                    if tool.accepts == .none {
                        CreatedPanel(session: session)
                    } else if session.files.isEmpty {
                        FileListPanel(session: session)
                    } else {
                        VStack(spacing: 16) {
                            FileListPanel(session: session)
                                .frame(height: min(196, 52 + CGFloat(session.files.count) * 50))
                            PreviewPanel(session: session)
                        }
                    }
                }
                .padding(26)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                Rectangle().fill(Theme.border).frame(width: 1)
                OptionsPanel(session: session)
                    .frame(width: 300)
            }
            ResultBar(session: session)
        }
        .onAppear { session.maybeLivePreview() }
        .onReceive(session.objectWillChange.debounce(for: .milliseconds(600), scheduler: RunLoop.main)) { _ in
            session.maybeLivePreview()
        }
    }
}

struct FileListPanel: View {
    @ObservedObject var session: ToolSession
    @StateObject private var targetedFlag = Flag()
    private var targeted: Bool { targetedFlag.on }

    var types: [UTType] {
        switch session.tool.accepts {
        case .pdf: return [.pdf]
        case .images: return [.image]
        case .both: return [.pdf, .image]
        case .files(let exts): return exts.compactMap { UTType(filenameExtension: $0) }
        case .none: return []
        }
    }

    var hint: String {
        switch session.tool.accepts {
        case .pdf: return "Drop PDF files here"
        case .images: return "Drop pictures here (JPEG, PNG, HEIC…)"
        case .both: return "Drop PDFs and pictures here"
        case .files(let exts):
            if exts.count > 6 { return "Drop documents or pictures here" }
            let shown = exts.prefix(4).map { $0.uppercased() }.joined(separator: " or ")
            return "Drop \(shown) files here"
        case .none: return ""
        }
    }

    /// Converters that take many formats show them under the button (reference picture-14).
    var manyFormats: Bool {
        if case .files(let exts) = session.tool.accepts { return exts.count > 6 }
        return false
    }
    var formatsLine: String { "JPG · PNG · HEIC · WEBP · DOCX · XLSX · PPTX · EPUB · HTML and more" }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !session.files.isEmpty {
            HStack {
                Text("Files").font(.system(size: 13, weight: .semibold))
                if !session.files.isEmpty {
                    Text("\(session.files.count)").font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(Capsule().fill(Theme.border))
                }
                Spacer()
                if !session.files.isEmpty {
                    Button("Clear") { session.files = []; session.outputs = []; session.status = nil }
                        .buttonStyle(SecondaryButtonStyle())
                }
                Button {
                    session.add(FilePicker.pick(types: types, multiple: true))
                } label: {
                    Label("Add files…", systemImage: "plus")
                }
                .buttonStyle(SecondaryButtonStyle())
            }
            }

            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(targeted ? Theme.accent.opacity(0.06) : Color.clear)
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(targeted ? Theme.accent : Theme.dash,
                                  style: StrokeStyle(lineWidth: 1, dash: session.files.isEmpty ? [5, 4] : []))
                if session.files.isEmpty {
                    VStack(spacing: 0) {
                        ZStack {
                            Circle().fill(Theme.raised)
                            Image(systemName: manyFormats ? "arrow.right.doc.on.clipboard" : "arrow.up.doc")
                                .font(.system(size: 19)).foregroundColor(Theme.text)
                        }
                        .frame(width: 50, height: 50)
                        .padding(.bottom, 14)
                        Text(hint).font(.system(size: 15, weight: .semibold))
                        Text(manyFormats ? "or choose from your Mac" : "Files stay on this Mac")
                            .font(.system(size: 12.5)).foregroundColor(Theme.subtle).padding(.top, 4)
                        Group {
                            if manyFormats {
                                Button("Choose files…") { session.add(FilePicker.pick(types: types, multiple: true)) }
                                    .buttonStyle(PrimaryButtonStyle())
                            } else {
                                Button("Choose files…") { session.add(FilePicker.pick(types: types, multiple: true)) }
                                    .buttonStyle(SoftButtonStyle())
                            }
                        }
                        .padding(.top, 18)
                        if manyFormats {
                            Text(formatsLine).font(.system(size: 11.5)).foregroundColor(Theme.faint).padding(.top, 22)
                        }
                    }
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(Array(session.files.enumerated()), id: \.element.id) { idx, file in
                                FileRow(session: session, file: file, index: idx)
                                if idx < session.files.count - 1 {
                                    Rectangle().fill(Theme.border.opacity(0.7)).frame(height: 1).padding(.leading, 52)
                                }
                            }
                        }
                        .padding(6)
                    }
                }
            }
            .onDrop(of: [UTType.fileURL], isTargeted: $targetedFlag.on) { providers in
                FileDrop.load(providers) { session.add($0) }
                return true
            }
            if session.tool == .merge && session.files.count > 1 {
                Text("Files are joined from top to bottom. Use the arrows to change the order.")
                    .font(.system(size: 11)).foregroundColor(Theme.subtle)
            }
        }
    }
}

struct FileRow: View {
    @ObservedObject var session: ToolSession
    let file: InputFile
    let index: Int
    @StateObject private var hoverFlag = Flag()
    private var hover: Bool { get { hoverFlag.on } nonmutating set { hoverFlag.on = newValue } }

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 6).fill(file.isImage ? Color.blue.opacity(0.1) : Theme.accent.opacity(0.1))
                Image(systemName: file.isImage ? "photo" : (file.isLocked ? "lock.doc" : "doc.text"))
                    .foregroundColor(file.isImage ? .blue : Theme.accent)
            }
            .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(file.name).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
                Text(file.detail).font(.system(size: 11)).foregroundColor(file.isLocked ? .orange : Theme.subtle)
            }
            Spacer()
            if session.tool == .merge || session.tool == .imagesToPDF {
                Button { session.move(file, by: -1) } label: { Image(systemName: "arrow.up") }
                    .buttonStyle(.plain).disabled(index == 0).opacity(index == 0 ? 0.3 : 1)
                    .help("Move up")
                Button { session.move(file, by: 1) } label: { Image(systemName: "arrow.down") }
                    .buttonStyle(.plain).disabled(index == session.files.count - 1)
                    .opacity(index == session.files.count - 1 ? 0.3 : 1)
                    .help("Move down")
            }
            Button { session.remove(file) } label: { Image(systemName: "xmark.circle.fill").foregroundColor(Theme.subtle) }
                .buttonStyle(.plain)
                .help("Remove from list")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 8).fill(hover ? Theme.tint.opacity(0.03) : Color.clear))
        .onHover { hover = $0 }
    }
}

// MARK: - Options

struct OptionGroup<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 12, weight: .medium)).foregroundColor(Theme.subtle)
            content
        }
    }
}

/// One choice of a short list, with a second line (Compress PDF's levels, reference picture-13).
struct ChoiceRow: View {
    let title: String
    let detail: String
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().stroke(selected ? Theme.text : Theme.faint, lineWidth: 1.2).frame(width: 16, height: 16)
                    if selected { Circle().fill(Theme.text).frame(width: 16, height: 16)
                        Circle().fill(Theme.panel).frame(width: 6, height: 6) }
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 13)).foregroundColor(Theme.text)
                    Text(detail).font(.system(size: 11.5)).foregroundColor(Theme.subtle)
                }
                Spacer()
            }
            .padding(.horizontal, 8).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 7).fill(selected ? Theme.raised : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct Hint: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: 11)).foregroundColor(Theme.subtle).fixedSize(horizontal: false, vertical: true)
    }
}

struct OptionsPanel: View {
    @ObservedObject var session: ToolSession

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    toolOptions
                    OptionGroup(title: "Save in") {
                        HStack(spacing: 8) {
                            Image(systemName: "folder").font(.system(size: 12)).foregroundColor(Theme.subtle)
                            Text(session.outputFolder == nil && session.files.isEmpty && session.tool.accepts != .none
                                 ? "Same folder as the files" : session.folderLabel)
                                .font(.system(size: 13)).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Button(session.outputFolder == nil ? "Change…" : "Change…") {
                                if let f = FilePicker.folder() { session.outputFolder = f }
                            }
                            .buttonStyle(.plain).font(.system(size: 13)).foregroundColor(Theme.accent)
                        }
                        if session.outputFolder != nil {
                            Button("Use the files' own folder") { session.outputFolder = nil }
                                .buttonStyle(.plain).font(.system(size: 11.5)).foregroundColor(Theme.subtle)
                        }
                    }
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 24)
            }
            Button {
                session.run()
            } label: {
                HStack {
                    if session.isWorking { ProgressView().controlSize(.small) }
                    Text(session.isWorking ? "Working…" : session.tool.actionTitle)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryButtonStyle(dimmed: session.files.isEmpty && session.tool.accepts != .none, wide: true))
            .disabled(session.isWorking)
            .keyboardShortcut(.return, modifiers: [.command])
            .padding(.horizontal, 22)
            .padding(.bottom, 22)
        }
        .background(Theme.panel)
        .onAppear { session.refreshPreview() }
        .onChange(of: session.values) { _ in
            NSObject.cancelPreviousPerformRequests(withTarget: session, selector: #selector(ToolSession.previewSoon), object: nil)
            session.perform(#selector(ToolSession.previewSoon), with: nil, afterDelay: 0.4)
        }
    }

    @ViewBuilder var toolOptions: some View {
        switch session.tool {
        case .merge:
            OptionGroup(title: "New file name") {
                HStack(spacing: 4) {
                    TextField("Merged", text: $session.mergeName).textFieldStyle(.plain).font(.system(size: 13))
                    Text(".pdf").font(.system(size: 12)).foregroundColor(Theme.faint)
                }
                .padding(.horizontal, 10).frame(height: 32)
                .background(RoundedRectangle(cornerRadius: 7).fill(Theme.canvas))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.border))
                Hint("Pictures become full pages")
            }
        case .split:
            OptionGroup(title: "How to split") {
                Picker("", selection: $session.splitMode) {
                    ForEach(SplitMode.allCases) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden().pickerStyle(.radioGroup)
                if session.splitMode == .everyN {
                    Stepper("Every \(session.splitEvery) pages", value: $session.splitEvery, in: 1...500)
                }
                if session.splitMode == .ranges {
                    TextField("1-3, 4-6", text: $session.splitRanges).textFieldStyle(.roundedBorder)
                    Hint("Each group separated by a comma becomes its own PDF.")
                }
            }
        case .extract, .remove:
            OptionGroup(title: session.tool == .extract ? "Pages to keep" : "Pages to remove") {
                TextField("1-3, 5, 8-", text: $session.pageRanges).textFieldStyle(.roundedBorder)
                Hint("Examples: 2  ·  1-3  ·  1, 4, 6-9  ·  10- (to the end)  ·  last")
            }
        case .rotate:
            OptionGroup(title: "Turn") {
                Picker("", selection: $session.rotateAngle) {
                    Text("¼ right (90°)").tag(90)
                    Text("Upside down (180°)").tag(180)
                    Text("¼ left (90°)").tag(270)
                }.labelsHidden().pickerStyle(.radioGroup)
            }
            OptionGroup(title: "Which pages") {
                TextField("All pages", text: $session.rotateRanges).textFieldStyle(.roundedBorder)
                Hint("Leave empty for every page, or type pages like 1, 3-4.")
            }
        case .compress:
            OptionGroup(title: "Level") {
                VStack(spacing: 2) {
                    ForEach(CompressLevel.allCases) { level in
                        ChoiceRow(title: level.shortTitle, detail: level.detail, selected: session.compressLevel == level) {
                            session.compressLevel = level
                        }
                    }
                }
                Hint(session.compressLevel.note)
            }
        case .imagesToPDF:
            OptionGroup(title: "Page size") {
                Picker("", selection: $session.imagePageSize) {
                    ForEach(ImagePageSize.allCases) { Text($0.rawValue).tag($0) }
                }.labelsHidden()
            }
            OptionGroup(title: "Margin: \(Int(session.imageMargin)) pt") {
                Slider(value: $session.imageMargin, in: 0...72, step: 4)
            }
            Toggle("Put all pictures in one PDF", isOn: $session.imagesCombine)
        case .pdfToImages:
            OptionGroup(title: "Picture type") {
                Picker("", selection: $session.imageFormat) {
                    ForEach(ImageFormat.allCases) { Text($0.rawValue).tag($0) }
                }.labelsHidden().pickerStyle(.segmented)
            }
            OptionGroup(title: "Sharpness") {
                Picker("", selection: $session.imageDPI) {
                    Text("Screen (72 dpi)").tag(72)
                    Text("Good (150 dpi)").tag(150)
                    Text("Print (300 dpi)").tag(300)
                }.labelsHidden()
            }
        case .extractText:
            Hint("Saves a .txt file next to each PDF. Scanned pages without real text come out empty.")
        case .protect:
            OptionGroup(title: "Password") {
                SecureField("Password", text: $session.password).textFieldStyle(.roundedBorder)
                SecureField("Type it again", text: $session.password2).textFieldStyle(.roundedBorder)
                if !session.password2.isEmpty && session.password != session.password2 {
                    Text("The passwords don't match").font(.system(size: 11)).foregroundColor(.red)
                }
            }
            OptionGroup(title: "Allow people to") {
                Toggle("Print it", isOn: $session.allowPrinting)
                Toggle("Copy text and pictures", isOn: $session.allowCopying)
            }
        case .unlock:
            OptionGroup(title: "Current password") {
                SecureField("Password", text: $session.password).textFieldStyle(.roundedBorder)
                Hint("Only unlock PDFs you own or have permission to change.")
            }
        case .watermark:
            OptionGroup(title: "Text") {
                TextField("CONFIDENTIAL", text: $session.watermarkText).textFieldStyle(.roundedBorder)
            }
            OptionGroup(title: "Colour") {
                Picker("", selection: $session.watermarkColor) {
                    ForEach(StampColor.allCases) { Text($0.rawValue).tag($0) }
                }.labelsHidden().pickerStyle(.segmented)
            }
            OptionGroup(title: "Size: \(Int(session.watermarkSize)) pt") {
                Slider(value: $session.watermarkSize, in: 18...140)
            }
            OptionGroup(title: "See-through: \(Int((1 - session.watermarkOpacity) * 100))%") {
                Slider(value: $session.watermarkOpacity, in: 0.05...1)
            }
            Toggle("Across the page (diagonal)", isOn: $session.watermarkDiagonal)
        case .pageNumbers:
            OptionGroup(title: "Style") {
                Picker("", selection: $session.numberFormat) {
                    ForEach(NumberFormat.allCases) { Text($0.rawValue).tag($0) }
                }.labelsHidden()
            }
            OptionGroup(title: "Position") {
                Picker("", selection: $session.numberPosition) {
                    ForEach(NumberPosition.allCases) { Text($0.rawValue).tag($0) }
                }.labelsHidden()
            }
            Stepper("Start at \(session.numberStart)", value: $session.numberStart, in: 0...9999)
            OptionGroup(title: "Size: \(Int(session.numberSize)) pt") {
                Slider(value: $session.numberSize, in: 7...24, step: 1)
            }
        case .metadata:
            OptionGroup(title: "Document info") {
                TextField("Title", text: $session.metaTitle).textFieldStyle(.roundedBorder)
                TextField("Author", text: $session.metaAuthor).textFieldStyle(.roundedBorder)
                TextField("Subject", text: $session.metaSubject).textFieldStyle(.roundedBorder)
                TextField("Keywords, separated by commas", text: $session.metaKeywords).textFieldStyle(.roundedBorder)
                Hint("Filled in from the first file. Applied to every file in the list.")
            }
        case .organize:
            EmptyView()
        default:
            GenericOptions(session: session)
        }
    }
}

// MARK: - Result bar

struct ResultBar: View {
    @ObservedObject var session: ToolSession

    var body: some View {
        if session.isWorking || session.status != nil {
            HStack(spacing: 10) {
                switch session.status {
                case .success(let msg):
                    Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                    Text(msg).font(.system(size: 13, weight: .medium))
                    Spacer()
                    if !session.outputs.isEmpty {
                        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(session.outputs) }
                            .buttonStyle(SecondaryButtonStyle())
                        if session.outputs.count == 1 {
                            Button("Open") { NSWorkspace.shared.open(session.outputs[0]) }
                                .buttonStyle(PrimaryButtonStyle())
                        }
                    }
                case .failure(let msg):
                    Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange)
                    Text(msg).font(.system(size: 13)).lineLimit(2)
                    Spacer()
                    Button { session.status = nil } label: { Image(systemName: "xmark") }.buttonStyle(.plain)
                case .none:
                    ProgressView().controlSize(.small)
                    Text(session.progressText).font(.system(size: 13))
                    Spacer()
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(Theme.panel)
            .overlay(Rectangle().fill(Theme.border).frame(height: 1), alignment: .top)
        }
    }
}
