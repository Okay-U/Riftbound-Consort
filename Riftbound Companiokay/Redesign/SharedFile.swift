//
//  SharedFile.swift
//  Riftbound Companiokay
//
//  A file made to be shared (the proxy PDF, the deck image) and the system share sheet that hands it on:
//  print, save to Files or Photos, AirDrop.
//

import SwiftUI
import UIKit

struct SharedFile: Identifiable {
    let url: URL
    var id: URL { url }

    /// `data` as `name.ext` in a folder of its own in the temporary directory, the folder's last file replaced.
    static func write(_ data: Data, folder: String, name: String, ext: String) throws -> SharedFile {
        let files = FileManager.default
        let dir = files.temporaryDirectory.appendingPathComponent(folder, isDirectory: true)
        if files.fileExists(atPath: dir.path) { try files.removeItem(at: dir) }
        try files.createDirectory(at: dir, withIntermediateDirectories: true)
        let safe = name.components(separatedBy: CharacterSet(charactersIn: "/:\\")).joined(separator: "-")
        let url = dir.appendingPathComponent(safe.isEmpty ? folder : safe).appendingPathExtension(ext)
        try data.write(to: url, options: .atomic)
        return SharedFile(url: url)
    }
}

/// The system share sheet for files.
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
