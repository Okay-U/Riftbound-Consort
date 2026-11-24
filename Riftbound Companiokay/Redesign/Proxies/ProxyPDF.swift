//
//  ProxyPDF.swift
//  Riftbound Companiokay
//
//  Proxy sheets as a PDF (Okay 2026-11-24, format after piltoverarchive.com/proxies): cards at 63 × 88 mm,
//  three by three on A4 or US Letter with 2 mm of white between them, the grid centred, grey cut marks in the
//  margin at every card edge and nothing printed on the cards. Riot's JPEGs go in unchanged; a landscape picture (the
//  battlefields) is turned a quarter to the left, as on the printed card. A small writer of its own: the
//  Android app writes the same file, whose PdfDocument would store every picture losslessly (~1.5 MB a card).
//  Foundation only, so tools/check-proxies builds it on the Mac.
//

import Foundation

/// The sheet's paper, portrait.
nonisolated enum ProxyPaper: String, CaseIterable, Identifiable, Sendable {
    case a4, letter

    var id: String { rawValue }
    var label: String { self == .a4 ? "A4" : "Letter" }
    /// Width and height in millimetres.
    var size: (width: Double, height: Double) { self == .a4 ? (210, 297) : (215.9, 279.4) }

    /// Regions that print on US Letter (CLDR's paper size data); A4 everywhere else.
    private static let letterRegions: Set<String> = ["BZ", "CA", "CL", "CO", "CR", "GT", "MX", "NI", "PA", "PH", "PR", "SV", "US", "VE"]

    static func standard(region: String?) -> ProxyPaper {
        letterRegions.contains(region?.uppercased() ?? "") ? .letter : .a4
    }
}

/// Where the cards and the cut marks go, in millimetres from the page's top left.
nonisolated struct ProxyLayout: Sendable {
    struct Line: Sendable { let x1, y1, x2, y2: Double }

    static let cardWidth = 63.0
    static let cardHeight = 88.0
    /// White between neighbouring cards (Okay 2026-11-24); more than 2.7 mm costs Letter its third row.
    static let gap = 2.0
    /// The least room between the grid and the paper's edge.
    static let minMargin = 5.0
    /// Cut marks start this far from the grid and run up to 5 mm into the margin.
    static let markGap = 1.0
    static let markLength = 5.0

    let paper: ProxyPaper
    let columns: Int
    let rows: Int
    /// The grid's top left corner.
    let left: Double
    let top: Double

    init(paper: ProxyPaper) {
        let (width, height) = paper.size
        let columns = max(1, Int((width - 2 * Self.minMargin + Self.gap) / (Self.cardWidth + Self.gap)))
        let rows = max(1, Int((height - 2 * Self.minMargin + Self.gap) / (Self.cardHeight + Self.gap)))
        self.paper = paper
        self.columns = columns
        self.rows = rows
        left = (width - Double(columns) * (Self.cardWidth + Self.gap) + Self.gap) / 2
        top = (height - Double(rows) * (Self.cardHeight + Self.gap) + Self.gap) / 2
    }

    var perPage: Int { columns * rows }
    var right: Double { left + Double(columns) * (Self.cardWidth + Self.gap) - Self.gap }
    var bottom: Double { top + Double(rows) * (Self.cardHeight + Self.gap) - Self.gap }

    func pages(for count: Int) -> Int { max(1, (count + perPage - 1) / perPage) }

    /// Top left corner of the card at `index` (counted over all pages) on its page.
    func slot(_ index: Int) -> (x: Double, y: Double) {
        let onPage = index % perPage
        return (left + Double(onPage % columns) * (Self.cardWidth + Self.gap),
                top + Double(onPage / columns) * (Self.cardHeight + Self.gap))
    }

    /// Every card edge continued into the margin on both sides; the cards line up, so each pair of marks is
    /// one straight cut across the sheet.
    var cutMarks: [Line] {
        let across = max(0, min(Self.markLength, left - Self.markGap))
        let down = max(0, min(Self.markLength, top - Self.markGap))
        let edgesX = (0..<columns).flatMap { column -> [Double] in
            let x = left + Double(column) * (Self.cardWidth + Self.gap)
            return [x, x + Self.cardWidth]
        }
        let edgesY = (0..<rows).flatMap { row -> [Double] in
            let y = top + Double(row) * (Self.cardHeight + Self.gap)
            return [y, y + Self.cardHeight]
        }
        let vertical = edgesX.flatMap { x in
            [Line(x1: x, y1: top - Self.markGap - down, x2: x, y2: top - Self.markGap),
             Line(x1: x, y1: bottom + Self.markGap, x2: x, y2: bottom + Self.markGap + down)]
        }
        let horizontal = edgesY.flatMap { y in
            [Line(x1: left - Self.markGap - across, y1: y, x2: left - Self.markGap, y2: y),
             Line(x1: right + Self.markGap, y1: y, x2: right + Self.markGap + across, y2: y)]
        }
        return vertical + horizontal
    }
}

