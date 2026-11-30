import AppKit
import PDFKit
import UniformTypeIdentifiers

struct Invoice {
    struct Item { var name: String; var qty: Double; var price: Double; var total: Double? = nil
        var amount: Double { total ?? (qty * price) } }
    var number = "", date = "", due = ""
    var seller: [String] = [], buyer: [String] = []
    var sellerVat = "", buyerVat = "", buyerRef = ""
    var currency = "EUR"
    var items: [Item] = []
    var taxRate: Double = 19
    var payment: [String] = []
    var notes = ""
    // Totals stated in a file (an XML being read); computed ones are used when making an invoice.
    var statedNet: Double? = nil, statedTax: Double? = nil, statedGross: Double? = nil, statedPayable: Double? = nil

    var net: Double { items.reduce(0) { $0 + $1.amount } }
    var tax: Double { (net * taxRate / 100 * 100).rounded() / 100 }
    var gross: Double { net + tax }

    func money(_ v: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = currency
        f.locale = Locale(identifier: "en_US_POSIX")
        f.currencySymbol = ["EUR": "€", "USD": "$", "GBP": "£", "CHF": "CHF "][currency] ?? currency + " "
        return f.string(from: NSNumber(value: v)) ?? String(format: "%.2f %@", v, currency)
    }
}

