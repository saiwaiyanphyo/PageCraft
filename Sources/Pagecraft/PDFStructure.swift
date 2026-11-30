import AppKit
import CoreGraphics

/// Read-only access to a PDF's inner objects (catalog, names, fonts, signatures, pictures).
enum PDFStructure {
    static func document(_ url: URL) throws -> CGPDFDocument {
        guard let d = CGPDFDocument(url as CFURL) else { throw PDFOpError.cannotOpen(url.lastPathComponent) }
        return d
    }

    static func dict(_ d: CGPDFDictionaryRef, _ key: String) -> CGPDFDictionaryRef? {
        var r: CGPDFDictionaryRef?; return CGPDFDictionaryGetDictionary(d, key, &r) ? r : nil
    }
    static func array(_ d: CGPDFDictionaryRef, _ key: String) -> CGPDFArrayRef? {
        var r: CGPDFArrayRef?; return CGPDFDictionaryGetArray(d, key, &r) ? r : nil
    }
    static func stream(_ d: CGPDFDictionaryRef, _ key: String) -> CGPDFStreamRef? {
        var r: CGPDFStreamRef?; return CGPDFDictionaryGetStream(d, key, &r) ? r : nil
    }
    static func name(_ d: CGPDFDictionaryRef, _ key: String) -> String? {
        var p: UnsafePointer<CChar>?
        guard CGPDFDictionaryGetName(d, key, &p), let p else { return nil }
        return String(cString: p)
    }
    static func string(_ d: CGPDFDictionaryRef, _ key: String) -> String? {
        var s: CGPDFStringRef?
        guard CGPDFDictionaryGetString(d, key, &s), let s else { return nil }
        return CGPDFStringCopyTextString(s) as String?
    }
    static func bytes(_ d: CGPDFDictionaryRef, _ key: String) -> Data? {
        var s: CGPDFStringRef?
        guard CGPDFDictionaryGetString(d, key, &s), let s, let p = CGPDFStringGetBytePtr(s) else { return nil }
        return Data(bytes: p, count: CGPDFStringGetLength(s))
    }
    static func integer(_ d: CGPDFDictionaryRef, _ key: String) -> Int? {
        var v: CGPDFInteger = 0; return CGPDFDictionaryGetInteger(d, key, &v) ? Int(v) : nil
    }
    static func data(_ s: CGPDFStreamRef) -> (Data, CGPDFDataFormat)? {
        var format = CGPDFDataFormat.raw
        guard let d = CGPDFStreamCopyData(s, &format) else { return nil }
        return (d as Data, format)
    }
    static func forEach(_ d: CGPDFDictionaryRef, _ body: @escaping (String, CGPDFObjectRef) -> Void) {
        CGPDFDictionaryApplyBlock(d, { key, obj, _ in body(String(cString: key), obj); return true }, nil)
    }
    static func arrayDicts(_ a: CGPDFArrayRef) -> [CGPDFDictionaryRef] {
        (0..<CGPDFArrayGetCount(a)).compactMap { i in
            var r: CGPDFDictionaryRef?; return CGPDFArrayGetDictionary(a, i, &r) ? r : nil
        }
    }

    // MARK: Attachments (embedded files)

    struct Attachment { var name: String; var data: Data }

    static func attachments(_ url: URL) throws -> [Attachment] {
        let doc = try document(url)
        guard let cat = doc.catalog else { return [] }
        var out: [Attachment] = []
        func filespec(_ spec: CGPDFDictionaryRef, fallback: String) {
            let name = string(spec, "UF") ?? string(spec, "F") ?? fallback
            guard let ef = dict(spec, "EF"), let s = stream(ef, "F") ?? stream(ef, "UF"), let (d, _) = data(s) else { return }
            out.append(Attachment(name: name, data: d))
        }
        func walk(_ node: CGPDFDictionaryRef, depth: Int) {
            guard depth < 20 else { return }
            if let names = array(node, "Names") {
                let n = CGPDFArrayGetCount(names)
                var i = 0
                while i + 1 < n {
                    var key: CGPDFStringRef?
                    var spec: CGPDFDictionaryRef?
                    let k = CGPDFArrayGetString(names, i, &key) ? (key.flatMap { CGPDFStringCopyTextString($0) as String? } ?? "attachment") : "attachment"
                    if CGPDFArrayGetDictionary(names, i + 1, &spec), let spec { filespec(spec, fallback: k) }
                    i += 2
                }
            }
            if let kids = array(node, "Kids") { for k in arrayDicts(kids) { walk(k, depth: depth + 1) } }
        }
        if let names = dict(cat, "Names"), let ef = dict(names, "EmbeddedFiles") { walk(ef, depth: 0) }
        // Factur-X also lists them in /AF.
        if out.isEmpty, let af = array(cat, "AF") { for spec in arrayDicts(af) { filespec(spec, fallback: "attachment") } }
        return out
    }

