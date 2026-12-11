// Checks the proxy sheet (Redesign/Proxies): the layout on A4 and Letter, the JPEG frame reader, and a live
// sheet of nine cards from the card feed (a battlefield stored landscape, one stored upright, two extra copies), read back
// with PDFKit and its cross-reference table checked byte by byte. Writes the sheets and a preview of their
// first pages into the folder given as the first argument, if any.

import AppKit
import Foundation
import PDFKit

var failures = 0

func check(_ ok: Bool, _ what: String) {
    if !ok {
        failures += 1
        print("FAIL:", what)
    }
}

func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.001 }

// MARK: - Layout

let a4 = ProxyLayout(paper: .a4)
let letter = ProxyLayout(paper: .letter)
check(a4.columns == 3 && a4.rows == 3 && a4.perPage == 9, "A4 holds three by three")
check(letter.columns == 3 && letter.rows == 3, "Letter holds three by three")
check(near(a4.left, 8.5) && near(a4.top, 14.5) && near(a4.right, 201.5) && near(a4.bottom, 282.5), "A4 grid centred")
check(near(letter.left, 11.45) && near(letter.top, 5.7), "Letter grid centred, 5 mm or more to the edge")
check(near(a4.slot(1).x - a4.slot(0).x - ProxyLayout.cardWidth, 2) && near(a4.slot(3).y - a4.slot(0).y - ProxyLayout.cardHeight, 2),
      "2 mm of white between neighbours")
check(near(a4.slot(10).x, 8.5 + 65) && near(a4.slot(10).y, 14.5), "card 11 is the second on page 2")
check(near(a4.slot(8).x, 8.5 + 130) && near(a4.slot(8).y, 14.5 + 180), "card 9 sits bottom right")
check(a4.pages(for: 0) == 1 && a4.pages(for: 9) == 1 && a4.pages(for: 10) == 2, "page count")
for layout in [a4, letter] {
    let (width, height) = layout.paper.size
    let ends = layout.cutMarks.flatMap { [($0.x1, $0.y1), ($0.x2, $0.y2)] }
    check(layout.cutMarks.count == 24, "\(layout.paper.label): a mark at both ends of each of the twelve cuts")
    check(ends.allSatisfy { $0.0 >= 0 && $0.0 <= width && $0.1 >= 0 && $0.1 <= height }, "\(layout.paper.label): marks on the paper")
    check(ends.allSatisfy { !($0.0 > layout.left && $0.0 < layout.right && $0.1 > layout.top && $0.1 < layout.bottom) },
          "\(layout.paper.label): no mark on a card or between them")
}
check(ProxyPaper.standard(region: "US") == .letter && ProxyPaper.standard(region: "ca") == .letter, "Letter in North America")
check(ProxyPaper.standard(region: "DE") == .a4 && ProxyPaper.standard(region: nil) == .a4, "A4 elsewhere")

// MARK: - JPEG frames

let progressive = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x04, 0x00, 0x00, 0xFF, 0xC2, 0x00, 0x11, 0x08, 0x04, 0x0F, 0x02, 0xE8, 0x03, 0x01, 0x22, 0x00])
let frame = ProxyPicture.frame(of: progressive)
check(frame?.width == 744 && frame?.height == 1039 && frame?.components == 3, "progressive frame read")
check(ProxyPicture.frame(of: Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A])) == nil, "a PNG is no JPEG")
check(ProxyPicture.frame(of: Data([0xFF, 0xD8, 0xFF, 0xDA, 0x00, 0x02])) == nil, "a scan before any frame")
let url = URL(string: "https://cmsassets.rgpub.io/sanity/x-744x1039.png?accountingTag=RB&w=300")!
check(ProxyPictures.printURL(url).absoluteString == "https://cmsassets.rgpub.io/sanity/x-744x1039.png?accountingTag=RB&w=1040&h=1040&fit=max&fm=jpg&q=90",
      "print URL keeps Riot's tag and replaces the size")

// MARK: - Cross-reference table