/// One card's picture as JPEG bytes that go into the PDF unchanged.
nonisolated struct ProxyPicture: Sendable {
    let id: String
    let jpeg: Data
    let width: Int
    let height: Int
    /// 1 for grey, 3 for RGB; the PDF takes no others as they are.
    let components: Int

    /// Nil when `jpeg` is no JPEG with a readable frame header in grey or RGB.
    init?(id: String, jpeg: Data) {
        guard let frame = Self.frame(of: jpeg), frame.components == 1 || frame.components == 3 else { return nil }
        self.id = id
        self.jpeg = jpeg
        width = frame.width
        height = frame.height
        components = frame.components
    }

    var landscape: Bool { width > height }

    /// Size and colour components from the first start-of-frame segment.
    static func frame(of data: Data) -> (width: Int, height: Int, components: Int)? {
        let bytes = [UInt8](data)
        guard bytes.count > 4, bytes[0] == 0xFF, bytes[1] == 0xD8 else { return nil }
        let frames: Set<UInt8> = [0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF]
        var i = 2
        while i + 3 < bytes.count {
            guard bytes[i] == 0xFF else { return nil }
            let marker = bytes[i + 1]
            if marker == 0xFF { i += 1; continue }  // fill byte
            if marker == 0x01 || (0xD0...0xD8).contains(marker) { i += 2; continue }  // markers without a length
            if marker == 0xD9 || marker == 0xDA { return nil }  // the image or its scan before any frame
            if frames.contains(marker) {
                guard i + 9 < bytes.count else { return nil }
                let height = Int(bytes[i + 5]) << 8 | Int(bytes[i + 6])
                let width = Int(bytes[i + 7]) << 8 | Int(bytes[i + 8])
                return width > 0 && height > 0 ? (width, height, Int(bytes[i + 9])) : nil
            }
            let length = Int(bytes[i + 2]) << 8 | Int(bytes[i + 3])
            guard length >= 2 else { return nil }
            i += 2 + length
        }
        return nil
    }
}

