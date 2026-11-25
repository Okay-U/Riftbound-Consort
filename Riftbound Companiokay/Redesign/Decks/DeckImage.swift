//
//  DeckImage.swift
//  Riftbound Companiokay
//
//  The deck as one picture to share (Okay's draft "Stapel", 2026-11-25), 1920 × 1080: the legend's splash
//  fades in from the left under the deck's name, the legend and the chosen champion, the battlefields; on the
//  right every card as a pile with its count, the runes after the main deck, the sideboard below (piles in
//  DeckImageLayout). ImageRenderer draws one frame, so every picture comes loaded (DeckImageMaker).
//

import SwiftUI
import UIKit

/// What the image shows, its pictures by URL.
struct DeckImageContent {
    let deck: Decklist
    let cards: [String: Card]
    let pictures: [URL: UIImage]
    let splash: UIImage?
}

struct DeckImage: View {
    let content: DeckImageContent

    /// The widths the pictures are drawn at; they load at twice that.
    static let pileWidth: CGFloat = 100
    static let heroWidth: CGFloat = 230
    static let fieldSize = CGSize(width: 178, height: 127)

    static func url(_ card: Card, width: CGFloat) -> URL? { CardStyle.imageURL(card, widthPoints: width, scale: 2) }

    /// Every card picture the image draws, with the card's name; the splash loads on its own.
    static func pictures(_ deck: Decklist, cards: [String: Card]) -> [(name: String, url: URL)] {
        func at(_ entries: [DecklistEntry], _ width: CGFloat) -> [(name: String, url: URL)] {
            entries.compactMap { entry in cards[entry.cardId].flatMap { card in url(card, width: width).map { (card.name, $0) } } }
        }
        let heroes = [deck.legend, deck.champion].compactMap { $0 }
        return at(heroes, heroWidth) + at(deck.battlefields, fieldSize.width) + at(deck.mainDeck + deck.sideDeck + deck.runes, pileWidth)
    }

