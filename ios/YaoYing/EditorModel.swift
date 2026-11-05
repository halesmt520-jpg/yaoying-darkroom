// SPDX-License-Identifier: GPL-3.0-or-later
// YaoYing iOS additions. GPL-3.0-or-later.
import SwiftUI
import Photos

@MainActor
final class EditorModel: ObservableObject {
    @Published var options = RenderOptions()
    @Published var original: UIImage?
    @Published var developed: UIImage?
    @Published var busy = false
    @Published var exporting = false
    @Published var error: String?
    @Published var notice: String?
    @Published var dimensions = ""
    let stocks: [Stock]
    private let engine = DarkroomEngine()
    private var imageID: UUID?
    private var jpeg: Data?
    private var renderedOptions: RenderOptions?
    private var revision = 0
    private var task: Task<Void, Never>?

    var films: [Stock] { stocks.filter { $0.stage == "filming" } }
    var film: Stock? { films.first { $0.id == options.film } }
    var papers: [Stock] {
        stocks.filter { $0.stage == "printing" && $0.monochrome == (film?.monochrome ?? false) }
    }
    var canExport: Bool {
        jpeg != nil && renderedOptions == options && !busy && !exporting
    }

    init() {
        do {
            guard let url = Bundle.main.url(forResource: "Stocks", withExtension: "json") else {
                throw DarkroomError.message("找不到胶片目录。")
            }
            stocks = try JSONDecoder().decode([Stock].self, from: Data(contentsOf: url))
        } catch {
            stocks = []
            self.error = error.localizedDescription
        }
    }

    func importPhoto(_ data: Data) async {
        guard !busy && !exporting else { return }
        revision += 1
        task?.cancel()
        busy = true
        let id = UUID()
        do {
            let originalData = try await engine.load(data, id: id)
            original = UIImage(data: originalData)
            developed = nil
            jpeg = nil
            renderedOptions = nil
            imageID = id
            dimensions = ""
            busy = false
            scheduleRender()
        } catch {
            busy = false
            self.error = error.localizedDescription
        }
    }

    func chooseFilm(_ id: String) {
        guard !exporting, let stock = films.first(where: { $0.id == id }) else { return }
        options.film = id
        if let target = stock.targetPrint, papers.contains(where: { $0.id == target }) {
            options.paper = target
        } else if !papers.contains(where: { $0.id == options.paper }), let paper = papers.first {
            options.paper = paper.id
        }
    }

    func scheduleRender() {
        guard let id = imageID, let stock = film, !exporting else { return }
        revision += 1
        let requested = revision
        let snapshot = options
        task?.cancel()
        busy = true
        task = Task {
            do {
                try await Task.sleep(for: .milliseconds(250))
                try Task.checkCancellation()
                let photo = try await engine.render(id: id, options: snapshot, stock: stock)
                guard !Task.isCancelled, requested == revision, id == imageID else { return }
                original = UIImage(data: photo.originalJPEG)
                developed = UIImage(data: photo.jpeg)
                jpeg = photo.jpeg
                renderedOptions = snapshot
                dimensions = "\(photo.width) × \(photo.height) · sRGB JPEG"
                busy = false
            } catch is CancellationError {
                // A newer request owns the busy state now.
            } catch {
                guard requested == revision, !Task.isCancelled else { return }
                busy = false
                self.error = error.localizedDescription
            }
        }
    }

    func reset() { options = RenderOptions() }

    func exportPhoto() async {
        guard canExport, let data = jpeg else { return }
        // Freeze the actual rendered bytes before crossing an async permission prompt.
        exporting = true
        defer { exporting = false }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            error = "请在系统设置中允许耀映暗房添加照片。"
            return
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
            }
            notice = "已保存到相册"
        } catch { self.error = error.localizedDescription }
    }
}
