import AppKit

/// The wording and line icons of the tool lists, as in the reference pictures (reference/picture-1…16):
/// a two-line description on "All tools" and a shorter one-line description on each group's page.
extension Tool {
    /// Second line on the "All tools" page (picture-1).
    var listSubtitle: String {
        let all: [Tool: String] = [
            .imagesToPDF: "Turn photos and scans into a PDF", .createPDF: "Documents, pictures and more into PDF",
            .writePDF: "Type a letter or note, save as PDF", .cameraPDF: "Photograph papers with Mac or iPhone",
            .straighten: "Find the paper, crop and square it", .webToPDF: "Save any web page as a PDF",
            .collage: "Arrange several photos on one page", .card: "A folded greeting card ready to print",
            .formCreate: "Fillable text boxes, ticks and lists", .jobApplication: "Cover page, letter, CV and certificates",
            .qrCode: "Turn a link or text into a QR code",
            .invoice: "Fill in details, get a tidy PDF", .invoiceVisual: "See the invoice change as you type",
            .eInvoice: "EN 16931 CII XML plus readable PDF", .pdfToEInvoice: "Extract XML from ZUGFeRD / Factur-X",
            .eInvoiceToPDF: "XRechnung, CII or UBL made readable", .eInvoiceValidate: "Check for missing details and sums",
            .watermark: "Stamp text like DRAFT on every page", .pageNumbers: "Number pages at the top or bottom",
            .metadata: "Change title, author and keywords", .editPDF: "Add text, shapes, cover up parts",
            .annotate: "Highlight, underline, add notes", .fillForm: "Type into forms and save them",
        ]
        return all[self] ?? shortSubtitle(in: categories.first ?? .all)
    }

