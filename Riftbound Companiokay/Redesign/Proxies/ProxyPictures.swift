//
//  ProxyPictures.swift
//  Riftbound Companiokay
//
//  Card pictures for a proxy sheet. Riot's image CDN sends each as a JPEG of at most 1040 px on its long
//  side (300 dpi at 63 × 88 mm, about 180 KB instead of the 780 KB PNG); a picture that still arrives in
//  another format is made a JPEG here. Foundation and ImageIO only, so tools/check-proxies builds it too.
//

import Foundation
import ImageIO
import os
import UniformTypeIdentifiers

/// A card to print: its picture is loaded once however many copies the sheet holds.
nonisolated struct ProxySource: Sendable {
    let id: String
    let name: String
    let image: URL
}

nonisolated enum ProxyPictures {
    /// The cards whose picture could not be loaded, by name.
    struct Missing: Error {
        let names: [String]
    }

    private static let log = Logger(subsystem: "pitopia.Riftcount", category: "Proxies")
    private static let parallel = 4

    /// The CDN's JPEG, shrunk to print size but never enlarged; pictures from elsewhere stay as they are.
    static func printURL(_ url: URL) -> URL {
        guard url.host?.hasSuffix("rgpub.io") == true,
              var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        let size = ["w": "1040", "h": "1040", "fit": "max", "fm": "jpg", "q": "90"]
        let kept = (parts.queryItems ?? []).filter { size[$0.name] == nil }
        parts.queryItems = kept + ["w", "h", "fit", "fm", "q"].map { URLQueryItem(name: $0, value: size[$0]) }
        return parts.url ?? url
    }

    /// Each card's picture by card id, `parallel` at a time; `progress` hears how many are done.
    /// Throws `Missing` when any picture could not be loaded, so no sheet goes out with a hole in it.
    static func load(_ cards: [ProxySource], session: URLSession = .shared,
                     progress: @escaping @MainActor @Sendable (Int) -> Void = { _ in }) async throws -> [String: ProxyPicture] {
        var seen = Set<String>()
        var queue = cards.filter { seen.insert($0.id).inserted }[...]
        var loaded: [String: ProxyPicture] = [:]
        var failed: [String] = []
        await withTaskGroup(of: (ProxySource, ProxyPicture?).self) { group in
            for _ in 0..<min(parallel, queue.count) {
                guard let card = queue.popFirst() else { break }
                group.addTask { (card, await fetch(card, session)) }
            }
            for await (card, picture) in group {
                if let picture { loaded[card.id] = picture } else { failed.append(card.name) }
                await progress(loaded.count + failed.count)
                if let next = queue.popFirst() {
                    group.addTask { (next, await fetch(next, session)) }
                }
            }
        }
        if !failed.isEmpty { throw Missing(names: failed.sorted()) }
        return loaded
    }

    private static func fetch(_ card: ProxySource, _ session: URLSession) async -> ProxyPicture? {
        do {
            let (data, response) = try await session.data(from: printURL(card.image))
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                log.error("Proxy picture of \(card.id, privacy: .public): HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)")
                return nil
            }
            if let picture = ProxyPicture(id: card.id, jpeg: data) { return picture }
            guard let converted = jpeg(from: data), let picture = ProxyPicture(id: card.id, jpeg: converted) else {
                log.error("Proxy picture of \(card.id, privacy: .public) is no picture ImageIO reads")
                return nil
            }
            return picture
        } catch {
            log.error("Proxy picture of \(card.id, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// Any picture ImageIO reads, as an RGB JPEG.
    static func jpeg(from data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let out = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? out as Data : nil
    }
}
