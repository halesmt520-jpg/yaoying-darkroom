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
    var printBrightness = 0.0
    var magenta = 0.0
    var yellow = 0.0
    var grain = 0.0
    var halation = 1.0
    var scatter = 1.0
    var couplers = 1.0
    var glare = 0.0
    var preflash = 0.0
    var format = 36.0

    func delta(stock: Stock) -> [String: Any] {
        var result: [String: Any] = [
            "film_stock": film, "print_stock": paper,
            "exposure_compensation_ev": filmExposure,
            // Enlarger exposure increases print density: invert for a brightness UI.
            "print_exposure": pow(2, -printBrightness),
            "m_filter_shift": magenta, "y_filter_shift": yellow,
            "grain_active": grain > 0, "grain_amount": grain,
            "halation_active": halation > 0, "halation_amount": halation,
            "halation_scatter_amount": scatter,
            "dir_couplers_active": couplers > 0, "dir_couplers_amount": couplers,
            "preflash_exposure": preflash,
            "film_format_mm": format, "scan_film": stock.isSlide,
            "grain_sublayers_active": !stock.monochrome,
            "input_color_space": "sRGB", "input_cctf_decoding": false,
            "output_color_space": "sRGB", "output_cctf_encoding": true,
            "preview_long_edge": 1600,
            // Stable exports and comparisons; no random print glare in this first version.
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
