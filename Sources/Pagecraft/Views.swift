import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Theme

enum Theme {
    /// A colour with one value for Light and one for Dark appearance (the original's `light-dark(a, b)`).
    static func lightDark(_ light: UInt32, _ dark: UInt32) -> Color {
        func ns(_ hex: UInt32) -> NSColor {
            NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        return Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? ns(dark) : ns(light)
        })
    }

    static let accent = lightDark(0x307887, 0x5BA3B2)
    // Original body background: vertical gradient light-dark(#FFFFFF,#262626) -> light-dark(#EEEEEE,#1C1C1C)  (resource 0x4beb70)
    static let canvasTop = lightDark(0xFFFFFF, 0x262626)
    static let canvasBottom = lightDark(0xEEEEEE, 0x1C1C1C)
    static let canvas = lightDark(0xF7F7F7, 0x212121)
    static var canvasGradient: LinearGradient {
        LinearGradient(colors: [canvasTop, canvasBottom], startPoint: .top, endPoint: .bottom)
    }
    static let sidebar = lightDark(0xEEEEEE, 0x1C1C1C)
    static let card = lightDark(0xFFFFFF, 0x2E2E2E)
    static let border = lightDark(0xDDDDDD, 0x3A3A3A)
    // Original text colour: light-dark(#333333,#DDDDDD)  (resource 0x4beb70)
    static let text = lightDark(0x333333, 0xDDDDDD)
    static let subtle = lightDark(0x6E6E6E, 0x9A9A9A)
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
                .frame(width: 230)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                AppMark()
                VStack(alignment: .leading, spacing: 1) {
                    Text("pagecraft").font(.system(size: 15, weight: .bold))
                    Text("Your PDF workshop").font(.system(size: 11)).foregroundColor(Theme.subtle)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 20)
            .padding(.bottom, 16)

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundColor(Theme.subtle)
                TextField("Find a tool", text: $state.search)
                    .textFieldStyle(.plain)
                    .onSubmit {
                        if let first = state.visibleTools.first { state.tool = first }
                    }
                if !state.search.isEmpty {
                    Button { state.search = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(Theme.subtle)
                    }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.border))
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
            .onChange(of: state.search) { q in
                if !q.isEmpty { state.tool = nil }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SectionLabel("Tools")
                    ForEach(ToolCategory.allCases) { cat in
                        SidebarRow(symbol: cat.symbol, title: cat.rawValue,
                                   count: cat == .all ? Tool.allCases.count : Tool.allCases.filter { $0.categories.contains(cat) }.count,
                                   selected: state.tool == nil && state.category == cat) {
                            state.category = cat
                            state.tool = nil
                        }
                    }

                    SectionLabel("Quick start").padding(.top, 12)
                    ForEach([Tool.merge, .compress, .editPDF, .convertToPDF], id: \.self) { t in
                        SidebarRow(symbol: t.symbol, title: t.title, count: nil, selected: state.tool == t, tint: t.color) {
                            state.tool = t
                        }
                    }
                }
            }

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "checkmark.shield.fill").foregroundColor(Color(red: 0.2, green: 0.62, blue: 0.35))
                Text("Works offline. Your files never leave this Mac.")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.subtle)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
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
            .font(.system(size: 10, weight: .semibold))
            .foregroundColor(Theme.subtle)
            .padding(.horizontal, 18)
            .padding(.bottom, 4)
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
            HStack(spacing: 9) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(selected ? .white : (tint ?? Theme.subtle))
                    .frame(width: 18)
                Text(title).font(.system(size: 13, weight: selected ? .semibold : .regular))
                Spacer()
                if let c = count {
                    Text("\(c)").font(.system(size: 11, weight: .medium))
                        .foregroundColor(selected ? .white.opacity(0.85) : Theme.subtle)
                }
            }
            .foregroundColor(selected ? .white : Theme.text)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7)
                .fill(selected ? Theme.accent : (hover ? Theme.tint.opacity(0.05) : Color.clear)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
        .onHover { hover = $0 }
    }
}

// MARK: - Home

