// SPDX-License-Identifier: GPL-3.0-or-later
// YaoYing iOS additions, 2026-11-04. GPL-3.0-or-later.
import Foundation

struct Stock: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let stage: String
    let type: String
    let targetPrint: String?
    let monochrome: Bool
    var isSlide: Bool { stage == "filming" && type == "positive" }
}

struct RenderOptions: Codable, Equatable, Sendable {
    var film = "kodak_portra_400"
    var paper = "kodak_portra_endura"
    var filmExposure = 0.0
    // Retain the original meter until the user selects another method.
    var meter = "center_weighted"
    var printBrightness = 0.0
    var magenta = 0.0
    var yellow = 0.0
    var grain = 0.0
    var halation = 1.0
    var antihalationRemoved = false
    var highlightBoost = 0.0
    var highlightHeadroom = 4.0
    var scatter = 1.0
    var couplers = 1.0
    var glare = 0.0
    var preflash = 0.0
    var format = 36.0
    var quarterTurns = 0
    var flipHorizontal = false
    var flipVertical = false
    // Zero keeps the full frame; otherwise use the long-edge / short-edge ratio.
    var cropAspect = 0.0

    func delta(stock: Stock) -> [String: Any] {
        var wireMeter = meter
        if meter == "custom" { wireMeter = "center_weighted" }
        var result: [String: Any] = [
            "film_stock": film, "print_stock": paper,
            "exposure_compensation_ev": filmExposure,
            "auto_exposure": meter != "custom",
            "auto_exposure_method": wireMeter,
            // Enlarger exposure increases print density: invert for a brightness UI.
            "print_exposure": pow(2, -printBrightness),
            "m_filter_shift": magenta, "y_filter_shift": yellow,
            "grain_active": grain > 0, "grain_amount": grain,
            "halation_active": halation > 0, "halation_amount": halation,
            "antihalation_removed": antihalationRemoved,
            "halation_boost_ev": highlightBoost,
            "halation_headroom_ev": highlightHeadroom,
            "halation_scatter_amount": scatter,
            "dir_couplers_active": couplers > 0, "dir_couplers_amount": couplers,
            "preflash_exposure": preflash,
            "film_format_mm": format, "scan_film": stock.isSlide,
            "grain_sublayers_active": !stock.monochrome,
            "input_color_space": "sRGB", "input_cctf_decoding": false,
            "output_color_space": "sRGB", "output_cctf_encoding": true,
            "preview_long_edge": 1600,
            // Glare is off by default; when enabled it is stochastic.
            "glare_active": glare > 0, "glare_amount": glare
        ]
        if stock.monochrome {
            result["m_filter_neutral"] = 0.0
            // Upstream resources_product/paper_grades.json, Multigrade filter 2.
            result["m_filter_shift"] = 0.0
            result["y_filter_shift"] = 0.0
            result["c_filter_neutral"] = 0.0
            result["y_filter_neutral"] = 68.0
            result["enlarger_illuminant"] = "TH-KG3"
        }
        return result
    }
}

enum DarkroomError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self { case .message(let text): return text }
    }
}