nonisolated enum ProxyPDF {
    private static let pointsPerMM = 72 / 25.4
    /// Piltover Archive's cut guide: 0.2 mm in #9ca3af.
    private static let markWidth = 0.2
    private static let markColour = "0.612 0.639 0.686"

    /// A PDF of `cards` in order, three by three per page; a picture used more than once is stored once.
    static func make(_ cards: [ProxyPicture], paper: ProxyPaper, title: String) -> Data {
        let layout = ProxyLayout(paper: paper)
        let pageCount = layout.pages(for: cards.count)
        var firstUse: [String: Int] = [:]
        let pictures = cards.filter { card in
            guard firstUse[card.id] == nil else { return false }
            firstUse[card.id] = firstUse.count
            return true
        }
        // Objects: 1 catalog, 2 page tree, 3 info, then the pictures, then a page and its content per page.
        let firstPicture = 4
        let firstPage = firstPicture + pictures.count
        var out = PDFOut()
        out.raw("%PDF-1.4\n%")
        out.bytes([0xE2, 0xE3, 0xCF, 0xD3, 0x0A])
        out.object(1, "<< /Type /Catalog /Pages 2 0 R >>")
        let kids = (0..<pageCount).map { "\(firstPage + 2 * $0) 0 R" }.joined(separator: " ")
        out.object(2, "<< /Type /Pages /Kids [\(kids)] /Count \(pageCount) >>")
        out.object(3, "<< /Title \(text(title)) /Creator \(text("Riftcount")) >>")
        for (k, picture) in pictures.enumerated() {
            let colours = picture.components == 1 ? "/DeviceGray" : "/DeviceRGB"
            out.stream(firstPicture + k, "/Type /XObject /Subtype /Image /Width \(picture.width) /Height \(picture.height) "
                       + "/ColorSpace \(colours) /BitsPerComponent 8 /Filter /DCTDecode", picture.jpeg)
        }
        let (pageWidth, pageHeight) = paper.size
        for page in 0..<pageCount {
            let onPage = Array(cards.enumerated().dropFirst(page * layout.perPage).prefix(layout.perPage))
            let used = Set(onPage.compactMap { firstUse[$0.element.id] }).sorted()
            let names = used.map { "/I\($0) \(firstPicture + $0) 0 R" }.joined(separator: " ")
            out.object(firstPage + 2 * page,
                       "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 \(n(pageWidth * pointsPerMM)) \(n(pageHeight * pointsPerMM))] "
                       + "/Resources << /XObject << \(names) >> >> /Contents \(firstPage + 2 * page + 1) 0 R >>")
            let content = onPage.map { place($0.element, at: layout.slot($0.offset), picture: firstUse[$0.element.id] ?? 0, pageHeight: pageHeight) }
                + [marks(layout, pageHeight: pageHeight)]
            out.stream(firstPage + 2 * page + 1, "", Data(content.joined(separator: "\n").utf8))
        }
        return out.finish(objects: firstPage + 2 * pageCount - 1)
    }

    /// Draws a picture into the card's slot; a landscape one turned a quarter to the left fills it upright.
    private static func place(_ card: ProxyPicture, at slot: (x: Double, y: Double), picture: Int, pageHeight: Double) -> String {
        let w = ProxyLayout.cardWidth * pointsPerMM
        let h = ProxyLayout.cardHeight * pointsPerMM
        let x = slot.x * pointsPerMM
        let y = (pageHeight - slot.y - ProxyLayout.cardHeight) * pointsPerMM
        let matrix = card.landscape ? "0 \(n(h)) \(n(-w)) 0 \(n(x + w)) \(n(y))" : "\(n(w)) 0 0 \(n(h)) \(n(x)) \(n(y))"
        return "q \(matrix) cm /I\(picture) Do Q"
    }

    private static func marks(_ layout: ProxyLayout, pageHeight: Double) -> String {
        let lines = layout.cutMarks.map { line in
            "\(n(line.x1 * pointsPerMM)) \(n((pageHeight - line.y1) * pointsPerMM)) m "
                + "\(n(line.x2 * pointsPerMM)) \(n((pageHeight - line.y2) * pointsPerMM)) l S"
        }
        return (["q \(n(markWidth * pointsPerMM)) w \(markColour) RG"] + lines + ["Q"]).joined(separator: "\n")
    }

    /// A number with three decimals and a point whatever the locale.
    private static func n(_ value: Double) -> String { String(format: "%.3f", value) }

    /// A text string as UTF-16 with its byte order mark, so any title survives.
    private static func text(_ string: String) -> String {
        "<FEFF" + string.utf16.map { String(format: "%04X", $0) }.joined() + ">"
    }
}

/// The file being written: objects in order, each one's byte offset kept for the cross-reference table.
nonisolated private struct PDFOut {
    private(set) var data = Data()
    private var offsets: [Int: Int] = [:]

    mutating func raw(_ string: String) { data.append(contentsOf: Array(string.utf8)) }
    mutating func bytes(_ bytes: [UInt8]) { data.append(contentsOf: bytes) }

    mutating func object(_ number: Int, _ body: String) {
        offsets[number] = data.count
        raw("\(number) 0 obj\n\(body)\nendobj\n")
    }

    mutating func stream(_ number: Int, _ dictionary: String, _ content: Data) {
        offsets[number] = data.count
        raw("\(number) 0 obj\n<< \(dictionary)\(dictionary.isEmpty ? "" : " ")/Length \(content.count) >>\nstream\n")
        data.append(content)
        raw("\nendstream\nendobj\n")
    }

    /// The cross-reference table and the trailer for objects 1 through `objects`.
    mutating func finish(objects: Int) -> Data {
        let table = data.count
        let entries = (1...objects).map { String(format: "%010ld 00000 n \n", offsets[$0] ?? 0) }.joined()
        raw("xref\n0 \(objects + 1)\n0000000000 65535 f \n\(entries)")
        raw("trailer\n<< /Size \(objects + 1) /Root 1 0 R /Info 3 0 R >>\nstartxref\n\(table)\n%%EOF\n")
        return data
    }
}