struct HomeView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(state.search.isEmpty ? state.category.rawValue : "Results for “\(state.search)”")
                        .font(.system(size: 24, weight: .bold))
                    Text("Pick a tool, add your files, and save the result. Nothing is uploaded.")
                        .font(.system(size: 13))
                        .foregroundColor(Theme.subtle)
                }

                if state.category == .all && state.search.isEmpty {
                    HomeDropBanner()
                }

                if state.visibleTools.isEmpty {
                    Text("No tool matches that search.").foregroundColor(Theme.subtle).padding(.top, 20)
                }

                if state.category == .all && state.search.isEmpty {
                    ForEach(ToolCategory.allCases.filter { $0 != .all }) { cat in
                        let tools = Tool.allCases.filter { $0.categories.first == cat }
                        if !tools.isEmpty {
                            HStack(spacing: 8) {
                                Image(systemName: cat.symbol).foregroundColor(Theme.subtle)
                                Text(cat.rawValue).font(.system(size: 16, weight: .semibold))
                                Text("\(tools.count)").font(.system(size: 12)).foregroundColor(Theme.subtle)
                            }
                            .padding(.top, 6)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230, maximum: 400), spacing: 14)], spacing: 14) {
                                ForEach(tools) { tool in ToolTile(tool: tool) { state.tool = tool } }
                            }
                        }
                    }
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 230, maximum: 400), spacing: 14)], spacing: 14) {
                        ForEach(state.visibleTools) { tool in
                            ToolTile(tool: tool) { state.tool = tool }
                        }
                    }
                }
            }
            .padding(28)
        }
    }
}

struct HomeDropBanner: View {
    @EnvironmentObject var state: AppState
    @StateObject private var targetedFlag = Flag()
    private var targeted: Bool { targetedFlag.on }

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle().fill(Theme.accent.opacity(0.12)).frame(width: 52, height: 52)
                Image(systemName: "tray.and.arrow.down.fill").font(.system(size: 22)).foregroundColor(Theme.accent)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("Drop PDFs or pictures here").font(.system(size: 15, weight: .semibold))
                Text("They open in the page organizer, where you can reorder, rotate, delete and save pages.")
                    .font(.system(size: 12)).foregroundColor(Theme.subtle)
            }
            Spacer()
            Button("Choose files…") {
                let urls = FilePicker.pick(types: [.pdf, .image], multiple: true)
                state.openFiles(urls)
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 14).fill(targeted ? Theme.accent.opacity(0.06) : Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 14)
            .strokeBorder(targeted ? Theme.accent : Theme.border, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])))
        .onDrop(of: [UTType.fileURL], isTargeted: $targetedFlag.on) { providers in
            FileDrop.load(providers) { state.openFiles($0) }
            return true
        }
    }
}

struct ToolIcon: View {
    let tool: Tool
    var size: CGFloat = 42
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.27).fill(tool.color.opacity(0.13))
            Image(systemName: tool.symbol)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundColor(tool.color)
        }
        .frame(width: size, height: size)
    }
}

