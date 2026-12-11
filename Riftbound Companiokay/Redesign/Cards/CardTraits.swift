//
//  CardTraits.swift
//  Riftbound Companiokay
//
//  What the redesign asks of a card (Android `Card.kt`): its kind, names and shown domains. Foundation only,
//  so tools/check-decks compiles it on the Mac.
//

import Foundation

extension Card {
    var typeName: String { classification?.type ?? "" }
    var rarityName: String { classification?.rarity ?? "" }
    var isLegend: Bool { typeName.lowercased() == "legend" }
    /// Champion units; the "(Starter)" legends carry the champion supertype too.
    var isChampionUnit: Bool { isChampion && !isLegend }
    var isToken: Bool { classification?.supertype?.lowercased() == "token" }
    /// Previewed by Riot but not legal yet; the policy asks for a visible label.
    var isPreview: Bool { unreleased == true }
    /// The picture lies on its side. Riot stores most battlefields as landscape files, but some as upright files
    /// already turned a quarter to the left (15 of Spiritforged's since 2026-12), all marked "landscape": the file's
    /// own size in its name decides, the feed's mark only where the name has none.
    var isLandscape: Bool {
        if let size = Card.pictureSize(media?.imageUrl) { return size.width > size.height }
        return orientation?.lowercased() == "landscape"
    }

    /// "…-744x1039.png?accountingTag=RB" is (744, 1039): Riot's CDN ends a picture's name with its size.
    static func pictureSize(_ url: String?) -> (width: Int, height: Int)? {
        guard let name = url?.split(separator: "?").first?.split(separator: "/").last,
              let tail = name.split(separator: ".").first?.split(separator: "-").last else { return nil }
        let sides = tail.split(separator: "x").compactMap { Int($0) }
        return sides.count == 2 && sides[0] > 0 && sides[1] > 0 ? (sides[0], sides[1]) : nil
    }

    /// "Darius - Hand of Noxus" → "Darius", the legend part before the comma or dash.
    var title: String { Card.championName(name) }

    /// "Hand of Noxus"; "Eager Admirer" for "Allay, Eager Admirer"; no printing suffix.
    var subtitle: String? {
        let rest: String
        if let dash = name.range(of: " - ") {
            rest = String(name[dash.upperBound...])
        } else if let comma = name.range(of: ", ") {
            rest = String(name[comma.upperBound...])
        } else {
            return nil
        }
        let bare = (rest.components(separatedBy: " (").first ?? rest).trimmingCharacters(in: .whitespaces)
        return bare.isEmpty ? nil : bare
    }

    /// The printing in the name's brackets: "Overnumbered", "Alternate Art", "Signature".
    var printing: String? {
        guard let open = name.lastIndex(of: "("), name.hasSuffix(")") else { return nil }
        let inner = name[name.index(after: open)..<name.index(before: name.endIndex)].trimmingCharacters(in: .whitespaces)
        return inner.isEmpty ? nil : inner
    }

    /// Domains worth showing: the feed writes "Colorless" as one.
    var shownDomains: [String] { domains.filter { $0.lowercased() != "colorless" } }
}
