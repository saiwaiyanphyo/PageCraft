import AppKit
import PDFKit
import SwiftUI

struct LaunchOptions {
    var screenshot: URL?
    var selftest: URL?
    var tool: Tool?
    var files: [URL] = []
    /// Appearance chosen on the command line, as the original reads it (function 0x4045a0):
    /// "-dark" or "/dark" -> dark, "-light" or "/light" -> light, otherwise follow the system.
    var appearance: AppearanceMode?
    /// Open on one group's page, e.g. `--category "Convert from PDF"`.
    var category: ToolCategory?

    init(_ args: [String]) {
        var i = 1
        while i < args.count {
            let a = args[i]
            switch a {
            case "--screenshot" where i + 1 < args.count:
                screenshot = URL(fileURLWithPath: args[i + 1]); i += 1
            case "--selftest" where i + 1 < args.count:
                selftest = URL(fileURLWithPath: args[i + 1]); i += 1
            case "--tool" where i + 1 < args.count:
                tool = Tool(rawValue: args[i + 1]); i += 1
            case "--category" where i + 1 < args.count:
                category = ToolCategory.allCases.first { $0.rawValue.lowercased() == args[i + 1].lowercased() }; i += 1
            case "-dark", "/dark", "--dark":
                appearance = .dark
            case "-light", "/light", "--light":
                appearance = .light
            default:
                if !a.hasPrefix("-") && !a.hasPrefix("/") || FileManager.default.fileExists(atPath: a) { files.append(URL(fileURLWithPath: a)) }
            }
            i += 1
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let options: LaunchOptions
    let state = AppState()
    var window: NSWindow!
    var frames = 0
    var timer: Timer?

    init(options: LaunchOptions) { self.options = options }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let icon = AppIcon.dockImage { NSApp.applicationIconImage = icon }
        buildMenu()
        let root = RootView().environmentObject(state)
        let hosting = NSHostingView(rootView: root)
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: min(1440, (NSScreen.main?.visibleFrame.width ?? 1440) - 40), height: min(900, (NSScreen.main?.visibleFrame.height ?? 900) - 40)),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "pagecraft"
        // A command-line choice applies to this run only, as in the original; the menu choice is remembered.
        (options.appearance ?? AppearanceMode.current).apply()
        window.contentView = hosting
        window.minSize = NSSize(width: 940, height: 620)
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.center()
        window.setFrameAutosaveName(options.screenshot == nil ? "MainWindow" : "")

        if let c = options.category { state.category = c }
        if let t = options.tool { state.tool = t }
        if !options.files.isEmpty {
            if let t = options.tool, case .editor? = t.spec?.screen { state.pendingFile = options.files.first }
            else if let t = options.tool, !t.opensOrganizer { state.session(t).add(options.files) }
            else { state.openFiles(options.files) }
        }

        if options.screenshot != nil {
            // Show without taking focus from whatever the person is doing.
            window.orderFrontRegardless()
            timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
                self?.tick()
            }
            RunLoop.main.add(timer!, forMode: .common)
        } else {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func tick() {
        frames += 1
        window.contentView?.needsDisplay = true
        guard frames >= 120, let url = options.screenshot else { return }
        timer?.invalidate()
        let ok = saveScreenshot(to: url)
        exit(ok ? 0 : 1)
    }

    func saveScreenshot(to url: URL) -> Bool {
        guard let view = window.contentView else { return false }
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return false }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { return false }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do { try data.write(to: url); return true } catch {
            FileHandle.standardError.write("Could not write screenshot: \(error)\n".data(using: .utf8)!)
            return false
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        state.openFiles(urls)
        window?.makeKeyAndOrderFront(nil)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    @objc func openDocument(_ sender: Any?) {
        state.openFiles(FilePicker.pick(types: [.pdf, .image], multiple: true))
    }

    @objc func showHome(_ sender: Any?) { state.tool = nil }

    @objc func chooseAppearance(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? Int, let mode = AppearanceMode(rawValue: raw) else { return }
        AppearanceMode.current = mode
        mode.apply()
        sender.menu?.items.forEach { $0.state = ($0 == sender) ? .on : .off }
    }

    func buildMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About pagecraft", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide pagecraft", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let others = appMenu.addItem(withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        others.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit pagecraft", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let fileItem = NSMenuItem()
        let fileMenu = NSMenu(title: "File")
        let open = fileMenu.addItem(withTitle: "Open in Page Organizer…", action: #selector(openDocument(_:)), keyEquivalent: "o")
        open.target = self
        let home = fileMenu.addItem(withTitle: "All Tools", action: #selector(showHome(_:)), keyEquivalent: "1")
        home.target = self
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        fileItem.submenu = fileMenu
        main.addItem(fileItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        main.addItem(editItem)

        let viewItem = NSMenuItem()
        let viewMenu = NSMenu(title: "View")
        let appearanceItem = viewMenu.addItem(withTitle: "Appearance", action: nil, keyEquivalent: "")
        let appearanceMenu = NSMenu(title: "Appearance")
        for mode in AppearanceMode.allCases {
            let item = appearanceMenu.addItem(withTitle: mode.title, action: #selector(chooseAppearance(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode.rawValue
            item.state = mode == AppearanceMode.current ? .on : .off
        }
        appearanceItem.submenu = appearanceMenu
        viewItem.submenu = viewMenu
        main.addItem(viewItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowItem.submenu = windowMenu
        main.addItem(windowItem)
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = main
    }
}

let options = LaunchOptions(CommandLine.arguments)

if let i = CommandLine.arguments.firstIndex(of: "--make-dmg-background"), i + 1 < CommandLine.arguments.count {
    exit(AppIcon.writeDMGBackground(to: URL(fileURLWithPath: CommandLine.arguments[i + 1])) ? 0 : 1)
}

if let i = CommandLine.arguments.firstIndex(of: "--make-iconset"), i + 1 < CommandLine.arguments.count {
    exit(AppIcon.writeIconset(to: URL(fileURLWithPath: CommandLine.arguments[i + 1])) ? 0 : 1)
}

if let i = CommandLine.arguments.firstIndex(of: "--selftest-features"), i + 1 < CommandLine.arguments.count {
    _ = NSApplication.shared
    exit(FeatureSelfTest.run(in: URL(fileURLWithPath: CommandLine.arguments[i + 1])) ? 0 : 1)
}

if let dir = options.selftest {
    exit(SelfTest.run(in: dir) ? 0 : 1)
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate(options: options)
app.delegate = delegate
app.run()