struct ToolTile: View {
    let tool: Tool
    let action: () -> Void
    @StateObject private var hoverFlag = Flag()
    private var hover: Bool { get { hoverFlag.on } nonmutating set { hoverFlag.on = newValue } }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 13) {
                ToolIcon(tool: tool)
                VStack(alignment: .leading, spacing: 4) {
                    Text(tool.title).font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.text)
                        .lineLimit(1).minimumScaleFactor(0.78).truncationMode(.tail)
                    Text(tool.subtitle)
                        .font(.system(size: 12))
                        .foregroundColor(Theme.subtle)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(15)
            .frame(maxWidth: .infinity, minHeight: 84, maxHeight: 84, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(hover ? tool.color.opacity(0.6) : Theme.border, lineWidth: hover ? 1.5 : 1))
            .shadow(color: .black.opacity(hover ? 0.08 : 0.03), radius: hover ? 8 : 3, y: hover ? 3 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

// MARK: - Buttons

struct PrimaryButtonStyle: ButtonStyle {
    var color: Color = Theme.accent
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 8).fill(color.opacity(configuration.isPressed ? 0.8 : 1)))
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(Theme.text)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7).fill(configuration.isPressed ? Theme.tint.opacity(0.08) : Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.border))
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
            HStack(spacing: 14) {
                Button { state.tool = nil } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text("All tools")
                    }
                }
                .buttonStyle(SecondaryButtonStyle())
                ToolIcon(tool: tool, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tool.title).font(.system(size: 20, weight: .bold))
                    Text(tool.subtitle).font(.system(size: 12)).foregroundColor(Theme.subtle)
                }
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .background(Theme.card)
            Rectangle().fill(Theme.border).frame(height: 1)

            HStack(alignment: .top, spacing: 18) {
                Group {
                    if tool.accepts == .none {
                        CreatedPanel(session: session)
                    } else if let report = session.report {
                        VStack(spacing: 14) {
                            FileListPanel(session: session).frame(maxHeight: 220)
                            ReportPanel(text: report)
                        }
                    } else {
                        FileListPanel(session: session)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                OptionsPanel(session: session)
                    .frame(width: 320)
            }
            .padding(20)

            ResultBar(session: session)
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
            let shown = exts.prefix(6).map { $0.uppercased() }.joined(separator: ", ")
            return "Drop \(shown)\(exts.count > 6 ? "…" : "") files here"
        case .none: return ""
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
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

            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(targeted ? session.tool.color.opacity(0.06) : Theme.card)
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(targeted ? session.tool.color : Theme.border,
                                  style: StrokeStyle(lineWidth: 1.5, dash: session.files.isEmpty ? [6, 4] : []))
                if session.files.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "arrow.down.doc")
                            .font(.system(size: 34, weight: .light))
                            .foregroundColor(session.tool.color)
                        Text(hint).font(.system(size: 14, weight: .semibold))
                        Text("or").font(.system(size: 12)).foregroundColor(Theme.subtle)
                        Button("Choose files…") { session.add(FilePicker.pick(types: types, multiple: true)) }
                            .buttonStyle(PrimaryButtonStyle(color: session.tool.color))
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
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.subtle)
            content
        }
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
                VStack(alignment: .leading, spacing: 16) {
                    Text("Options").font(.system(size: 13, weight: .semibold))
                    toolOptions
                    Rectangle().fill(Theme.border).frame(height: 1)
                    OptionGroup(title: "Save in") {
                        HStack {
                            Image(systemName: "folder").foregroundColor(Theme.subtle)
                            Text(session.folderLabel).font(.system(size: 12)).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Button("Change…") { if let f = FilePicker.folder() { session.outputFolder = f } }
                                .buttonStyle(SecondaryButtonStyle())
                        }
                        if session.outputFolder != nil {
                            Button("Use the files' own folder") { session.outputFolder = nil }
                                .buttonStyle(.link).font(.system(size: 11))
                        }
                    }
                }
                .padding(16)
            }
            Rectangle().fill(Theme.border).frame(height: 1)
            Button {
                session.run()
            } label: {
                HStack {
                    if session.isWorking { ProgressView().controlSize(.small).colorScheme(.dark) }
                    Text(session.isWorking ? "Working…" : session.tool.actionTitle)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryButtonStyle(color: session.files.isEmpty && session.tool.accepts != .none ? Color.gray.opacity(0.55) : session.tool.color))
            .disabled(session.isWorking)
            .keyboardShortcut(.return, modifiers: [.command])
            .padding(14)
        }
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.border))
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
                TextField("Merged", text: $session.mergeName).textFieldStyle(.roundedBorder)
                Hint("Pictures in the list become full pages.")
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
                Picker("", selection: $session.compressLevel) {
                    ForEach(CompressLevel.allCases) { Text($0.rawValue).tag($0) }
                }.labelsHidden().pickerStyle(.radioGroup)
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
                                .buttonStyle(PrimaryButtonStyle(color: session.tool.color))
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
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(Theme.card)
            .overlay(Rectangle().fill(Theme.border).frame(height: 1), alignment: .top)
        }
    }
}