    /// The one-line description on a group's page (pictures 2–12).
    func shortSubtitle(in category: ToolCategory) -> String {
        if self == .imagesToPDF { return category == .convertTo ? "Photos and scans" : "Photos and scans into a PDF" }
        let short: [Tool: String] = [
            // Create
            .createPDF: "Documents, pictures and more", .writePDF: "Type a letter or note", .cameraPDF: "Mac or iPhone camera",
            .straighten: "Find, crop and square paper", .webToPDF: "Save any web page", .collage: "Several photos on one page",
            .card: "Folded greeting card", .formCreate: "Fillable fields and tick boxes", .jobApplication: "Cover, letter, CV, certificates",
            .qrCode: "From a link or text",
            // Invoices
            .invoice: "Fill in details, get a PDF", .invoiceVisual: "See it change as you type", .eInvoice: "EN 16931 CII XML + PDF",
            .pdfToEInvoice: "Extract ZUGFeRD / Factur-X XML", .eInvoiceToPDF: "XRechnung, CII or UBL",
            .eInvoiceValidate: "Missing details and wrong sums",
            // Edit
            .watermark: "Stamp text like DRAFT", .pageNumbers: "Top or bottom of pages", .metadata: "Title, author, keywords",
            .editPDF: "Text, shapes, cover up", .annotate: "Highlight, underline, notes", .fillForm: "Type into forms and save",
            .makeFillable: "Lines and boxes into fields", .overlay: "Lay one PDF over another", .crop: "Trim margins and edges",
            .pageSize: "A4, A3, Letter and more", .pdfInfo: "Pages, fonts, security",
            // Organize
            .merge: "Join PDFs and pictures", .split: "Single pages or parts", .organize: "Reorder, rotate, delete",
            .extract: "Chosen pages as a new PDF", .remove: "Take unwanted pages out", .rotate: "Quarter or half turn",
            .assemble: "Pages from several PDFs", .nUp: "2, 4, 6, 9 or 16 per sheet", .printPDF: "Send to your printer",
            .booklet: "Print, fold and staple", .poster: "One page, several sheets", .halve: "Cut double-page scans",
            .bookmarks: "Clickable table of contents", .extractImages: "Save pictures inside a PDF", .copyText: "Select and copy text",
            // Optimize & repair
            .compress: "Smaller for e-mail and upload", .grayscale: "Colour pages to black and white", .invert: "White text on black",
            .webOptimize: "Opens quickly online", .ocr: "Make scans searchable", .repair: "Rescue a damaged PDF",
            .rasterize: "Every page into a picture", .flatten: "Merge form entries into page",
            // Security & privacy
            .protect: "Require a password", .unlock: "Remove a password you own", .sign: "Draw or type a signature",
            .redact: "Black out private text", .stripMetadata: "Author, title, dates", .passwordGen: "Strong random passwords",
            // View & check
            .viewPDF: "Read PDFs and other files", .compare: "What changed between versions", .searchPDFs: "Words across many PDFs",
            .checkPDFA: "Ready for long-term archiving", .verifySignatures: "Signatures and changes",
            // Convert to PDF
            .wordToPDF: "DOC and DOCX documents", .powerPointToPDF: "Presentations", .excelToPDF: "Spreadsheets",
            .jpgToPDF: "JPEG photos", .pngToPDF: "PNG pictures", .webpToPDF: "WebP pictures", .heicToPDF: "iPhone photos",
            .svgToPDF: "Vector drawings", .tiffToPDF: "TIFF pictures, all frames", .docxToPDF: "Word documents",
            .pptxToPDF: "PowerPoint presentations", .xlsxToPDF: "Excel spreadsheets", .docToPDF: "Older Word documents",
            .pptToPDF: "Older PowerPoint files", .xlsToPDF: "Older Excel files", .odtToPDF: "OpenDocument text",
            .odgToPDF: "OpenDocument drawings", .odsToPDF: "OpenDocument spreadsheets", .odpToPDF: "OpenDocument presentations",
            .textToPDF: "Plain text files", .rtfToPDF: "Rich text documents", .epubToPDF: "E-books", .psToPDF: "PostScript files",
            .markdownToPDF: "Notes, nicely set", .pubToPDF: "Publisher files", .emlToPDF: "Saved e-mails",
            .htmlToPDF: "Saved web pages", .publisherToPDF: "Publisher files", .convertToPDF: "Any supported file, one step",
            // Convert from PDF
            .pdfToImages: "Every page as PNG or JPEG", .extractText: "All text as plain text", .convertFromPDF: "Pick any format",
            .pdfToWord: "Editable documents", .pdfToPowerPoint: "One slide per page", .pdfToExcel: "Tables into a spreadsheet",
            .pdfToJPG: "Every page as JPG", .pdfToPNG: "Every page as PNG", .pdfToSVG: "Every page as SVG",
            .pdfToTIFF: "All pages in one TIFF", .pdfToDOCX: "Word documents", .pdfToPPTX: "PowerPoint slides",
            .pdfToXLSX: "Excel sheets", .pdfToODT: "OpenDocument text", .pdfToODS: "OpenDocument sheets",
            .pdfToODP: "OpenDocument slides", .pdfToRTF: "Rich text", .pdfToEPUB: "An e-book", .pdfToHTML: "A web page",
            .pdfToMarkdown: "Text with headings",
            // Convert images
            .compressImages: "Smaller for e-mail and web", .heicToJPG: "iPhone photos to JPG", .heicToPNG: "iPhone photos to PNG",
            .webpToJPG: "WebP pictures to JPG", .webpToPNG: "WebP pictures to PNG", .svgToJPG: "Vector drawings to JPG",
            .svgToPNG: "Transparent background",
            // Desktop
            .printMenu: "Print to PDF from any app",
        ]
        return short[self] ?? subtitle
    }