    private var deck: Decklist { content.deck }
    private var legend: Card? { deck.legend.flatMap { content.cards[$0.cardId] } }
    private var champion: Card? { deck.champion.flatMap { content.cards[$0.cardId] } }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black
            splash
            left.padding(.leading, 64).padding(.top, 56)
            right.padding(.leading, 800).padding(.top, 62)
            footer
        }
        .frame(width: DeckImageLayout.size.width, height: DeckImageLayout.size.height)
        .environment(\.colorScheme, .dark)
        .dynamicTypeSize(.large)
    }

    // MARK: - Left

    /// The splash fills the left square, 38 % in from its left, and fades out to the right and the bottom.
    private var splash: some View {
        let side = DeckImageLayout.size.height
        return Group {
            if let image = content.splash {
                let scale = max(side / image.size.width, side / image.size.height)
                let drawn = CGSize(width: image.size.width * scale, height: image.size.height * scale)
                Image(uiImage: image)
                    .resizable()
                    .frame(width: drawn.width, height: drawn.height)
                    .offset(x: (side - drawn.width) * 0.38, y: (side - drawn.height) * 0.3)
            } else {
                LegendGlow(domains: legend?.domains ?? [])
            }
        }
        .frame(width: side, height: side, alignment: .topLeading)
        .clipped()
        .mask(LinearGradient(stops: [.init(color: .black, location: 0.3), .init(color: .clear, location: 0.92)], startPoint: .leading, endPoint: .trailing))
        .mask(LinearGradient(stops: [.init(color: .black, location: 0.55), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
        .opacity(0.85)
    }

    private var left: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("RIFTCOUNT").font(RiftFont.display(20, weight: 800)).tracking(6.4).foregroundStyle(RiftColor.you)
            // Its own height, set in a box as tall as the draft's tight line.
            Text(deck.name.uppercased())
                .font(RiftFont.display(150))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 700, height: 130, alignment: .leading)
                .padding(.top, 26)
            if let legend {
                HStack(spacing: 10) {
                    ForEach(legend.domains, id: \.self) { RuneMark(domain: $0, size: 28) }
                    Text(([legend.title] + [legend.subtitle].compactMap { $0 }).joined(separator: " · ").uppercased())
                        .caps(20, tracking: 0.16)
                        .foregroundStyle(.white.opacity(0.86))
                        .lineLimit(1)
                        .padding(.leading, 6)
                }
                .padding(.top, 20)
            }
            if legend != nil || champion != nil { pair.padding(.top, 50) }
            fields.padding(.top, 70)
        }
        .frame(width: 700, alignment: .leading)
    }

    /// The legend tilted left, the chosen champion over it tilted right with the green ring.
    private var pair: some View {
        let size = CGSize(width: Self.heroWidth, height: DeckImageLayout.cardHeight(Self.heroWidth))
        return ZStack(alignment: .topLeading) {
            if let legend {
                picture(legend, size: size, loadWidth: Self.heroWidth)
                    .shadow(color: .black.opacity(0.7), radius: 11, y: 8)
                    .rotationEffect(.degrees(-6))
                    .padding(.top, 10)
            }
            if let champion {
                picture(champion, size: size, loadWidth: Self.heroWidth)
                    .padding(3)
                    .background(RiftColor.you, in: RoundedRectangle(cornerRadius: size.width * 0.05 + 3))
                    .shadow(color: .black.opacity(0.8), radius: 20, y: 14)
                    .rotationEffect(.degrees(5))
                    .padding(.leading, 117)
                    .padding(.top, -3)
                Text("CHOSEN CHAMPION")
                    .caps(12, tracking: 0.16)
                    .foregroundStyle(RiftColor.you)
                    .padding(.leading, 150)
                    .padding(.top, size.height + 40)
            }
        }
        .frame(width: size.width + 120, height: size.height + 20, alignment: .topLeading)
    }

    private var fields: some View {
        HStack(alignment: .top, spacing: 16) {
            ForEach(Array(deck.battlefields.enumerated()), id: \.offset) { _, entry in
                let card = content.cards[entry.cardId]
                VStack(alignment: .leading, spacing: 8) {
                    picture(card, size: Self.fieldSize, loadWidth: Self.fieldSize.width)
                        .shadow(color: .black.opacity(0.7), radius: 11, y: 8)
                    Text((card?.name ?? entry.cardName).uppercased())
                        .caps(12, tracking: 0.16)
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(width: Self.fieldSize.width, alignment: .leading)
                }
            }
        }
    }

    // MARK: - Right

    private var right: some View {
        let layout = DeckImageLayout(deck: deck, cards: content.cards)
        let runes = DeckRules.total(deck.runes)
        let mainLabel = "Main deck · \(DeckRules.total(deck.mainDeck))" + (runes > 0 ? " · Runes · \(runes)" : "")
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(mainLabel.uppercased())
                Spacer()
                Text("SORTED BY ENERGY")
            }
            .caps(15, tracking: 0.16)
            .foregroundStyle(.white.opacity(0.62))
            .frame(height: 18)
            rows(layout.main, width: layout.pileWidth).padding(.top, 40)
            if !layout.side.isEmpty {
                Rectangle().fill(.white.opacity(0.12)).frame(height: 1).padding(.top, 44)
                Text("SIDEBOARD · \(DeckRules.total(deck.sideDeck))")
                    .caps(15, tracking: 0.16)
                    .foregroundStyle(.white.opacity(0.62))
                    .frame(height: 18)
                    .padding(.top, 20)
                rows(layout.side, width: layout.pileWidth).padding(.top, 40)
            }
        }
        .frame(width: DeckImageLayout.column.width, alignment: .leading)
    }

    private func rows(_ rows: [[DeckImageLayout.Item]], width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: DeckImageLayout.gap.height) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .bottom, spacing: DeckImageLayout.gap.width) {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, item in self.item(item, width: width) }
                }
            }
        }
    }

    @ViewBuilder
    private func item(_ item: DeckImageLayout.Item, width: CGFloat) -> some View {
        switch item {
        case .pile(let pile):
            self.pile(pile, width: width)
        case .runes(let piles):
            HStack(alignment: .bottom, spacing: 0) {
                Rectangle().fill(.white.opacity(0.16)).frame(width: 1, height: DeckImageLayout.size(item, width).height)
                HStack(alignment: .bottom, spacing: DeckImageLayout.gap.width) {
                    ForEach(Array(piles.enumerated()), id: \.offset) { _, pile in self.pile(pile, width: width) }
                }
                .padding(.leading, DeckImageLayout.divider - 1)
            }
        }
    }

    /// The copies down and to the right of each other, the front one on top, the count on its corner.
    private func pile(_ pile: DeckImageLayout.Pile, width: CGFloat) -> some View {
        let card = content.cards[pile.id]
        let face = CGSize(width: width, height: DeckImageLayout.cardHeight(width))
        let step = DeckImageLayout.step(width)
        let size = DeckImageLayout.size(pile, width)
        return ZStack(alignment: .topLeading) {
            ForEach(0..<DeckImageLayout.layers(pile.count), id: \.self) { layer in
                picture(card, size: face, loadWidth: Self.pileWidth)
                    .shadow(color: .black.opacity(0.7), radius: 11, y: 8)
                    .offset(x: CGFloat(layer) * step, y: CGFloat(layer) * step)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .overlay(alignment: .bottomTrailing) { CountChip(count: pile.count).offset(x: 8, y: DeckImageLayout.chipDrop) }
    }

    // MARK: - Pieces

    private var footer: some View {
        let cards = DeckRules.total(deck.mainDeck) + (deck.champion == nil ? 0 : 1)
        let runes = DeckRules.total(deck.runes)
        let fields = deck.battlefields.count
        let text = "\(cards) \(cards == 1 ? "card" : "cards") · \(runes) \(runes == 1 ? "rune" : "runes") · \(fields) \(fields == 1 ? "battlefield" : "battlefields")"
        return Text(text.uppercased())
            .caps(13, tracking: 0.16)
            .foregroundStyle(.white.opacity(0.45))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .padding(.trailing, 60)
            .padding(.bottom, 38)
    }

    /// The card's picture, or its name on a dark card when it has none.
    private func picture(_ card: Card?, size: CGSize, loadWidth: CGFloat) -> some View {
        let image = card.flatMap { Self.url($0, width: loadWidth) }.flatMap { content.pictures[$0] }
        return ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Color(hex: "1A1A1A")
                Text(card?.name ?? "")
                    .font(RiftFont.text(max(size.width * 0.11, 9), .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .padding(6)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: min(size.width, size.height) * 0.05))
    }
}

/// The count on a pile's corner: the green chip of the scoreboard's numbers.
private struct CountChip: View {
    let count: Int

    var body: some View {
        Text("\(count)")
            .font(RiftFont.display(28))
            .foregroundStyle(.black)
            .padding(.horizontal, 8)
            .frame(minWidth: 38, minHeight: 38)
            .background(RiftColor.you, in: Capsule())
            .overlay(Capsule().strokeBorder(.black, lineWidth: 3))
            .shadow(color: RiftColor.you.opacity(0.55), radius: 8)
    }
}

/// The app's rune: Riot's glyph in black on a disc of the domain's colour (as in the deck's rune list).
private struct RuneMark: View {
    let domain: String
    let size: CGFloat

    var body: some View {
        let color = CardStyle.domainColor(domain)
        Image(CardStyle.glyph(domain))
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size / 2, height: size / 2)
            .foregroundStyle(.black)
            .frame(width: size, height: size)
            .background(color, in: Circle())
            .shadow(color: color.opacity(0.53), radius: size * 0.2)
    }
}
