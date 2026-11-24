//
//  ProxyListStore.swift
//  Riftbound Companiokay
//
//  The proxy list (Okay 2026-11-24): cards to print on a proxy sheet, put on with their copies from a card's
//  Add to deck sheet and printed from the Decks tab. Kept across launches as JSON in UserDefaults.
//

import Foundation
internal import Combine
import os

@MainActor
final class ProxyListStore: ObservableObject {
    /// Cards in the order they were put on, with their copies.
    @Published private(set) var entries: [DecklistEntry]

    /// Copies of one card the list takes: a deck's twelve runes.
    static let maxCopies = 12
    private static let key = "proxyListEntries"
    private static let log = Logger(subsystem: "pitopia.Riftcount", category: "Proxies")

    init() {
        guard let data = UserDefaults.standard.data(forKey: Self.key) else {
            entries = []
            return
        }
        do {
            entries = try JSONDecoder().decode([DecklistEntry].self, from: data)
        } catch {
            Self.log.error("Proxy list unreadable, starting empty: \(error.localizedDescription, privacy: .public)")
            entries = []
        }
    }

    var total: Int { entries.reduce(0) { $0 + $1.count } }

    func count(_ id: String) -> Int { entries.first { $0.cardId == id }?.count ?? 0 }

    /// One more copy of the card, up to `maxCopies`.
    func add(_ card: Card) {
        let now = count(card.id)
        guard now < Self.maxCopies else { return }
        entries = now == 0
            ? entries + [DecklistEntry(cardId: card.id, cardName: card.name, count: 1)]
            : entries.map { $0.cardId == card.id ? DecklistEntry(cardId: $0.cardId, cardName: $0.cardName, count: $0.count + 1) : $0 }
        save()
    }

    /// One copy less; the card leaves the list at none.
    func remove(_ card: Card) {
        entries = entries.compactMap { entry in
            guard entry.cardId == card.id else { return entry }
            return entry.count > 1 ? DecklistEntry(cardId: entry.cardId, cardName: entry.cardName, count: entry.count - 1) : nil
        }
        save()
    }

    func clear() {
        entries = []
        save()
    }

    private func save() {
        do {
            UserDefaults.standard.set(try JSONEncoder().encode(entries), forKey: Self.key)
        } catch {
            Self.log.error("Proxy list not saved: \(error.localizedDescription, privacy: .public)")
        }
    }
}
