import AppKit
import SwiftUI

/// The pagecraft app icon: the ram picture the person chose, shown in a rounded Mac-style square.
enum AppIcon {
    /// The original square picture, found inside the app bundle or beside the program while developing.
    static let picture: NSImage? = {
        var places: [URL] = []
        if let res = Bundle.main.resourceURL { places.append(res.appendingPathComponent("icon.png")) }
        let exe = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().deletingLastPathComponent()
        places.append(exe.appendingPathComponent("icon.png"))
        places.append(exe.deletingLastPathComponent().appendingPathComponent("Resources/icon.png"))
        places.append(URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/icon.png"))
        for url in places {
            if FileManager.default.fileExists(atPath: url.path), let img = NSImage(contentsOf: url) { return img }
        }
        return nil
    }()

    /// The picture drawn as a macOS icon: a rounded square with a small margin and a soft shadow,
    /// following Apple's icon grid (824 of 1024 points, corner radius about 22.5%).
    static func rendered(pixels: Int) -> NSBitmapImageRep? {
        guard let picture else { return nil }
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = NSSize(width: pixels, height: pixels)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        let s = CGFloat(pixels)
        let side = s * 824 / 1024
        let rect = NSRect(x: (s - side) / 2, y: (s - side) / 2 + s * 0.01, width: side, height: side)
        let path = NSBezierPath(roundedRect: rect, xRadius: side * 0.225, yRadius: side * 0.225)

        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
        shadow.shadowOffset = NSSize(width: 0, height: -s * 0.01)
        shadow.shadowBlurRadius = s * 0.02
        NSGraphicsContext.saveGraphicsState()
        shadow.set()
        NSColor(calibratedRed: 0.37, green: 0.61, blue: 0.66, alpha: 1).setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()

        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        picture.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    /// The icon for the Dock and the About window.
    static let dockImage: NSImage? = {
        guard let rep = rendered(pixels: 512) else { return nil }
        let img = NSImage(size: NSSize(width: 512, height: 512))
        img.addRepresentation(rep)
        return img
    }()

    /// Writes every size macOS needs into an .iconset folder (turned into AppIcon.icns by build.sh).
    static func writeIconset(to dir: URL) -> Bool {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let sizes: [(String, Int)] = [
            ("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64),
            ("128x128", 128), ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512),
            ("512x512", 512), ("512x512@2x", 1024),
        ]
        for (name, px) in sizes {
            guard let rep = rendered(pixels: px), let data = rep.representation(using: .png, properties: [:]) else { return false }
            do { try data.write(to: dir.appendingPathComponent("icon_\(name).png")) } catch { return false }
        }
        return true
    }
}

extension AppIcon {
    /// The installer window's background: 640×400 points, drawn at 2× for sharp screens.
    static func writeDMGBackground(to url: URL) -> Bool {
        let scale: CGFloat = 2, w: CGFloat = 640, h: CGFloat = 400
        guard let g = CGContext(data: nil, width: Int(w * scale), height: Int(h * scale), bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        g.scaleBy(x: scale, y: scale)
        // the original's light gradient (#FFFFFF to #EEEEEE)
        let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: [CGColor(gray: 1, alpha: 1), CGColor(gray: 0.933, alpha: 1)] as CFArray, locations: [0, 1])!
        g.drawLinearGradient(grad, start: CGPoint(x: 0, y: h), end: CGPoint(x: 0, y: 0), options: [])
        let teal = NSColor(srgbRed: 0.19, green: 0.47, blue: 0.53, alpha: 1)
        PDFWriter.appKit(g) {
            let title = NSAttributedString(string: "Install pagecraft", attributes: [
                .font: NSFont.systemFont(ofSize: 22, weight: .bold), .foregroundColor: NSColor(white: 0.2, alpha: 1)])
            title.draw(at: CGPoint(x: (w - title.size().width) / 2, y: h - 58))
            let sub = NSAttributedString(string: "Drag the ram onto the Applications folder", attributes: [
                .font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor(white: 0.4, alpha: 1)])
            sub.draw(at: CGPoint(x: (w - sub.size().width) / 2, y: h - 82))
        }
        // arrow between the two icons (Finder places them at x 160 and 480, y 200 from the top)
        g.setStrokeColor(teal.cgColor); g.setFillColor(teal.cgColor)
        g.setLineWidth(5); g.setLineCap(.round)
        let y = h - 200
        g.move(to: CGPoint(x: 258, y: y)); g.addLine(to: CGPoint(x: 370, y: y)); g.strokePath()
        g.move(to: CGPoint(x: 386, y: y)); g.addLine(to: CGPoint(x: 366, y: y + 13)); g.addLine(to: CGPoint(x: 366, y: y - 13))
        g.closePath(); g.fillPath()
        PDFWriter.appKit(g) {
            let lines = ["First time only: open pagecraft once, then go to System Settings › Privacy & Security",
                         "and click “Open Anyway”. See “If pagecraft won't open” for details."]
            for (k, line) in lines.enumerated() {
                let note = NSAttributedString(string: line, attributes: [
                    .font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor(white: 0.42, alpha: 1)])
                note.draw(at: CGPoint(x: (w - note.size().width) / 2, y: 42 - CGFloat(k) * 16))
            }
        }
        guard let img = g.makeImage(),
              let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(dest, img, [kCGImagePropertyDPIWidth: 144, kCGImagePropertyDPIHeight: 144] as CFDictionary)
        return CGImageDestinationFinalize(dest)
    }
}

/// The small logo at the top of the sidebar.
struct AppMark: View {
    var size: CGFloat = 34
    var body: some View {
        Group {
            if let img = AppIcon.picture {
                Image(nsImage: img)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
            } else {
                Theme.accent
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 1.5, y: 1)
    }
}
