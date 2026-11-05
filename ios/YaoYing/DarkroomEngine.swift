// SPDX-License-Identifier: GPL-3.0-or-later
// Adapts SpektraLab's C ABI to an iOS serial renderer. GPL-3.0-or-later.
import Foundation
import CoreImage
import ImageIO
import UniformTypeIdentifiers

struct RenderedPhoto: Sendable {
    let jpeg: Data
    let originalJPEG: Data
    let width: Int
    let height: Int
}

actor DarkroomEngine {
    // A separate owner ensures C handles are released even when this actor is dropped.
    private final class Handles {
        var engine: OpaquePointer?
        var session: OpaquePointer?
        deinit {
            if let session { spk_session_release(session) }
            if let engine { spk_engine_destroy(engine) }
        }
    }
    private let handles = Handles()
    private let context = CIContext(options: [.cacheIntermediates: false])
    private var source: CGImage?
    private var sourceID: UUID?
    private var stockPair: String?

    private func engine() throws -> OpaquePointer {
        if let current = handles.engine { return current }
        guard let url = Bundle.main.url(forResource: "Engine", withExtension: nil) else {
            throw DarkroomError.message("找不到渲染资源，请重新构建 App。")
        }
        guard let handle = url.path.withCString({ spk_engine_create($0, nil) }) else {
            throw DarkroomError.message(String(cString: spk_last_error(nil)))
        }
        handles.engine = handle
        return handle
    }

    func load(_ data: Data, id: UUID) throws -> Data {
        guard data.count <= BoundedPhotoFile.maximumBytes else {
            throw DarkroomError.message("第一版支持 80 MB 以内的照片，请先缩小文件。")
        }
        guard let input = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(input, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 2048,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else {
            throw DarkroomError.message("无法解码照片。请尝试 JPEG 或 HEIF；RAW 支持取决于系统。")
        }
        // Finish decoding before replacing the previous working frame.
        let original = try encode(image)
        if let session = handles.session { spk_session_release(session) }
        handles.session = nil
        source = image
        sourceID = id
        stockPair = nil
        return original
    }

    func render(id: UUID, options: RenderOptions, stock: Stock) throws -> RenderedPhoto {
        try Task.checkCancellation()
        return try autoreleasepool {
            guard sourceID == id, let source else {
                throw DarkroomError.message("照片已切换，请重新冲印。")
            }
            let handle = try engine()
            let pair = options.film + "/" + options.paper
            if stockPair != pair, let session = handles.session {
                spk_session_release(session)
                handles.session = nil
            }
            let json = try JSONSerialization.data(withJSONObject: options.delta(stock: stock))
            let delta = String(decoding: json, as: UTF8.self)
            var reply: UnsafeMutablePointer<CChar>?
            defer { if let reply { spk_string_free(reply) } }
            if handles.session == nil {
                // Core Image converts the tagged source into *linear* sRGB float32.
                // The engine is told not to decode a transfer function a second time.
                guard let linear = CGColorSpace(name: CGColorSpace.extendedLinearSRGB) else {
                    throw DarkroomError.message("无法创建线性色彩空间。")
                }
                var pixels = [Float](repeating: 0, count: source.width * source.height * 4)
                let session: OpaquePointer? = pixels.withUnsafeMutableBytes { bytes in
                    context.render(CIImage(cgImage: source), toBitmap: bytes.baseAddress!,
                                   rowBytes: source.width * 16,
                                   bounds: CGRect(x: 0, y: 0, width: source.width, height: source.height),
                                   format: .RGBAf, colorSpace: linear)
                    var frame = spk_image(data: bytes.baseAddress!.assumingMemoryBound(to: Float.self),
                                          width: UInt32(source.width), height: UInt32(source.height), channels: 4)
                    return delta.withCString { spk_open(handle, &frame, $0, &reply) }
                }
                guard let session else { throw failure(handle) }
                handles.session = session
                stockPair = pair
            } else if let session = handles.session {
                let status = delta.withCString { spk_set_params(session, $0, &reply) }
                guard status == SPK_OK else { throw failure(handle) }
            }
            // An explicit output space is accepted by the C ABI; check the resolved space,
            // rather than silently attaching sRGB to a ProPhoto result.
            guard let reply,
                  let resolved = try JSONSerialization.jsonObject(with: Data(String(cString: reply).utf8)) as? [String: Any],
                  let params = resolved["params"] as? [String: Any],
                  params["output_color_space"] as? String == "sRGB" else {
                throw DarkroomError.message("引擎返回了未知色彩空间，已停止导出。")
            }
            var result = spk_result()
            defer { spk_result_free(&result) }
            // Work at the imported 2048 px cap. One render supplies both the canvas and file.
            guard spk_render(handles.session, "full", &result) == SPK_OK,
                  let pixels = result.rgba16 else { throw failure(handle) }
            let width = Int(result.width), height = Int(result.height)
            let rowBytes = Int(result.row_stride_px) * 8
            let owned = Data(bytes: pixels, count: rowBytes * height)
            guard let provider = CGDataProvider(data: owned as CFData),
                  let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let image = CGImage(width: width, height: height, bitsPerComponent: 16,
                                      bitsPerPixel: 64, bytesPerRow: rowBytes, space: space,
                                      bitmapInfo: CGBitmapInfo.byteOrder16Little.union(
                                        CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)),
                                      provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else {
                throw DarkroomError.message("无法读取冲印结果。")
            }
            // Apply the same output geometry to the rendered and original views.
            let transformed = try Self.applyGeometry(image, options: options, context: context)
            let transformedOriginal = try Self.applyGeometry(source, options: options, context: context)
            return RenderedPhoto(jpeg: try encode(transformed), originalJPEG: try encode(transformedOriginal),
                                 width: transformed.width, height: transformed.height)
        }
    }

    static func applyGeometry(_ image: CGImage, options: RenderOptions, context: CIContext) throws -> CGImage {
        let turns = ((options.quarterTurns % 4) + 4) % 4
        if turns == 0 && !options.flipHorizontal && !options.flipVertical && options.cropAspect == 0 { return image }
        var result = CIImage(cgImage: image)
        // Match the editor order: rotate first, then flip in output coordinates.
        if turns > 0 {
            let orientation: CGImagePropertyOrientation = turns == 1 ? .right : (turns == 2 ? .down : .left)
            result = result.oriented(orientation)
        }
        if options.flipHorizontal { result = result.oriented(.upMirrored) }
        if options.flipVertical { result = result.oriented(.downMirrored) }
        if options.cropAspect > 0 {
            let extent = result.extent
            let ratio = CGFloat(options.cropAspect)
            let aspect = extent.width >= extent.height ? ratio : 1 / ratio
            let width = min(extent.width, extent.height * aspect)
            let height = min(extent.height, extent.width / aspect)
            let crop = CGRect(x: extent.midX - width / 2, y: extent.midY - height / 2,
                              width: width, height: height).integral.intersection(extent)
            result = result.cropped(to: crop)
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let transformed = context.createCGImage(result, from: result.extent, format: .RGBA8, colorSpace: space) else {
            throw DarkroomError.message("无法调整照片方向。")
        }
        return transformed
    }

    private func failure(_ handle: OpaquePointer) -> DarkroomError {
        .message(String(cString: spk_last_error(handle)))
    }

    private func encode(_ image: CGImage) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw DarkroomError.message("无法创建 JPEG。")
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.95] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw DarkroomError.message("JPEG 编码失败。")
        }
        return data as Data
    }
}
