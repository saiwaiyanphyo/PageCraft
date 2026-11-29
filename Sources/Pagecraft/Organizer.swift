import AppKit
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

struct OrgPage: Identifiable {
    let id = UUID()
    let page: PDFPage
    let source: String
    let sourceIndex: Int
    var thumb: NSImage
}

final class OrganizerModel: ObservableObject {
    @Published var pages: [OrgPage] = []
    @Published var selection: Set<UUID> = []
    @Published var thumbSize: Double = 150
    @Published var message: String?
    @Published var savedURL: URL?
    @Published var dragging: UUID?
    private var anchor: UUID?
    private let bag = PDFOps.PageBag()
    var title = "Untitled"

    static func thumbnail(_ page: PDFPage) -> NSImage {
        let size = PDFOps.displaySize(page)
        let scale = 360 / max(size.width, size.height)
        if let cg = PDFOps.render(page, scale: scale) {
            return NSImage(cgImage: cg, size: NSSize(width: size.width * scale, height: size.height * scale))
        }
        return NSImage(size: NSSize(width: 100, height: 140))
    }

    func add(_ urls: [URL], at index: Int? = nil) {
        var added: [OrgPage] = []
        var problems: [String] = []
        for u in urls {
            if pages.isEmpty && added.isEmpty { title = PDFOps.baseName(u) }
            do {
                if PDFOps.isImage(u) {
                    let doc = try PDFOps.imageDocument(u)
                    bag.docs.append(doc)
                    guard let p = doc.page(at: 0) else { continue }
                    added.append(OrgPage(page: p, source: u.lastPathComponent, sourceIndex: 1, thumb: Self.thumbnail(p)))
                } else {
                    let doc = try PDFOps.open(u)
                    bag.docs.append(doc)
                    for i in 0..<doc.pageCount {
                        guard let p = doc.page(at: i)?.copy() as? PDFPage else { continue }
                        added.append(OrgPage(page: p, source: u.lastPathComponent, sourceIndex: i + 1, thumb: Self.thumbnail(p)))
                    }
                }
            } catch {
                problems.append(error.localizedDescription)
            }
        }
        let at = min(index ?? pages.count, pages.count)
        pages.insert(contentsOf: added, at: at)
        savedURL = nil
        message = problems.isEmpty ? nil : problems.joined(separator: " ")
    }

    func click(_ id: UUID, shift: Bool, command: Bool) {
        if shift, let a = anchor, let ai = pages.firstIndex(where: { $0.id == a }),
           let bi = pages.firstIndex(where: { $0.id == id }) {
            selection = Set(pages[min(ai, bi)...max(ai, bi)].map(\.id))
        } else if command {
            if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
            anchor = id
        } else {
            selection = [id]
            anchor = id
        }
    }

    var targets: [Int] {
        pages.indices.filter { selection.contains(pages[$0].id) }
    }

    func rotate(_ delta: Int) {
        let idx = targets.isEmpty ? Array(pages.indices) : targets
        for i in idx {
            let p = pages[i].page
            p.rotation = ((p.rotation + delta) % 360 + 360) % 360
            pages[i].thumb = Self.thumbnail(p)
        }
        savedURL = nil
    }

    func deleteSelected() {
        pages.removeAll { selection.contains($0.id) }
        selection = []
        savedURL = nil
    }

    func moveSelected(by delta: Int) {
        var idx = targets
        guard !idx.isEmpty else { return }
        if delta < 0 {
            guard idx.first! > 0 else { return }
            for i in idx { pages.swapAt(i, i - 1) }
        } else {
            guard idx.last! < pages.count - 1 else { return }
            idx.reverse()
            for i in idx { pages.swapAt(i, i + 1) }
        }
        savedURL = nil
    }

    func move(_ id: UUID, before target: UUID) {
        guard id != target, let from = pages.firstIndex(where: { $0.id == id }),
              let to = pages.firstIndex(where: { $0.id == target }) else { return }
        let item = pages.remove(at: from)
        pages.insert(item, at: to)
        savedURL = nil
    }

    func reverse() {
        pages.reverse()
        savedURL = nil
    }

