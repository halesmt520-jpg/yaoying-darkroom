// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import CoreTransferable
import UniformTypeIdentifiers

/// Read no more than the supported size, even when a provider reports a wrong size.
/// File representations avoid loading an unbounded Photos asset into Data first.
enum BoundedPhotoFile {
    static let maximumBytes = 80 * 1024 * 1024

    static func read(_ url: URL, limit: Int = maximumBytes) throws -> Data {
        guard limit > 0, limit < Int.max else {
            throw DarkroomError.message("无效的照片大小限制。")
        }
        let reader = try FileHandle(forReadingFrom: url)
        defer { try? reader.close() }
        var data = Data()
        while true {
            let count = min(1024 * 1024, limit - data.count + 1)
            guard let chunk = try reader.read(upToCount: count), !chunk.isEmpty else { return data }
            guard chunk.count <= limit - data.count else {
                throw DarkroomError.message("照片超过大小限制（最多 80 MB），请先缩小文件。")
            }
            data.append(chunk)
        }
    }
}

struct ImportedPhoto: Transferable, Sendable {
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            ImportedPhoto(data: try BoundedPhotoFile.read(received.file))
        }
    }
}
