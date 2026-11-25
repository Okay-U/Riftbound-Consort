//
//  DeckImageLayout.swift
//  Riftbound Companiokay
//
//  Where the deck image (Okay's draft "Stapel", 2026-11-25) puts its piles: the main deck sorted by energy,
//  the runes behind a divider right after it, the sideboard below, every pile the same size. The piles
//  shrink when the right column would run off the image. Foundation only, so tools/check-decks checks it.
//

import Foundation

nonisolated struct DeckImageLayout: Sendable {
    /// One card's copies: the card's id and how many.
    struct Pile: Sendable, Equatable {
        let id: String
        let count: Int
    }

    /// A pile, or the runes behind their divider: one item, so the divider never ends a row on its own.
    enum Item: Sendable, Equatable {
        case pile(Pile)
        case runes([Pile])
    }

    /// The image, in pixels.
    static let size = CGSize(width: 1920, height: 1080)
    /// The right column: its width, and the height from its top (62) to 52 above the bottom edge.
    static let column = CGSize(width: 1060, height: 966)
    static let gap = CGSize(width: 22, height: 34)
    /// The runes' divider: the line and the space behind it.
    static let divider: CGFloat = 23
    /// Above the main deck: its label (18) and the space under it (40).
    static let mainHead: CGFloat = 58
    /// Above the sideboard: space (44), the rule (1), space (20), the label (18) and the space under it (40).
    static let sideHead: CGFloat = 123
    /// The count chip hangs this far below its pile.
    static let chipDrop: CGFloat = 10
    /// Pile widths from the draft's down to the smallest that still reads.
    static let widths: [CGFloat] = [100, 92, 84, 76, 68, 60, 52]
    static let cardAspect: CGFloat = 1039 / 744

    let pileWidth: CGFloat
    let main: [[Item]]
    let side: [[Item]]

    /// The widest piles that fit the column; the smallest when nothing does.
    init(main: [Pile], runes: [Pile], side: [Pile]) {
        let mainItems = main.map(Item.pile) + (runes.isEmpty ? [] : [.runes(runes)])
        let sideItems = side.map(Item.pile)
        let width = Self.widths.first { Self.height(mainItems, sideItems, $0) <= Self.column.height } ?? Self.widths[Self.widths.count - 1]
        pileWidth = width
        self.main = Self.rows(mainItems, width)
        self.side = Self.rows(sideItems, width)
    }

    /// The deck's piles: main deck and sideboard by energy, then name, as the deck screen lists them.
    init(deck: Decklist, cards: [String: Card]) {
        func piles(_ entries: [DecklistEntry]) -> [Pile] { entries.map { Pile(id: $0.cardId, count: $0.count) } }
        func byEnergy(_ entries: [DecklistEntry]) -> [DecklistEntry] {
            entries.sorted { a, b in
                let (ea, eb) = (cards[a.cardId]?.attributes?.energy ?? 99, cards[b.cardId]?.attributes?.energy ?? 99)
                return ea != eb ? ea < eb : a.cardName.lowercased() < b.cardName.lowercased()
            }
        }
        self.init(main: piles(byEnergy(deck.mainDeck)), runes: piles(deck.runes), side: piles(byEnergy(deck.sideDeck)))
    }

    /// From the column's top to the lowest chip.
    var height: CGFloat { Self.height(main.flatMap { $0 }, side.flatMap { $0 }, pileWidth) }

    static func cardHeight(_ width: CGFloat) -> CGFloat { (width * cardAspect).rounded() }

    /// How far each copy lies from the one behind it.
    static func step(_ width: CGFloat) -> CGFloat { (width * 0.06).rounded() }

    /// Three copies at most, so a pile of 7 runes stands as tall as a playset; its chip says 7.
    static func layers(_ count: Int) -> Int { min(max(count, 1), 3) }

    static func size(_ pile: Pile, _ width: CGFloat) -> CGSize {
        let extra = CGFloat(layers(pile.count) - 1) * step(width)
        return CGSize(width: width + extra, height: cardHeight(width) + extra)
    }

    static func size(_ item: Item, _ width: CGFloat) -> CGSize {
        switch item {
        case .pile(let pile):
            return size(pile, width)
        case .runes(let piles):
            let sizes = piles.map { size($0, width) }
            let row = sizes.reduce(0) { $0 + $1.width } + gap.width * CGFloat(max(sizes.count - 1, 0))
            return CGSize(width: divider + row, height: sizes.map(\.height).max() ?? 0)
        }
    }

    /// Rows that fill the column's width, as a wrapping flow does.
    static func rows(_ items: [Item], _ width: CGFloat) -> [[Item]] {
        items.reduce(into: [[Item]]()) { rows, item in
            let used = rows.last.map { row in row.reduce(0) { $0 + size($1, width).width + gap.width } } ?? 0
            if let last = rows.indices.last, used + size(item, width).width <= column.width {
                rows[last].append(item)
            } else {
                rows.append([item])
            }
        }
    }

    /// Each row as tall as its tallest pile, the gap between rows.
    static func height(_ rows: [[Item]], _ width: CGFloat) -> CGFloat {
        guard !rows.isEmpty else { return 0 }
        let tallest = rows.map { row in row.map { size($0, width).height }.max() ?? 0 }
        return tallest.reduce(0, +) + gap.height * CGFloat(rows.count - 1)
    }

    private static func height(_ main: [Item], _ side: [Item], _ width: CGFloat) -> CGFloat {
        let sideBlock = side.isEmpty ? 0 : sideHead + height(rows(side, width), width)
        return mainHead + height(rows(main, width), width) + sideBlock + chipDrop
    }
}