    func clear() {
        pages = []
        selection = []
        savedURL = nil
        message = nil
        bag.docs.removeAll()
        title = "Untitled"
    }

    func save(selectedOnly: Bool = false) {
        let chosen = selectedOnly ? targets.map { pages[$0] } : pages
        guard !chosen.isEmpty else { message = "There are no pages to save."; return }
        let name = selectedOnly ? "\(title) - selected pages.pdf" : "\(title) - organized.pdf"
        guard let url = FilePicker.save(name: name) else { return }
        do {
            try PDFOps.write(PDFOps.makeDocument(chosen.map(\.page)), to: url)
            savedURL = url
            message = nil
        } catch {
            message = error.localizedDescription
        }
    }
}

struct OrganizerView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var model: OrganizerModel
    @StateObject private var targetedFlag = Flag()
    private var targeted: Bool { targetedFlag.on }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(Theme.border).frame(height: 1)
            toolbar
            Rectangle().fill(Theme.border).frame(height: 1)
            ZStack {
                if model.pages.isEmpty {
                    emptyState
                } else {
                    grid
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(targeted ? Theme.accent.opacity(0.04) : Theme.canvas)
            .onDrop(of: [UTType.fileURL], isTargeted: $targetedFlag.on) { providers in
                FileDrop.load(providers) { model.add($0) }
                return true
            }
            footer
        }
    }

    var header: some View {
        HStack(spacing: 14) {
            Button { state.tool = nil } label: {
                HStack(spacing: 4) { Image(systemName: "chevron.left"); Text("All tools") }
            }
            .buttonStyle(SecondaryButtonStyle())
            ToolIcon(tool: .organize, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(Tool.organize.title).font(.system(size: 20, weight: .bold))
                Text("Drag pages to reorder. Click to select, ⇧ or ⌘ to pick several.")
                    .font(.system(size: 12)).foregroundColor(Theme.subtle)
            }
            Spacer()
            Button("Save selected…") { model.save(selectedOnly: true) }
                .buttonStyle(SecondaryButtonStyle())
                .disabled(model.selection.isEmpty)
            Button("Save as PDF…") { model.save() }
                .buttonStyle(PrimaryButtonStyle(color: model.pages.isEmpty ? Color.gray.opacity(0.55) : Tool.organize.color))
                .disabled(model.pages.isEmpty)
                .keyboardShortcut("s", modifiers: [.command])
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(Theme.card)
    }

    var toolbar: some View {
        HStack(spacing: 8) {
            Button {
                model.add(FilePicker.pick(types: [.pdf, .image], multiple: true))
            } label: { Label("Add files…", systemImage: "plus") }
            .buttonStyle(SecondaryButtonStyle())
            Divider().frame(height: 18)
            Button { model.rotate(-90) } label: { Label("Left", systemImage: "rotate.left") }
                .buttonStyle(SecondaryButtonStyle()).help("Turn selected pages left (all pages if none selected)")
            Button { model.rotate(90) } label: { Label("Right", systemImage: "rotate.right") }
                .buttonStyle(SecondaryButtonStyle()).help("Turn selected pages right (all pages if none selected)")
            Button { model.moveSelected(by: -1) } label: { Image(systemName: "arrow.left") }
                .buttonStyle(SecondaryButtonStyle()).help("Move selected pages earlier").disabled(model.selection.isEmpty)
            Button { model.moveSelected(by: 1) } label: { Image(systemName: "arrow.right") }
                .buttonStyle(SecondaryButtonStyle()).help("Move selected pages later").disabled(model.selection.isEmpty)
            Button { model.deleteSelected() } label: { Label("Delete", systemImage: "trash") }
                .buttonStyle(SecondaryButtonStyle()).disabled(model.selection.isEmpty)
                .keyboardShortcut(.delete, modifiers: [])
            Button { model.reverse() } label: { Label("Reverse", systemImage: "arrow.up.arrow.down") }
                .buttonStyle(SecondaryButtonStyle()).disabled(model.pages.count < 2)
            Spacer()
            Button(model.selection.count == model.pages.count && !model.pages.isEmpty ? "Select none" : "Select all") {
                if model.selection.count == model.pages.count { model.selection = [] }
                else { model.selection = Set(model.pages.map(\.id)) }
            }
            .buttonStyle(.link).font(.system(size: 12))
            Image(systemName: "minus.magnifyingglass").foregroundColor(Theme.subtle)
            Slider(value: $model.thumbSize, in: 90...260).frame(width: 110)
            Image(systemName: "plus.magnifyingglass").foregroundColor(Theme.subtle)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 9)
        .background(Theme.card)
    }

    var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "square.grid.3x3.square")
                .font(.system(size: 44, weight: .light))
                .foregroundColor(Tool.organize.color)
            Text("Drop PDFs or pictures here").font(.system(size: 16, weight: .semibold))
            Text("Pages from every file appear here so you can put them in order.")
                .font(.system(size: 12)).foregroundColor(Theme.subtle)
            Button("Choose files…") { model.add(FilePicker.pick(types: [.pdf, .image], multiple: true)) }
                .buttonStyle(PrimaryButtonStyle(color: Tool.organize.color))
        }
    }

    var grid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: model.thumbSize, maximum: model.thumbSize + 40), spacing: 18)],
                      spacing: 18) {
                ForEach(Array(model.pages.enumerated()), id: \.element.id) { idx, page in
                    PageThumb(model: model, page: page, number: idx + 1)
                        .onDrag {
                            model.dragging = page.id
                            return NSItemProvider(object: page.id.uuidString as NSString)
                        }
                        .onDrop(of: [UTType.text], delegate: PageDropDelegate(model: model, target: page.id))
                }
            }
            .padding(22)
        }
        .onTapGesture { model.selection = [] }
    }

    var footer: some View {
        HStack(spacing: 10) {
            if let url = model.savedURL {
                Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                Text("Saved “\(url.lastPathComponent)”").font(.system(size: 13, weight: .medium))
                Spacer()
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                    .buttonStyle(SecondaryButtonStyle())
                Button("Open") { NSWorkspace.shared.open(url) }
                    .buttonStyle(PrimaryButtonStyle(color: Tool.organize.color))
            } else if let msg = model.message {
                Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange)
                Text(msg).font(.system(size: 13)).lineLimit(2)
                Spacer()
            } else {
                Text(model.pages.isEmpty ? "No pages yet"
                     : "\(model.pages.count) page\(model.pages.count == 1 ? "" : "s")"
                        + (model.selection.isEmpty ? "" : " · \(model.selection.count) selected"))
                    .font(.system(size: 12)).foregroundColor(Theme.subtle)
                Spacer()
                if !model.pages.isEmpty {
                    Button("Start over") { model.clear() }.buttonStyle(.link).font(.system(size: 12))
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(Theme.card)
        .overlay(Rectangle().fill(Theme.border).frame(height: 1), alignment: .top)
    }
}

struct PageDropDelegate: DropDelegate {
    let model: OrganizerModel
    let target: UUID

    func dropEntered(info: DropInfo) {
        guard let d = model.dragging, d != target else { return }
        withAnimation(.easeInOut(duration: 0.15)) { model.move(d, before: target) }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        model.dragging = nil
        return true
    }
}

struct PageThumb: View {
    @ObservedObject var model: OrganizerModel
    let page: OrgPage
    let number: Int

    var selected: Bool { model.selection.contains(page.id) }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Image(nsImage: page.thumb)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .background(Color.white)
                    .shadow(color: .black.opacity(0.15), radius: 3, y: 1)
                    .padding(6)
            }
            .frame(width: model.thumbSize, height: model.thumbSize * 1.3)
            .background(RoundedRectangle(cornerRadius: 10).fill(selected ? Tool.organize.color.opacity(0.12) : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(selected ? Tool.organize.color : Color.clear, lineWidth: 2))
            .opacity(model.dragging == page.id ? 0.4 : 1)
            Text("\(number)").font(.system(size: 12, weight: .semibold))
            Text("\(page.source) · p\(page.sourceIndex)")
                .font(.system(size: 10)).foregroundColor(Theme.subtle)
                .lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: model.thumbSize)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            let flags = NSEvent.modifierFlags
            model.click(page.id, shift: flags.contains(.shift), command: flags.contains(.command))
        }
    }
}