    // MARK: Fonts

    struct FontInfo: Hashable { var name: String; var embedded: Bool }

    static func fonts(_ doc: CGPDFDocument) -> Set<FontInfo> {
        var found = Set<FontInfo>()
        func check(_ resources: CGPDFDictionaryRef, depth: Int) {
            guard depth < 6 else { return }
            if let fonts = dict(resources, "Font") {
                forEach(fonts) { _, obj in
                    var f: CGPDFDictionaryRef?
                    guard CGPDFObjectGetValue(obj, .dictionary, &f), let f else { return }
                    var base = name(f, "BaseFont") ?? "(unnamed)"
                    if let plus = base.firstIndex(of: "+"), base.distance(from: base.startIndex, to: plus) == 6 {
                        base = String(base[base.index(after: plus)...])
                    }
                    var desc = dict(f, "FontDescriptor")
                    if desc == nil, let d = array(f, "DescendantFonts"), let first = arrayDicts(d).first {
                        desc = dict(first, "FontDescriptor")
                    }
                    let type3 = name(f, "Subtype") == "Type3"
                    let embedded = type3 || desc.map { stream($0, "FontFile") != nil || stream($0, "FontFile2") != nil || stream($0, "FontFile3") != nil } ?? false
                    found.insert(FontInfo(name: base, embedded: embedded))
                }
            }
            if let xo = dict(resources, "XObject") {
                forEach(xo) { _, obj in
                    var s: CGPDFStreamRef?
                    guard CGPDFObjectGetValue(obj, .stream, &s), let s, let sd = CGPDFStreamGetDictionary(s),
                          name(sd, "Subtype") == "Form", let r = dict(sd, "Resources") else { return }
                    check(r, depth: depth + 1)
                }
            }
        }
        for i in 1...max(1, doc.numberOfPages) {
            guard let p = doc.page(at: i)?.dictionary, let r = dict(p, "Resources") else { continue }
            check(r, depth: 0)
        }
        return found
    }

    // MARK: XMP metadata

    static func xmp(_ doc: CGPDFDocument) -> String? {
        guard let cat = doc.catalog, let s = stream(cat, "Metadata"), let (d, _) = data(s) else { return nil }
        return String(data: d, encoding: .utf8)
    }

    // MARK: Signatures

    struct Signature {
        var field: String
        var signer: String?
        var date: String?
        var reason: String?
        var location: String?
        var subFilter: String?
        var contents: Data?
        var byteRange: [Int]
    }

    static func signatures(_ doc: CGPDFDocument) -> [Signature] {
        guard let cat = doc.catalog, let form = dict(cat, "AcroForm"), let fields = array(form, "Fields") else { return [] }
        var out: [Signature] = []
        func walk(_ f: CGPDFDictionaryRef, parentName: String, inheritedFT: String?, depth: Int) {
            guard depth < 12 else { return }
            let part = string(f, "T") ?? ""
            let full = [parentName, part].filter { !$0.isEmpty }.joined(separator: ".")
            let ft = name(f, "FT") ?? inheritedFT
            if ft == "Sig", let v = dict(f, "V") {
                var range: [Int] = []
                if let br = array(v, "ByteRange") {
                    for i in 0..<CGPDFArrayGetCount(br) { var n: CGPDFInteger = 0; if CGPDFArrayGetInteger(br, i, &n) { range.append(Int(n)) } }
                }
                out.append(Signature(field: full.isEmpty ? "Signature" : full, signer: string(v, "Name"), date: string(v, "M"),
                                     reason: string(v, "Reason"), location: string(v, "Location"),
                                     subFilter: name(v, "SubFilter"), contents: bytes(v, "Contents"), byteRange: range))
            }
            if let kids = array(f, "Kids") { for k in arrayDicts(kids) { walk(k, parentName: full, inheritedFT: ft, depth: depth + 1) } }
        }
        for f in arrayDicts(fields) { walk(f, parentName: "", inheritedFT: nil, depth: 0) }
        return out
    }