/// True when every object the table lists starts where the table says.
func crossReferenceHolds(_ pdf: Data) -> Bool {
    guard let start = pdf.range(of: Data("startxref\n".utf8), options: .backwards),
          let tail = String(data: pdf[start.upperBound...], encoding: .ascii),
          let table = Int(tail.split(separator: "\n").first ?? ""),
          let text = String(data: pdf[table...], encoding: .ascii) else { return false }
    let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
    guard lines.first == "xref", let count = Int(lines[1].split(separator: " ").last ?? "") else { return false }
    return (1..<count).allSatisfy { number in
        guard let offset = Int(lines[2 + number].prefix(10)) else { return false }
        return pdf[offset...].starts(with: Data("\(number) 0 obj\n".utf8))
    }
}

// MARK: - Live sheet

let feed = try JSONSerialization.jsonObject(with: try await URLSession.shared.data(from: URL(string: "https://okay-u.github.io/cards.json")!).0) as? [String: Any]
let items = (feed?["items"] as? [[String: Any]]) ?? []
func source(_ item: [String: Any]) -> ProxySource? {
    guard let id = item["id"] as? String, let name = item["name"] as? String,
          let image = (item["media"] as? [String: Any])?["image_url"] as? String, let url = URL(string: image) else { return nil }
    return ProxySource(id: id, name: name, image: url)
}
func type(_ item: [String: Any]) -> String? { (item["classification"] as? [String: Any])?["type"] as? String }
func picture(_ item: [String: Any]) -> String { ((item["media"] as? [String: Any])?["image_url"] as? String) ?? "" }
let units = items.filter { type($0) == "Unit" }.prefix(5)
let others = [items.first { type($0) == "Spell" }, items.first { type($0) == "Gear" },
              items.first { type($0) == "Battlefield" && picture($0).contains("x744.") },
              // Riot stores some battlefields upright, already turned a quarter to the left (found 2026-12-11).
              items.first { type($0) == "Battlefield" && picture($0).contains("-744x1039.") }].compactMap { $0 }
let nine = (units + others).compactMap(source)
check(nine.count == 9, "nine cards picked from the feed")
let battlefield = others.first { type($0) == "Battlefield" && picture($0).contains("x744.") }.flatMap(source)
let upright = others.first { picture($0).contains("-744x1039.") && type($0) == "Battlefield" }.flatMap(source)

let pictures = try await ProxyPictures.load(nine)
check(pictures.count == 9, "all nine pictures loaded")
check(pictures.values.allSatisfy { max($0.width, $0.height) <= 1040 }, "pictures at print size")
check(battlefield.flatMap { pictures[$0.id] }?.landscape == true, "the battlefield's picture is landscape")
check(upright.flatMap { pictures[$0.id] }?.landscape == false, "a battlefield stored upright stays as it is")
let sheet = (nine + [nine[0], nine[0]]).compactMap { pictures[$0.id] }
let folder = CommandLine.arguments.dropFirst().first.map { URL(fileURLWithPath: $0) }

for paper in ProxyPaper.allCases {
    let pdf = ProxyPDF.make(sheet, paper: paper, title: "Riftcount proxies (check)")
    let images = String(decoding: pdf, as: UTF8.self).components(separatedBy: "/Subtype /Image").count - 1
    check(images == 9, "\(paper.label): each picture stored once")
    check(crossReferenceHolds(pdf), "\(paper.label): cross-reference table")
    guard let document = PDFDocument(data: pdf), let first = document.page(at: 0) else {
        check(false, "\(paper.label): PDFKit reads the sheet")
        continue
    }
    let box = first.bounds(for: .mediaBox)
    let (width, height) = paper.size
    check(document.pageCount == 2, "\(paper.label): eleven cards on two pages")
    check(abs(box.width - width * 72 / 25.4) < 0.01 && abs(box.height - height * 72 / 25.4) < 0.01, "\(paper.label): page size")
    print("\(paper.label): \(document.pageCount) pages, \(pdf.count / 1024) KB")
    if let folder {
        try pdf.write(to: folder.appendingPathComponent("Riftcount proxies check \(paper.label).pdf"))
        let preview = first.thumbnail(of: NSSize(width: 900, height: 1200), for: .mediaBox)
        if let tiff = preview.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try png.write(to: folder.appendingPathComponent("Riftcount proxies check \(paper.label).png"))
        }
    }
}

print(failures == 0 ? "proxies ok" : "\(failures) proxy checks failed")
exit(failures == 0 ? 0 : 1)
