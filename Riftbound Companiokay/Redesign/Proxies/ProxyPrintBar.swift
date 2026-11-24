//
//  ProxyPrintBar.swift
//  Riftbound Companiokay
//
//  The foot of the proxy screens: the paper (A4 or Letter, the region's at first), then Print, which loads the
//  pictures, writes the PDF and hands it to the share sheet (print, save to Files, AirDrop).
//

import SwiftUI
import UIKit

struct ProxyPrintBar: View {
    /// The sheet's cards in print order, one entry per copy.
    let cards: [ProxySource]
    /// The PDF's title and file name.
    let title: String
    let onError: (String) -> Void
    @AppStorage("proxyPaper") private var paperName = ProxyPaper.standard(region: Locale.current.region?.identifier).rawValue
    /// Pictures loaded so far while a sheet is being made.
    @State private var loaded: Int?
    @State private var file: SharedFile?

    private var paper: ProxyPaper { ProxyPaper(rawValue: paperName) ?? .a4 }

    var body: some View {
        let pages = ProxyLayout(paper: paper).pages(for: cards.count)
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Segmented(labels: ProxyPaper.allCases.map(\.label), selected: ProxyPaper.allCases.firstIndex(of: paper) ?? 0, height: 36) {
                    paperName = ProxyPaper.allCases[$0].rawValue
                }
                .frame(width: 148, height: 36)
                Text("Print at 100 % (actual size), not fit to page.")
                    .font(RiftFont.text(11.5))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            WideButton(text: label(pages: pages), fill: RiftColor.you, ink: .black, enabled: !cards.isEmpty && loaded == nil) {
                Task { await makeSheet() }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(Color.black.overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.08)).frame(height: 1) })
        .sheet(item: $file) { file in
            ActivityView(items: [file.url]).presentationDetents([.medium, .large])
        }
    }

    private func label(pages: Int) -> String {
        if let loaded { return "Loading pictures · \(loaded) of \(Set(cards.map(\.id)).count)" }
        return "Print \(cards.count) \(cards.count == 1 ? "card" : "cards") · \(pages) \(pages == 1 ? "page" : "pages")"
    }

    private func makeSheet() async {
        guard loaded == nil, !cards.isEmpty else { return }
        loaded = 0
        defer { loaded = nil }
        do {
            let pictures = try await ProxyPictures.load(cards) { loaded = $0 }
            let pdf = ProxyPDF.make(cards.compactMap { pictures[$0.id] }, paper: paper, title: title)
            file = SharedFile(url: try write(pdf))
            Haptics.success()
        } catch let missing as ProxyPictures.Missing {
            Haptics.error()
            let names = missing.names.prefix(2).joined(separator: ", ") + (missing.names.count > 2 ? " …" : "")
            onError("No picture for \(names). Check the connection and try again.")
        } catch {
            Haptics.error()
            onError("The sheet could not be saved: \(error.localizedDescription)")
        }
    }

    /// The PDF in a folder of its own in the temporary directory, the last sheet replaced.
    private func write(_ pdf: Data) throws -> URL {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent("Proxies", isDirectory: true)
        if files.fileExists(atPath: folder.path) { try files.removeItem(at: folder) }
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = title.components(separatedBy: CharacterSet(charactersIn: "/:\\")).joined(separator: "-")
        let url = folder.appendingPathComponent(name).appendingPathExtension("pdf")
        try pdf.write(to: url, options: .atomic)
        return url
    }
}

private struct SharedFile: Identifiable {
    let url: URL
    var id: URL { url }
}

/// The system share sheet for files.
private struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