enum InvoiceOps {
    static var today: String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; return f.string(from: Date())
    }

    static let invoiceOptions: [OptionSpec] = [
        .area("seller", "From (your details)", "Your Company Ltd\nMain Street 1\n10115 Berlin\nGermany", height: 70),
        .text("sellerVat", "Your VAT number", "DE123456789"),
        .area("buyer", "Bill to", "Customer GmbH\nSide Road 2\n80331 Munich\nGermany", height: 70),
        .text("number", "Invoice number", "2026-001"),
        .text("date", "Invoice date", today, placeholder: "YYYY-MM-DD"),
        .number("dueDays", "Payment due in", 14, 0, 120, unit: "days"),
        .area("items", "Items: description; quantity; unit price", "Design work; 10; 85\nWeb hosting (1 year); 1; 120",
              height: 90, hint: "One item per line, parts separated by semicolons."),
        .number("tax", "VAT", 19, 0, 30, step: 0.5, unit: "%"),
        .choice("currency", "Currency", ["EUR", "USD", "GBP", "CHF"]),
        .area("payment", "Payment details", "IBAN DE02 1203 0000 0000 2020 51\nBIC BYLADEM1001", height: 50),
        .area("notes", "Note", "Thank you for your business.", height: 50),
    ]

    static let specs: [Tool: FeatureSpec] = [
        .invoice: FeatureSpec(
            title: "Create invoice", subtitle: "Fill in the details and get a tidy PDF invoice",
            symbol: "doc.text", color: Palette.invoice, categories: [.invoices], accepts: .none, minFiles: 0,
            action: "Create invoice", options: invoiceOptions, run: { c in [try pdf(from: c)] }),
        .invoiceVisual: FeatureSpec(
            title: "Create invoice visually", subtitle: "See the invoice change as you type",
            symbol: "doc.richtext", color: Palette.invoice, categories: [.invoices], accepts: .none, minFiles: 0,
            action: "Save invoice", options: invoiceOptions, livePreview: true, run: { c in [try pdf(from: c)] }),
        .eInvoice: FeatureSpec(
            title: "Create electronic invoice", subtitle: "An EN 16931 e-invoice (CII XML) plus a readable PDF",
            symbol: "doc.badge.gearshape", color: Palette.invoice, categories: [.invoices], accepts: .none,
            minFiles: 0, action: "Create e-invoice",
            options: invoiceOptions + [
                .text("buyerRef", "Buyer reference", "", placeholder: "e.g. Leitweg-ID for German authorities"),
                .info("The XML follows the European standard EN 16931 (UN/CEFACT CII), the format behind XRechnung and ZUGFeRD."),
            ],
            run: eInvoice),
        .pdfToEInvoice: FeatureSpec(
            title: "PDF invoice to e-invoice", subtitle: "Take the e-invoice XML out of a ZUGFeRD or Factur-X PDF",
            symbol: "arrow.down.doc", color: Palette.invoice, categories: [.invoices], action: "Extract",
            options: [.info("ZUGFeRD and Factur-X PDFs carry the e-invoice inside them. This saves it as an XML file, and any other attached files too.")],
            run: pdfToEInvoice),
        .eInvoiceToPDF: FeatureSpec(
            title: "XML e-invoice to PDF", subtitle: "Make an e-invoice (XRechnung, CII or UBL) readable",
            symbol: "doc.text.magnifyingglass", color: Palette.invoice, categories: [.invoices], accepts: .files(["xml"]),
            action: "Create PDF", run: { c in try c.each { f in
                let inv = try read(f)
                let out = c.out(for: f, "")
                try render(inv, to: out)
                return [out]
            } }),
        .eInvoiceValidate: FeatureSpec(
            title: "Validate e-invoice", subtitle: "Check an e-invoice for missing details and wrong sums",
            symbol: "checkmark.seal", color: Palette.invoice, categories: [.invoices], accepts: .files(["xml", "pdf"]),
            action: "Check",
            options: [.info("Checks the required details and that every sum adds up. It is a basic check, not the official XRechnung validator.")],
            run: validate),
    ]

    // MARK: From the options

    static func invoice(from c: FeatureContext) -> Invoice {
        var inv = Invoice()
        inv.seller = lines(c.s("seller")); inv.buyer = lines(c.s("buyer"))
        inv.sellerVat = c.s("sellerVat"); inv.buyerRef = c.s("buyerRef")
        inv.number = c.s("number"); inv.date = c.s("date").isEmpty ? today : c.s("date")
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        if let d = f.date(from: inv.date) {
            inv.due = f.string(from: d.addingTimeInterval(Double(c.i("dueDays")) * 86400))
        }
        inv.items = lines(c.s("items")).compactMap { line in
            let p = line.split(separator: ";", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard let name = p.first, !name.isEmpty else { return nil }
            let qty = p.count > 1 ? Num.parse(p[1]) ?? 1 : 1
            let price = p.count > 2 ? Num.parse(p[2]) ?? 0 : 0
            return Invoice.Item(name: name, qty: qty, price: price)
        }
        inv.taxRate = c.n("tax"); inv.currency = c.s("currency").isEmpty ? "EUR" : c.s("currency")
        inv.payment = lines(c.s("payment")); inv.notes = c.s("notes")
        return inv
    }

    static func lines(_ s: String) -> [String] {
        s.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    static func pdf(from c: FeatureContext) throws -> URL {
        let inv = invoice(from: c)
        if inv.items.isEmpty { throw PDFOpError.message("Add at least one item.") }
        let out = c.out("Invoice \(inv.number)".trimmingCharacters(in: .whitespaces))
        try render(inv, to: out)
        return out
    }

    // MARK: Drawing

    static func render(_ inv: Invoice, to out: URL) throws {
        let page = PaperSize.a4.size
        let m: CGFloat = 56
        let accent = NSColor(srgbRed: 0.16, green: 0.45, blue: 0.48, alpha: 1)
        let w = try PDFWriter(out, info: [kCGPDFContextTitle: "Invoice \(inv.number)"])
        var itemIndex = 0
        var pageNo = 0
        repeat {
            pageNo += 1
            w.page(page) { ctx in
                func text(_ s: String, _ x: CGFloat, _ y: CGFloat, size: CGFloat = 10, bold: Bool = false,
                          colour: NSColor = .black, right: Bool = false) {
                    PDFOps.drawText(s, in: ctx, at: CGPoint(x: x, y: y),
                                    font: bold ? NSFont.boldSystemFont(ofSize: size) : NSFont.systemFont(ofSize: size),
                                    color: colour, anchor: CGPoint(x: right ? 1 : 0, y: 0.5))
                }
                var y = page.height - m
                if pageNo == 1 {
                    text(inv.seller.first ?? "", m, y, size: 16, bold: true, colour: accent)
                    var sy = y - 18
                    for l in inv.seller.dropFirst() { text(l, m, sy, size: 9, colour: .darkGray); sy -= 12 }
                    if !inv.sellerVat.isEmpty { text("VAT no. \(inv.sellerVat)", m, sy, size: 9, colour: .darkGray) }
                    text("INVOICE", page.width - m, y, size: 22, bold: true, colour: accent, right: true)
                    var ry = y - 26
                    for (k, v) in [("Invoice no.", inv.number), ("Date", inv.date), ("Due", inv.due)] where !v.isEmpty {
                        text(k, page.width - m - 110, ry, size: 9, colour: .gray)
                        text(v, page.width - m, ry, size: 9, right: true); ry -= 13
                    }
                    if !inv.buyerRef.isEmpty {
                        text("Reference", page.width - m - 110, ry, size: 9, colour: .gray)
                        text(inv.buyerRef, page.width - m, ry, size: 9, right: true)
                    }
                    y -= 120
                    text("BILL TO", m, y, size: 8, bold: true, colour: .gray)
                    y -= 15
                    for (k, l) in inv.buyer.enumerated() { text(l, m, y, size: k == 0 ? 11 : 10, bold: k == 0); y -= 13 }
                    y -= 26
                } else {
                    text("Invoice \(inv.number) – page \(pageNo)", m, y, size: 9, colour: .gray)
                    y -= 30
                }
                // table header
                let cols: [CGFloat] = [m, page.width - m - 230, page.width - m - 120, page.width - m]
                ctx.setFillColor(accent.withAlphaComponent(0.1).cgColor)
                ctx.fill(CGRect(x: m - 6, y: y - 9, width: page.width - 2 * m + 12, height: 20))
                text("Description", cols[0], y, size: 9, bold: true)
                text("Qty", cols[1], y, size: 9, bold: true, right: true)
                text("Unit price", cols[2], y, size: 9, bold: true, right: true)
                text("Amount", cols[3], y, size: 9, bold: true, right: true)
                y -= 24
                while itemIndex < inv.items.count && y > m + 150 {
                    let it = inv.items[itemIndex]
                    text(String(it.name.prefix(60)), cols[0], y)
                    text(Num.text(it.qty), cols[1], y, right: true)
                    text(inv.money(it.price), cols[2], y, right: true)
                    text(inv.money(it.amount), cols[3], y, right: true)
                    ctx.setStrokeColor(CGColor(gray: 0.88, alpha: 1)); ctx.setLineWidth(0.5)
                    ctx.move(to: CGPoint(x: m - 6, y: y - 10)); ctx.addLine(to: CGPoint(x: page.width - m + 6, y: y - 10)); ctx.strokePath()
                    y -= 22; itemIndex += 1
                }
                if itemIndex >= inv.items.count {
                    y -= 8
                    let net = inv.statedNet ?? inv.net, tax = inv.statedTax ?? inv.tax, gross = inv.statedGross ?? inv.gross
                    for (k, v, bold) in [("Net amount", net, false), ("VAT \(Num.text(inv.taxRate))%", tax, false),
                                         ("Total", gross, true)] {
                        text(k, cols[2] - 30, y, size: bold ? 12 : 10, bold: bold, right: true)
                        text(inv.money(v), cols[3], y, size: bold ? 12 : 10, bold: bold, right: true)
                        y -= bold ? 22 : 16
                    }
                    y -= 20
                    if !inv.payment.isEmpty {
                        text("PAYMENT", m, y, size: 8, bold: true, colour: .gray); y -= 14
                        for l in inv.payment { text(l, m, y, size: 9); y -= 12 }
                        y -= 10
                    }
                    if !inv.notes.isEmpty { text(inv.notes, m, y, size: 9, colour: .darkGray) }
                }
            }
        } while itemIndex < inv.items.count
        w.close()
    }

    // MARK: Electronic invoice (CII)

    static func country(_ line: String) -> String {
        let map = ["germany": "DE", "deutschland": "DE", "france": "FR", "austria": "AT", "österreich": "AT",
                   "switzerland": "CH", "schweiz": "CH", "united kingdom": "GB", "uk": "GB", "united states": "US",
                   "usa": "US", "netherlands": "NL", "spain": "ES", "italy": "IT", "belgium": "BE", "poland": "PL",
                   "denmark": "DK", "sweden": "SE", "ireland": "IE", "luxembourg": "LU", "portugal": "PT"]
        let l = line.lowercased().trimmingCharacters(in: .whitespaces)
        if let c = map[l] { return c }
        if l.count == 2 { return l.uppercased() }
        return ""
    }

    /// name, street, postcode+city, country from address lines.
    static func address(_ lines: [String]) -> (name: String, street: String, zip: String, city: String, country: String) {
        let name = lines.first ?? ""
        var rest = Array(lines.dropFirst())
        var cc = ""
        if let last = rest.last, !country(last).isEmpty { cc = country(last); rest.removeLast() }
        var zip = "", city = "", street = ""
        if let zc = rest.last {
            let parts = zc.split(separator: " ", maxSplits: 1).map(String.init)
            if parts.count == 2, parts[0].contains(where: \.isNumber) { zip = parts[0]; city = parts[1]; rest.removeLast() }
            else if rest.count > 1 { city = zc; rest.removeLast() }
        }
        street = rest.joined(separator: ", ")
        return (name, street, zip, city, cc.isEmpty ? "DE" : cc)
    }

    static func ciiXML(_ inv: Invoice) -> String {
        let e = XML.escape
        let amt = { (v: Double) in String(format: "%.2f", v) }
        let d102 = { (s: String) in s.replacingOccurrences(of: "-", with: "") }
        func party(_ tag: String, _ lines: [String], vat: String) -> String {
            let a = address(lines)
            var s = "<ram:\(tag)><ram:Name>\(e(a.name))</ram:Name><ram:PostalTradeAddress>"
            if !a.zip.isEmpty { s += "<ram:PostcodeCode>\(e(a.zip))</ram:PostcodeCode>" }
            if !a.street.isEmpty { s += "<ram:LineOne>\(e(a.street))</ram:LineOne>" }
            if !a.city.isEmpty { s += "<ram:CityName>\(e(a.city))</ram:CityName>" }
            s += "<ram:CountryID>\(a.country)</ram:CountryID></ram:PostalTradeAddress>"
            if !vat.isEmpty { s += "<ram:SpecifiedTaxRegistration><ram:ID schemeID=\"VA\">\(e(vat))</ram:ID></ram:SpecifiedTaxRegistration>" }
            return s + "</ram:\(tag)>"
        }
        let cat = inv.taxRate > 0 ? "S" : "Z"
        var x = """
        <?xml version="1.0" encoding="UTF-8"?>
        <rsm:CrossIndustryInvoice xmlns:rsm="urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100" xmlns:ram="urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100" xmlns:udt="urn:un:unece:uncefact:data:standard:UnqualifiedDataType:100" xmlns:qdt="urn:un:unece:uncefact:data:standard:QualifiedDataType:100">
        <rsm:ExchangedDocumentContext><ram:GuidelineSpecifiedDocumentContextParameter><ram:ID>urn:cen.eu:en16931:2017</ram:ID></ram:GuidelineSpecifiedDocumentContextParameter></rsm:ExchangedDocumentContext>
        <rsm:ExchangedDocument><ram:ID>\(e(inv.number))</ram:ID><ram:TypeCode>380</ram:TypeCode><ram:IssueDateTime><udt:DateTimeString format="102">\(d102(inv.date))</udt:DateTimeString></ram:IssueDateTime>
        """
        if !inv.notes.isEmpty { x += "<ram:IncludedNote><ram:Content>\(e(inv.notes))</ram:Content></ram:IncludedNote>" }
        x += "</rsm:ExchangedDocument>\n<rsm:SupplyChainTradeTransaction>\n"
        for (k, it) in inv.items.enumerated() {
            x += """
            <ram:IncludedSupplyChainTradeLineItem><ram:AssociatedDocumentLineDocument><ram:LineID>\(k + 1)</ram:LineID></ram:AssociatedDocumentLineDocument><ram:SpecifiedTradeProduct><ram:Name>\(e(it.name))</ram:Name></ram:SpecifiedTradeProduct><ram:SpecifiedLineTradeAgreement><ram:NetPriceProductTradePrice><ram:ChargeAmount>\(amt(it.price))</ram:ChargeAmount></ram:NetPriceProductTradePrice></ram:SpecifiedLineTradeAgreement><ram:SpecifiedLineTradeDelivery><ram:BilledQuantity unitCode="C62">\(Num.text(it.qty))</ram:BilledQuantity></ram:SpecifiedLineTradeDelivery><ram:SpecifiedLineTradeSettlement><ram:ApplicableTradeTax><ram:TypeCode>VAT</ram:TypeCode><ram:CategoryCode>\(cat)</ram:CategoryCode><ram:RateApplicablePercent>\(Num.text(inv.taxRate))</ram:RateApplicablePercent></ram:ApplicableTradeTax><ram:SpecifiedTradeSettlementLineMonetarySummation><ram:LineTotalAmount>\(amt(it.amount))</ram:LineTotalAmount></ram:SpecifiedTradeSettlementLineMonetarySummation></ram:SpecifiedLineTradeSettlement></ram:IncludedSupplyChainTradeLineItem>

            """
        }
        x += "<ram:ApplicableHeaderTradeAgreement>"
        if !inv.buyerRef.isEmpty { x += "<ram:BuyerReference>\(e(inv.buyerRef))</ram:BuyerReference>" }
        x += party("SellerTradeParty", inv.seller, vat: inv.sellerVat) + party("BuyerTradeParty", inv.buyer, vat: inv.buyerVat)
        x += "</ram:ApplicableHeaderTradeAgreement>\n<ram:ApplicableHeaderTradeDelivery/>\n<ram:ApplicableHeaderTradeSettlement>"
        x += "<ram:InvoiceCurrencyCode>\(inv.currency)</ram:InvoiceCurrencyCode>"
        if let iban = inv.payment.first(where: { $0.uppercased().hasPrefix("IBAN") }) {
            let id = iban.dropFirst(4).filter { !$0.isWhitespace && $0 != ":" }
            x += "<ram:SpecifiedTradeSettlementPaymentMeans><ram:TypeCode>58</ram:TypeCode><ram:PayeePartyCreditorFinancialAccount><ram:IBANID>\(e(String(id)))</ram:IBANID></ram:PayeePartyCreditorFinancialAccount></ram:SpecifiedTradeSettlementPaymentMeans>"
        }
        x += "<ram:ApplicableTradeTax><ram:CalculatedAmount>\(amt(inv.tax))</ram:CalculatedAmount><ram:TypeCode>VAT</ram:TypeCode>"
        if cat == "Z" { x += "<ram:ExemptionReason>Zero rated</ram:ExemptionReason>" }
        x += "<ram:BasisAmount>\(amt(inv.net))</ram:BasisAmount><ram:CategoryCode>\(cat)</ram:CategoryCode><ram:RateApplicablePercent>\(Num.text(inv.taxRate))</ram:RateApplicablePercent></ram:ApplicableTradeTax>"
        if !inv.due.isEmpty {
            x += "<ram:SpecifiedTradePaymentTerms><ram:DueDateDateTime><udt:DateTimeString format=\"102\">\(d102(inv.due))</udt:DateTimeString></ram:DueDateDateTime></ram:SpecifiedTradePaymentTerms>"
        }
        x += "<ram:SpecifiedTradeSettlementHeaderMonetarySummation><ram:LineTotalAmount>\(amt(inv.net))</ram:LineTotalAmount><ram:TaxBasisTotalAmount>\(amt(inv.net))</ram:TaxBasisTotalAmount><ram:TaxTotalAmount currencyID=\"\(inv.currency)\">\(amt(inv.tax))</ram:TaxTotalAmount><ram:GrandTotalAmount>\(amt(inv.gross))</ram:GrandTotalAmount><ram:DuePayableAmount>\(amt(inv.gross))</ram:DuePayableAmount></ram:SpecifiedTradeSettlementHeaderMonetarySummation>"
        x += "</ram:ApplicableHeaderTradeSettlement>\n</rsm:SupplyChainTradeTransaction>\n</rsm:CrossIndustryInvoice>\n"
        return x
    }

    static func eInvoice(_ c: FeatureContext) throws -> [URL] {
        let inv = invoice(from: c)
        if inv.items.isEmpty { throw PDFOpError.message("Add at least one item.") }
        if inv.number.isEmpty { throw PDFOpError.message("An e-invoice needs an invoice number.") }
        let base = "Invoice \(inv.number)"
        let xml = c.out(base, "xml")
        try Data(ciiXML(inv).utf8).write(to: xml)
        let pdf = c.out(base)
        try render(inv, to: pdf)
        c.report = checks(inv).map(\.line).joined(separator: "\n")
        return [xml, pdf]
    }

    // MARK: Reading e-invoices

    static func read(_ url: URL) throws -> Invoice {
        let doc = try XML.load(url)
        guard let root = doc.rootElement() else { throw PDFOpError.message("The file is empty.") }
        let name = root.localName ?? ""
        if name == "CrossIndustryInvoice" { return readCII(root) }
        if name == "Invoice" || name == "CreditNote" { return readUBL(root) }
        throw PDFOpError.message("“\(url.lastPathComponent)” isn't a CII or UBL e-invoice.")
    }

    static func num(_ s: String) -> Double? { Num.parse(s) }

    static func readCII(_ r: XMLNode) -> Invoice {
        var inv = Invoice()
        let t = { (p: String) in XML.text(r, p) }
        inv.number = t("ExchangedDocument/ID")
        inv.date = dateText(t("ExchangedDocument/IssueDateTime/DateTimeString"))
        inv.notes = XML.nodes(r, "ExchangedDocument/IncludedNote/Content").compactMap(\.stringValue).joined(separator: " ")
        let agreement = "SupplyChainTradeTransaction/ApplicableHeaderTradeAgreement/"
        func party(_ tag: String) -> [String] {
            let p = agreement + tag + "/"
            return [t(p + "Name"), t(p + "PostalTradeAddress/LineOne"),
                    [t(p + "PostalTradeAddress/PostcodeCode"), t(p + "PostalTradeAddress/CityName")].filter { !$0.isEmpty }.joined(separator: " "),
                    t(p + "PostalTradeAddress/CountryID")].filter { !$0.isEmpty }
        }
        inv.seller = party("SellerTradeParty"); inv.buyer = party("BuyerTradeParty")
        inv.sellerVat = t(agreement + "SellerTradeParty/SpecifiedTaxRegistration/ID")
        inv.buyerRef = t(agreement + "BuyerReference")
        let settle = "SupplyChainTradeTransaction/ApplicableHeaderTradeSettlement/"
        inv.currency = t(settle + "InvoiceCurrencyCode").isEmpty ? "EUR" : t(settle + "InvoiceCurrencyCode")
        inv.due = dateText(t(settle + "SpecifiedTradePaymentTerms/DueDateDateTime/DateTimeString"))
        inv.taxRate = num(t(settle + "ApplicableTradeTax/RateApplicablePercent")) ?? 0
        let iban = t(settle + "SpecifiedTradeSettlementPaymentMeans/PayeePartyCreditorFinancialAccount/IBANID")
        if !iban.isEmpty { inv.payment = ["IBAN \(iban)"] }
        let sum = settle + "SpecifiedTradeSettlementHeaderMonetarySummation/"
        inv.statedNet = num(t(sum + "TaxBasisTotalAmount")) ?? num(t(sum + "LineTotalAmount"))
        inv.statedTax = num(t(sum + "TaxTotalAmount"))
        inv.statedGross = num(t(sum + "GrandTotalAmount"))
        inv.statedPayable = num(t(sum + "DuePayableAmount"))
        for line in XML.nodes(r, "SupplyChainTradeTransaction/IncludedSupplyChainTradeLineItem") {
            let lt = { (p: String) in XML.text(line, p) }
            inv.items.append(Invoice.Item(
                name: lt("SpecifiedTradeProduct/Name"),
                qty: num(lt("SpecifiedLineTradeDelivery/BilledQuantity")) ?? 0,
                price: num(lt("SpecifiedLineTradeAgreement/NetPriceProductTradePrice/ChargeAmount")) ?? 0,
                total: num(lt("SpecifiedLineTradeSettlement/SpecifiedTradeSettlementLineMonetarySummation/LineTotalAmount"))))
        }
        return inv
    }

    static func readUBL(_ r: XMLNode) -> Invoice {
        var inv = Invoice()
        let t = { (p: String) in XML.text(r, p) }
        inv.number = t("ID"); inv.date = t("IssueDate"); inv.due = t("DueDate")
        inv.currency = t("DocumentCurrencyCode").isEmpty ? "EUR" : t("DocumentCurrencyCode")
        inv.notes = t("Note"); inv.buyerRef = t("BuyerReference")
        func party(_ tag: String) -> [String] {
            let p = tag + "/Party/"
            let name = t(p + "PartyLegalEntity/RegistrationName").isEmpty ? t(p + "PartyName/Name") : t(p + "PartyLegalEntity/RegistrationName")
            return [name, t(p + "PostalAddress/StreetName"),
                    [t(p + "PostalAddress/PostalZone"), t(p + "PostalAddress/CityName")].filter { !$0.isEmpty }.joined(separator: " "),
                    t(p + "PostalAddress/Country/IdentificationCode")].filter { !$0.isEmpty }
        }
        inv.seller = party("AccountingSupplierParty"); inv.buyer = party("AccountingCustomerParty")
        inv.sellerVat = t("AccountingSupplierParty/Party/PartyTaxScheme/CompanyID")
        let iban = t("PaymentMeans/PayeeFinancialAccount/ID")
        if !iban.isEmpty { inv.payment = ["IBAN \(iban)"] }
        inv.taxRate = num(t("TaxTotal/TaxSubtotal/TaxCategory/Percent")) ?? 0
        inv.statedTax = num(t("TaxTotal/TaxAmount"))
        inv.statedNet = num(t("LegalMonetaryTotal/TaxExclusiveAmount"))
        inv.statedGross = num(t("LegalMonetaryTotal/TaxInclusiveAmount"))
        inv.statedPayable = num(t("LegalMonetaryTotal/PayableAmount"))
        for line in XML.nodes(r, "InvoiceLine") + XML.nodes(r, "CreditNoteLine") {
            let lt = { (p: String) in XML.text(line, p) }
            inv.items.append(Invoice.Item(
                name: lt("Item/Name"),
                qty: num(lt("InvoicedQuantity")) ?? num(lt("CreditedQuantity")) ?? 0,
                price: num(lt("Price/PriceAmount")) ?? 0,
                total: num(lt("LineExtensionAmount"))))
        }
        return inv
    }

    static func dateText(_ s: String) -> String {
        guard s.count == 8, s.allSatisfy(\.isNumber) else { return s }
        let a = Array(s)
        return "\(String(a[0..<4]))-\(String(a[4..<6]))-\(String(a[6..<8]))"
    }

    // MARK: Checking

    struct Check { var ok: Bool?; var text: String
        var line: String { (ok == true ? "✓ " : ok == false ? "✗ " : "⚠︎ ") + text } }

    static func checks(_ inv: Invoice) -> [Check] {
        var r: [Check] = []
        func need(_ v: String, _ what: String) { r.append(Check(ok: !v.isEmpty, text: v.isEmpty ? "\(what) is missing" : "\(what): \(v)")) }
        need(inv.number, "Invoice number")
        need(inv.date, "Invoice date")
        need(inv.seller.first ?? "", "Seller name")
        r.append(Check(ok: inv.seller.count >= 3, text: inv.seller.count >= 3 ? "Seller address given" : "Seller address is incomplete"))
        need(inv.buyer.first ?? "", "Buyer name")
        r.append(Check(ok: inv.buyer.count >= 3, text: inv.buyer.count >= 3 ? "Buyer address given" : "Buyer address is incomplete"))
        need(inv.currency, "Currency")
        r.append(Check(ok: !inv.sellerVat.isEmpty ? true : nil,
                       text: inv.sellerVat.isEmpty ? "No seller VAT number (needed in most cases)" : "Seller VAT number: \(inv.sellerVat)"))
        r.append(Check(ok: inv.items.isEmpty ? false : true, text: "\(inv.items.count) item line\(inv.items.count == 1 ? "" : "s")"))
        for (k, it) in inv.items.enumerated() {
            if let total = it.total, abs(total - it.qty * it.price) > 0.011 {
                r.append(Check(ok: false, text: "Line \(k + 1): \(Num.text(it.qty)) × \(inv.money(it.price)) isn't \(inv.money(total))"))
            }
            if it.name.isEmpty { r.append(Check(ok: false, text: "Line \(k + 1) has no description")) }
        }
        let sum = inv.items.reduce(0) { $0 + $1.amount }
        if let net = inv.statedNet {
            r.append(Check(ok: abs(net - sum) < 0.011, text: abs(net - sum) < 0.011 ? "Net total \(inv.money(net)) matches the lines"
                                                                                    : "Net total \(inv.money(net)) but the lines add up to \(inv.money(sum))"))
        }
        let net = inv.statedNet ?? sum
        let expectTax = (net * inv.taxRate / 100 * 100).rounded() / 100
        if let tax = inv.statedTax {
            r.append(Check(ok: abs(tax - expectTax) < 0.011, text: abs(tax - expectTax) < 0.011
                ? "VAT \(inv.money(tax)) is \(Num.text(inv.taxRate))% of the net total"
                : "VAT is \(inv.money(tax)) but \(Num.text(inv.taxRate))% of \(inv.money(net)) is \(inv.money(expectTax))"))
        }
        if let gross = inv.statedGross {
            let tax = inv.statedTax ?? expectTax
            r.append(Check(ok: abs(gross - (net + tax)) < 0.011, text: abs(gross - (net + tax)) < 0.011
                ? "Total \(inv.money(gross)) = net + VAT" : "Total \(inv.money(gross)) isn't net + VAT (\(inv.money(net + tax)))"))
        }
        r.append(Check(ok: inv.buyerRef.isEmpty ? nil : true,
                       text: inv.buyerRef.isEmpty ? "No buyer reference (XRechnung for German authorities needs one)" : "Buyer reference: \(inv.buyerRef)"))
        r.append(Check(ok: inv.due.isEmpty && inv.payment.isEmpty ? nil : true,
                       text: inv.due.isEmpty ? "No due date" : "Due date: \(inv.due)"))
        return r
    }

    static func validate(_ c: FeatureContext) throws -> [URL] {
        var out: [String] = []
        for f in c.files {
            out.append("— \(f.lastPathComponent) —")
            var xmlURL = f
            if PDFOps.isPDF(f) {
                let dir = Temp.dir("einv")
                let found = try PDFStructure.attachments(f).filter { $0.name.lowercased().hasSuffix(".xml") }
                guard let first = found.first else { out.append("✗ This PDF carries no e-invoice XML."); continue }
                xmlURL = dir.appendingPathComponent(first.name)
                try first.data.write(to: xmlURL)
                out.append("Found “\(first.name)” inside the PDF.")
            }
            do {
                let inv = try read(xmlURL)
                let list = checks(inv)
                out += list.map(\.line)
                let bad = list.filter { $0.ok == false }.count
                out.append(bad == 0 ? "Result: no errors found." : "Result: \(bad) problem\(bad == 1 ? "" : "s") found.")
            } catch {
                out.append("✗ \(error.localizedDescription)")
            }
            out.append("")
        }
        c.report = out.joined(separator: "\n")
        return []
    }

    static func pdfToEInvoice(_ c: FeatureContext) throws -> [URL] {
        var outs: [URL] = []
        var notes: [String] = []
        for f in c.files {
            let files = try PDFStructure.attachments(f)
            if files.isEmpty { notes.append("“\(f.lastPathComponent)” has no e-invoice or attachments inside."); continue }
            for a in files {
                let ext = (a.name as NSString).pathExtension
                let out = c.out(PDFOps.baseName(f) + " - " + (a.name as NSString).deletingPathExtension, ext.isEmpty ? "xml" : ext)
                try a.data.write(to: out); outs.append(out)
                notes.append("Saved “\(out.lastPathComponent)” from \(f.lastPathComponent).")
            }
        }
        c.report = notes.joined(separator: "\n")
        if outs.isEmpty { throw PDFOpError.message(notes.first ?? "Nothing found.") }
        return outs
    }
}
