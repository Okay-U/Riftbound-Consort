//
//  RiftProxySheet.swift
//  Riftbound Companiokay
//
//  The proxy list (Okay 2026-11-24), laid out like a deck: the newest card's art in the banner, the cards in the
//  deck's gallery or list by type or energy, and the print bar at the foot. A tap on a card opens its Add to
//  deck sheet, whose Proxy list row changes the copies.
//

import SwiftUI

struct RiftProxySheet: View {
    @EnvironmentObject private var cards: CardStore
    @EnvironmentObject private var proxies: ProxyListStore
    @Environment(\.dismiss) private var dismiss
    @State private var asList = false
    @State private var byEnergy = false
    @State private var open: Card?
    @State private var clearing = false
    @State private var toast: BoardToast?

    private static let heroHeight: CGFloat = 230

    var body: some View {
        let index = Dictionary(cards.allCards.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    hero(proxies.entries.last.flatMap { index[$0.cardId] })
                    content(index)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                }
            }
            ProxyPrintBar(cards: printOrder(index), title: "Riftcount proxies") { toast = BoardToast(text: $0) }
        }
        .background(Color.black)
        .overlay(alignment: .bottom) {
            if let toast {
                HalfToast(text: toast.text)
                    .padding(.bottom, 130)
                    .id(toast.id)
                    .task(id: toast.id) {
                        try? await Task.sleep(for: .seconds(3))
                        if self.toast?.id == toast.id { self.toast = nil }
                    }
            }
        }
        .sheet(item: $open) { RiftAddToDeckSheet(card: $0) }
        .confirmationDialog("Clear the proxy list?", isPresented: $clearing, titleVisibility: .visible) {
            Button("Clear \(proxies.total) \(proxies.total == 1 ? "card" : "cards")", role: .destructive) {
                proxies.clear()
                Haptics.medium()
            }
        }
        .onAppear { cards.loadIfNeeded() }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func hero(_ card: Card?) -> some View {
        let pages = ProxyLayout(paper: .a4).pages(for: proxies.total)
        return ZStack(alignment: .bottomLeading) {
            ArtBox(card: card, imageWidth: 600, initial: "P")
                .overlay { BottomShade(from: 0.3) }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    RoundIcon(symbol: "chevron.down", label: "Close the proxy list", fill: .black.opacity(0.45)) { dismiss() }
                        .overlay(Circle().stroke(.white.opacity(0.2), lineWidth: 1))
                    Spacer()
                    RoundIcon(symbol: "trash", label: "Clear the proxy list", fill: .black.opacity(0.45), enabled: !proxies.entries.isEmpty) { clearing = true }
                        .overlay(Circle().stroke(.white.opacity(0.2), lineWidth: 1))
                }
                Spacer(minLength: 8)
                Text("Proxy list")
                    .font(RiftFont.display(44))
                    .foregroundStyle(.white)
                Text(proxies.entries.isEmpty ? "NOTHING TO PRINT YET" : "\(proxies.total) \(proxies.total == 1 ? "CARD" : "CARDS") · \(pages) \(pages == 1 ? "SHEET" : "SHEETS")")
                    .caps(11.5, tracking: 0.12)
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.top, 6)
            }
            .padding(16)
        }
        .frame(height: Self.heroHeight)
        .frame(maxWidth: .infinity)
        .clipped()
    }

    @ViewBuilder
    private func content(_ index: [String: Card]) -> some View {
        if proxies.entries.isEmpty {
            Text("Open a card in the Cards tab, tap Add, and put copies on the proxy list. They wait here to be printed 3 × 3 on A4 or Letter at real size.")
                .font(RiftFont.text(13.5, .regular))
                .lineSpacing(4)
                .foregroundStyle(.white.opacity(0.66))
                .padding(.vertical, 18)
        } else {
            HStack(spacing: 8) {
                Segmented(labels: ["Gallery", "List"], selected: asList ? 1 : 0, height: 36) { asList = $0 == 1 }
                Segmented(labels: ["Type", "Energy"], selected: byEnergy ? 1 : 0, height: 36) { byEnergy = $0 == 1 }
            }
            .padding(.top, 14)
            PileGallery(entries: proxies.entries, cards: index, byEnergy: byEnergy, championId: nil, list: asList) { open = $0 }
        }
    }

    /// The cards as the gallery shows them by type, each copy once; cards the feed lacks a picture of stay off.
    private func printOrder(_ index: [String: Card]) -> [ProxySource] {
        let resolved = proxies.entries.compactMap { entry in index[entry.cardId].map { ($0, entry.count) } }
        return DeckGallery.groups(resolved, byEnergy: false).flatMap(\.cards).flatMap { card, count -> [ProxySource] in
            guard let image = card.media?.imageURL else { return [] }
            return Array(repeating: ProxySource(id: card.id, name: card.name, image: image), count: count)
        }
    }
}
