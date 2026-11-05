// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
import UIKit
@testable import YaoYing

final class YaoYingTests: XCTestCase {
    @MainActor
    private func fixture() -> Data {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 48), format: {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            return format
        }())
        return renderer.jpegData(withCompressionQuality: 1) { context in
            UIColor.gray.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 64, height: 48))
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 32, height: 24))
        }
    }

    private func stock(_ id: String) throws -> Stock {
        let app = Bundle(for: EditorModel.self)
        let url = try XCTUnwrap(app.url(forResource: "Stocks", withExtension: "json"))
        let stocks = try JSONDecoder().decode([Stock].self, from: Data(contentsOf: url))
        return try XCTUnwrap(stocks.first { $0.id == id })
    }

    func testCopiedAppBundleSupportsSigningPreparation() throws {
        let source = Bundle.main.bundleURL
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let copied = root.appendingPathComponent("App.app")
        try FileManager.default.copyItem(at: source, to: copied)
        let bundle = try XCTUnwrap(Bundle(url: copied))
        XCTAssertEqual(bundle.bundleIdentifier, "com.changyaoyu.yaoying.darkroom")
        if let plugins = bundle.builtInPlugInsURL, FileManager.default.fileExists(atPath: plugins.path) {
            let entries = try FileManager.default.contentsOfDirectory(at: plugins, includingPropertiesForKeys: nil)
            print("SIGNING_PROBE plugins=\(plugins.path) entries=\(entries.map(\.lastPathComponent))")
            for entry in entries {
                XCTAssertNotNil(Bundle(url: entry), "AltStore treats each plugin entry as a bundle: \(entry.lastPathComponent)")
            }
        } else { print("SIGNING_PROBE no plugin directory") }
    }

    func testImportRejectsOversizeWithoutReadingWholeFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try Data(repeating: 7, count: 4096).write(to: url)
        XCTAssertThrowsError(try BoundedPhotoFile.read(url, limit: 1024))
        XCTAssertEqual(try BoundedPhotoFile.read(url, limit: 4096).count, 4096)
    }

    func testGrainAndColorSpaceDefaults() throws {
        let delta = RenderOptions().delta(stock: try stock("kodak_portra_400"))
        XCTAssertEqual(delta["grain_active"] as? Bool, false)
        XCTAssertEqual(delta["input_cctf_decoding"] as? Bool, false)
        XCTAssertEqual(delta["output_color_space"] as? String, "sRGB")
    }

    func testBlackAndWhiteDoesNotInheritHiddenColorFilters() throws {
        var options = RenderOptions()
        options.film = "ilford_hp5_plus_400"
        options.paper = "ilford_multigrade_iv_rc"
        options.magenta = 0.3
        options.yellow = -0.3
        let delta = options.delta(stock: try stock(options.film))
        XCTAssertEqual(delta["m_filter_shift"] as? Double, 0)
        XCTAssertEqual(delta["y_filter_shift"] as? Double, 0)
        XCTAssertEqual(delta["y_filter_neutral"] as? Double, 68)
    }

    func testAdvancedFilmParametersAreSentToEngine() throws {
        var options = RenderOptions()
        options.scatter = 0.4
        options.couplers = 0.7
        options.glare = 2.0
        options.preflash = 0.2
        let delta = options.delta(stock: try stock(options.film))
        XCTAssertEqual(delta["halation_scatter_amount"] as? Double, 0.4)
        XCTAssertEqual(delta["dir_couplers_amount"] as? Double, 0.7)
        XCTAssertEqual(delta["dir_couplers_active"] as? Bool, true)
        XCTAssertEqual(delta["glare_amount"] as? Double, 2.0)
        XCTAssertEqual(delta["glare_active"] as? Bool, true)
        XCTAssertEqual(delta["preflash_exposure"] as? Double, 0.2)
        options.couplers = 0
        options.glare = 0
        let disabled = options.delta(stock: try stock(options.film))
        XCTAssertEqual(disabled["dir_couplers_active"] as? Bool, false)
        XCTAssertEqual(disabled["glare_active"] as? Bool, false)
    }

    func testMeterSelectionCanDisableAutomaticExposure() throws {
        var options = RenderOptions()
        let stock = try stock(options.film)
        XCTAssertEqual(options.delta(stock: stock)["auto_exposure_method"] as? String, "center_weighted")
        options.meter = "protect_highlights"
        XCTAssertEqual(options.delta(stock: stock)["auto_exposure_method"] as? String, "protect_highlights")
        XCTAssertEqual(options.delta(stock: stock)["auto_exposure"] as? Bool, true)
        options.meter = "custom"
        XCTAssertEqual(options.delta(stock: stock)["auto_exposure"] as? Bool, false)
    }

    func testSlideUsesScanPath() throws {
        let delta = RenderOptions().delta(stock: try stock("fujifilm_provia_100f"))
        XCTAssertEqual(delta["scan_film"] as? Bool, true)
    }

    func testActualMetalRenderAndStockRoundTrip() async throws {
        let engine = DarkroomEngine()
        let id = UUID()
        let original = try await engine.load(await fixture(), id: id)
        XCTAssertNotNil(UIImage(data: original))
        let options = RenderOptions()
        let color = try stock(options.film)
        let first = try await engine.render(id: id, options: options, stock: color)
        XCTAssertEqual(first.width, 64)
        XCTAssertEqual(first.height, 48)
        XCTAssertNotNil(UIImage(data: first.jpeg))
        var bw = options
        bw.film = "ilford_hp5_plus_400"
        bw.paper = "ilford_multigrade_iv_rc"
        let blackAndWhite = try await engine.render(id: id, options: bw, stock: try stock(bw.film))
        XCTAssertNotEqual(first.jpeg, blackAndWhite.jpeg)
        let restored = try await engine.render(id: id, options: options, stock: color)
        XCTAssertEqual(first.jpeg, restored.jpeg, "Switching stocks must not retain the B&W filter pack")
    }

    func testInvalidInputKeepsPreviousSource() async throws {
        let engine = DarkroomEngine()
        let id = UUID()
        _ = try await engine.load(await fixture(), id: id)
        do {
            _ = try await engine.load(Data("invalid".utf8), id: UUID())
            XCTFail("Invalid image unexpectedly decoded")
        } catch { /* the previous source must remain usable */ }
        let result = try await engine.render(id: id, options: RenderOptions(), stock: try stock("kodak_portra_400"))
        XCTAssertEqual(result.width, 64)
    }
}
