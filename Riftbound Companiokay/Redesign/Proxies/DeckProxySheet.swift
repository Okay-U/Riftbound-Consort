//
//  DeckProxySheet.swift
//  Riftbound Companiokay
//
//  Print proxies of a deck (Okay 2026-11-24): every card of the deck by its zone with a tick, none ticked at
//  first, and the print bar; each ticked card prints as many copies as the deck holds.
//

import SwiftUI

struct DeckProxySheet: View {
    let deck: Decklist
    let cards: [String: Card]
    @State private var picked: Set<String> = []
    @State private var toast: BoardToast?

    private struct Zone {
        let key: String
        let title: String
        let entries: [DecklistEntry]
    }

    var body: some View {
        let zones = zones()
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        SheetLead(text: "Tick the cards you need as proxies. Each prints as many copies as the deck holds.")
                        HStack(spacing: 8) {
                            SmallButton(text: "All") { picked = Set(zones.flatMap { zone in zone.entries.map { key(zone, $0) } }) }
                            SmallButton(text: "None") { picked = [] }
                        }
                        .padding(.top, 12)
                        ForEach(zones, id: \.key) { zone in
                            GroupHeader(label: zone.title, count: zone.entries.reduce(0) { $0 + $1.count })
                                .padding(.top, 18)
                                .padding(.bottom, 8)
                            VStack(spacing: 8) {
                                ForEach(zone.entries, id: \.cardId) { entry in row(zone, entry) }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                }
                ProxyPrintBar(cards: sources(zones), title: "\(deck.name) proxies") { toast = BoardToast(text: $0) }
            }
            .navigationTitle("Print proxies")
            .navigationBarTitleDisplayMode(.inline)
        }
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
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func row(_ zone: Zone, _ entry: DecklistEntry) -> some View {
        let card = cards[entry.cardId]
        let id = key(zone, entry)
        let on = picked.contains(id)
        let copies = "\(entry.count) \(entry.count == 1 ? "copy" : "copies")"
        return PickRow(title: card?.name ?? entry.cardName, sub: card.map { "\(copies) · \($0.typeName)" } ?? "\(copies) · no picture to print", on: on) {
            MiniCard(card: card)
        } action: {
            picked = on ? picked.subtracting([id]) : picked.union([id])
            Haptics.selection()
        }
        .disabled(card?.media?.imageURL == nil)
    }

    private func key(_ zone: Zone, _ entry: DecklistEntry) -> String { "\(zone.key):\(entry.cardId)" }

    /// The deck's zones in table order; main deck and sideboard by energy, then name, as the deck screen lists them.
    private func zones() -> [Zone] {
        let byEnergy: (DecklistEntry, DecklistEntry) -> Bool = { a, b in
            let (ea, eb) = (cards[a.cardId]?.attributes?.energy ?? 99, cards[b.cardId]?.attributes?.energy ?? 99)
            return ea != eb ? ea < eb : a.cardName.lowercased() < b.cardName.lowercased()
        }
        return [
            Zone(key: "legend", title: "Legend", entries: deck.legend.map { [$0] } ?? []),
            Zone(key: "champion", title: "Chosen champion", entries: deck.champion.map { [$0] } ?? []),
            Zone(key: "fields", title: "Battlefields", entries: deck.battlefields),
            Zone(key: "main", title: "Main deck", entries: deck.mainDeck.sorted(by: byEnergy)),
            Zone(key: "side", title: "Sideboard", entries: deck.sideDeck.sorted(by: byEnergy)),
            Zone(key: "runes", title: "Runes", entries: deck.runes),
        ].filter { !$0.entries.isEmpty }
    }

    /// The ticked cards in the sheet's order, one entry per copy.
    private func sources(_ zones: [Zone]) -> [ProxySource] {
        zones.flatMap { zone in
            zone.entries.filter { picked.contains(key(zone, $0)) }.flatMap { entry -> [ProxySource] in
                guard let card = cards[entry.cardId], let image = card.media?.imageURL else { return [] }
                return Array(repeating: ProxySource(id: card.id, name: card.name, image: image), count: entry.count)
            }
        }
    }
}