    static func formFieldCount(_ doc: CGPDFDocument) -> Int {
        guard let cat = doc.catalog, let form = dict(cat, "AcroForm"), let fields = array(form, "Fields") else { return 0 }
        return CGPDFArrayGetCount(fields)
    }

    // MARK: Pictures inside pages

    struct EmbeddedImage { var image: CGImage?; var jpeg: Data?; var jpx: Data?; var width: Int; var height: Int }

    static func images(_ page: CGPDFPage) -> [EmbeddedImage] {
        var out: [EmbeddedImage] = []
        var seen = Set<Int>()
        func scan(_ resources: CGPDFDictionaryRef, depth: Int) {
            guard depth < 6, let xo = dict(resources, "XObject") else { return }
            forEach(xo) { _, obj in
                var s: CGPDFStreamRef?
                guard CGPDFObjectGetValue(obj, .stream, &s), let s, let sd = CGPDFStreamGetDictionary(s) else { return }
                let key = unsafeBitCast(s, to: Int.self)
                guard !seen.contains(key) else { return }
                seen.insert(key)
                switch name(sd, "Subtype") {
                case "Image":
                    if let img = decode(s, sd) { out.append(img) }
                case "Form":
                    if let r = dict(sd, "Resources") { scan(r, depth: depth + 1) }
                default: break
                }
            }
        }
        if let pd = page.dictionary, let r = dict(pd, "Resources") { scan(r, depth: 0) }
        return out
    }

    private static func decode(_ s: CGPDFStreamRef, _ sd: CGPDFDictionaryRef) -> EmbeddedImage? {
        let w = integer(sd, "Width") ?? 0, h = integer(sd, "Height") ?? 0
        guard w > 1, h > 1, let (d, format) = data(s) else { return nil }
        switch format {
        case .jpegEncoded: return EmbeddedImage(image: nil, jpeg: d, jpx: nil, width: w, height: h)
        case .JPEG2000: return EmbeddedImage(image: nil, jpeg: nil, jpx: d, width: w, height: h)
        default: break
        }
        let bpc = integer(sd, "BitsPerComponent") ?? 8
        var comps = 0
        var space: CGColorSpace?
        if let cs = name(sd, "ColorSpace") {
            switch cs {
            case "DeviceRGB", "CalRGB": comps = 3; space = CGColorSpaceCreateDeviceRGB()
            case "DeviceGray", "CalGray": comps = 1; space = CGColorSpaceCreateDeviceGray()
            case "DeviceCMYK": comps = 4; space = CGColorSpaceCreateDeviceCMYK()
            default: break
            }
        } else if let arr = array(sd, "ColorSpace") {
            var n: UnsafePointer<CChar>?
            if CGPDFArrayGetName(arr, 0, &n), let n, String(cString: n) == "ICCBased" {
                var icc: CGPDFStreamRef?
                if CGPDFArrayGetStream(arr, 1, &icc), let icc, let idict = CGPDFStreamGetDictionary(icc) {
                    comps = integer(idict, "N") ?? 3
                    space = comps == 1 ? CGColorSpaceCreateDeviceGray() : comps == 4 ? CGColorSpaceCreateDeviceCMYK() : CGColorSpaceCreateDeviceRGB()
                }
            }
        }
        guard let space, comps > 0, bpc == 8 || (bpc == 1 && comps == 1) else { return nil }
        let row = (w * comps * bpc + 7) / 8
        guard d.count >= row * h, let provider = CGDataProvider(data: d as CFData) else { return nil }
        let img = CGImage(width: w, height: h, bitsPerComponent: bpc, bitsPerPixel: comps * bpc, bytesPerRow: row,
                          space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                          provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        return EmbeddedImage(image: img, jpeg: nil, jpx: nil, width: w, height: h)
    }
}
