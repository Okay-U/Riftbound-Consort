//
//  DeckImageMaker.swift
//  Riftbound Companiokay
//
//  Export's "Share as image": loads every picture of the deck image (the image cache keeps what the deck
//  screen already showed), draws DeckImage once with ImageRenderer and writes the PNG for the share sheet.
//

import SwiftUI
import UIKit
import os

enum DeckImageMaker {
    /// Card pictures that did not load: the image would show their names on dark cards instead.
    struct Missing: Error { let names: [String] }
    /// ImageRenderer gave no picture, or the PNG could not be written.
    struct Failed: Error {}

    private static let log = Logger(subsystem: "pitopia.Riftcount", category: "DeckImage")

    /// The PNG, named after the deck. `progress` gets pictures loaded and pictures wanted.
    static func make(_ deck: Decklist, cards: [String: Card], progress: @escaping (Int, Int) -> Void) async throws -> SharedFile {
        let wanted = Dictionary(DeckImage.pictures(deck, cards: cards).map { ($0.url, $0.name) }, uniquingKeysWith: { first, _ in first })
        // The splash is a nice-to-have: without it the legend's glow stands in.
        let splashURL = deck.legend.flatMap { LegendArt.url(legend: $0.cardName) }
        let urls = Array(wanted.keys) + (splashURL.map { [$0] } ?? [])
        progress(0, urls.count)
        var pictures: [URL: UIImage] = [:]
        await withTaskGroup(of: (URL, UIImage?).self) { group in
            for url in urls { group.addTask { (url, await ImageCache.shared.image(for: url)) } }
            var done = 0
            for await (url, image) in group {
                done += 1
                if let image { pictures[url] = image }
                progress(done, urls.count)
            }
        }
        let missing = wanted.filter { pictures[$0.key] == nil }.map(\.value).sorted()
        guard missing.isEmpty else { throw Missing(names: missing) }

        let content = DeckImageContent(deck: deck, cards: cards, pictures: pictures, splash: splashURL.flatMap { pictures[$0] })
        let renderer = ImageRenderer(content: DeckImage(content: content))
        renderer.proposedSize = ProposedViewSize(DeckImageLayout.size)
        renderer.scale = 1
        renderer.isOpaque = true
        guard let png = renderer.uiImage?.pngData() else {
            log.error("ImageRenderer gave no picture for a deck of \(deck.mainDeck.count) cards")
            throw Failed()
        }
        do {
            return try SharedFile.write(png, folder: "DeckImage", name: deck.name, ext: "png")
        } catch {
            log.error("Writing the deck image failed: \(error.localizedDescription)")
            throw Failed()
        }
    }
}