    /// A thin outline icon for the lists, like the reference's line icons.
    var lineSymbol: String {
        let map: [Tool: String] = [
            .merge: "rectangle.3.group", .split: "scissors", .organize: "square.grid.2x2", .extract: "doc.badge.arrow.up",
            .remove: "trash", .rotate: "arrow.clockwise", .compress: "arrow.down.right.and.arrow.up.left",
            .imagesToPDF: "photo.on.rectangle", .pdfToImages: "photo", .extractText: "doc.text", .protect: "lock",
            .unlock: "lock.open", .watermark: "stamp", .pageNumbers: "number", .metadata: "info.circle",
            .createPDF: "doc.badge.plus", .writePDF: "square.and.pencil", .cameraPDF: "camera", .straighten: "viewfinder",
            .webToPDF: "globe", .collage: "square.grid.2x2", .card: "envelope.open", .formCreate: "checklist",
            .jobApplication: "briefcase", .qrCode: "qrcode",
            .invoice: "dollarsign.square", .invoiceVisual: "doc.text.image", .eInvoice: "doc.badge.gearshape",
            .pdfToEInvoice: "arrow.down.doc", .eInvoiceToPDF: "doc.text.magnifyingglass", .eInvoiceValidate: "checkmark.circle",
            .editPDF: "pencil", .annotate: "signature", .fillForm: "character.cursor.ibeam", .makeFillable: "rectangle.and.pencil.and.ellipsis",
            .overlay: "square.2.layers.3d", .crop: "crop", .pageSize: "arrow.up.left.and.arrow.down.right", .pdfInfo: "doc.plaintext",
            .assemble: "square.stack.3d.up", .nUp: "square.grid.2x2", .printPDF: "printer", .booklet: "book",
            .poster: "viewfinder", .halve: "rectangle.split.2x1", .bookmarks: "bookmark", .extractImages: "photo.on.rectangle.angled",
            .copyText: "doc.on.doc", .grayscale: "circle.lefthalf.filled", .invert: "circle.righthalf.filled",
            .webOptimize: "bolt", .ocr: "text.viewfinder", .repair: "wrench.adjustable", .rasterize: "squareshape.split.3x3",
            .flatten: "square.3.layers.3d", .sign: "signature", .redact: "rectangle.inset.filled", .stripMetadata: "eye.slash",
            .passwordGen: "key", .viewPDF: "doc.viewfinder", .compare: "arrow.left.arrow.right", .searchPDFs: "doc.text.magnifyingglass",
            .checkPDFA: "archivebox", .verifySignatures: "checkmark.shield", .printMenu: "printer",
            .convertToPDF: "wand.and.stars", .convertFromPDF: "arrow.up.doc", .compressImages: "arrow.down.right.and.arrow.up.left",
            .htmlToPDF: "chevron.left.forwardslash.chevron.right", .pdfToHTML: "chevron.left.forwardslash.chevron.right",
            .markdownToPDF: "number", .pdfToMarkdown: "number", .emlToPDF: "envelope", .epubToPDF: "book", .pdfToEPUB: "book",
        ]
        if let s = map[self] {
            if NSImage(systemSymbolName: s, accessibilityDescription: nil) != nil { return s }
            // An older or newer macOS may lack a symbol; use a close one that exists.
            let similar = ["stamp": "seal", "wrench.adjustable": "wrench", "doc.text.image": "doc.richtext",
                           "checklist": "list.bullet", "viewfinder": "camera.viewfinder"]
            if let alt = similar[s], NSImage(systemSymbolName: alt, accessibilityDescription: nil) != nil { return alt }
            return "doc"
        }
        let name = title.lowercased()
        if name.contains("word") || name.contains("doc") || name.contains("odt") || name.contains("rtf") || name.contains("text") { return "doc.text" }
        if name.contains("powerpoint") || name.contains("ppt") || name.contains("odp") || name.contains("pps") { return "play.rectangle" }
        if name.contains("excel") || name.contains("xls") || name.contains("ods") { return "tablecells" }
        if name.contains("publisher") || name.contains("pub") { return "newspaper" }
        if name.contains("svg") || name.contains("odg") { return "scribble.variable" }
        if name.contains("tiff") { return "square.stack" }
        if categories.contains(.images) { return "arrow.triangle.2.circlepath" }
        if name.contains("jpg") || name.contains("png") || name.contains("webp") || name.contains("heic") { return "photo" }
        if name.contains("ps ") { return "doc.plaintext" }
        let base = symbol.hasSuffix(".fill") ? String(symbol.dropLast(5)) : symbol
        return NSImage(systemSymbolName: base, accessibilityDescription: nil) == nil ? symbol : base
    }
}

extension ToolCategory {
    /// The line under a group's title (pictures 2–12).
    func intro(count: Int) -> String {
        "\(count) \(self == .convertTo ? "converters" : "tools"). Add your files, save the result. Nothing is uploaded."
    }

    var lineSymbol: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .create: return "doc.badge.plus"
        case .invoices: return "dollarsign.square"
        case .edit: return "pencil"
        case .organize: return "doc.on.doc"
        case .optimize: return "wrench.adjustable"
        case .security: return "shield"
        case .view: return "eye"
        case .convertTo: return "arrow.right.doc.on.clipboard"
        case .convertFrom: return "arrow.up.doc"
        case .images: return "photo"
        case .desktop: return "desktopcomputer"
        }
    }
}
