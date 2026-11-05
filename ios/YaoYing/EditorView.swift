// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct EditorView: View {
    @StateObject private var model = EditorModel()
    @State private var picked: PhotosPickerItem?
    @State private var showFiles = false
    @State private var showAbout = false
    @State private var compare = false
    @State private var importing = false
    private let accent = Color(red: 0.89, green: 0.73, blue: 0.43)

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: 20) {
                        canvas(height: min(geometry.size.height * 0.52, 520))
                        if model.original != nil { controls }
                        else {
                            VStack(spacing: 10) {
                                Text("让光穿过胶片").font(.title2.weight(.medium))
                                Text("选择一张照片，配一卷胶片与一张相纸。")
                                    .font(.subheadline).foregroundStyle(.secondary)
                                Text("本地处理 · 不改变原片 · 首版最长边 2048 像素")
                                    .font(.caption).foregroundStyle(.secondary)
                            }.padding(.bottom, 20)
                        }
                    }.padding(16)
                }
            }
            .background(Color(red: 0.055, green: 0.06, blue: 0.065))
            .navigationTitle("耀映暗房")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showAbout = true } label: { Image(systemName: "info.circle") }
                        .accessibilityLabel("关于与开源许可")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { Task { await model.exportPhoto() } } label: {
                        Image(systemName: "square.and.arrow.down")
                    }.disabled(!model.canExport || importing).accessibilityLabel("保存到相册")
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 28) {
                    PhotosPicker(selection: $picked, matching: .images,
                                 preferredItemEncoding: .current) {
                        Label("相册", systemImage: "photo.on.rectangle")
                    }.disabled(model.busy || model.exporting || importing)
                    Button { showFiles = true } label: { Label("文件", systemImage: "folder") }
                        .disabled(model.busy || model.exporting || importing)
                    Spacer()
                    Button("重置") { model.reset() }
                        .disabled(model.original == nil || model.exporting || importing)
                }.font(.subheadline).padding().background(.ultraThinMaterial)
            }
            .tint(accent)
            .onChange(of: picked) { _, item in
                guard let item else { return }
                importing = true
                Task {
                    defer { importing = false; picked = nil }
                    do {
                        guard let photo = try await item.loadTransferable(type: ImportedPhoto.self) else {
                            throw DarkroomError.message("无法读取照片，请重试。")
                        }
                        await model.importPhoto(photo.data)
                    } catch { model.error = error.localizedDescription }
                }
            }
            .onChange(of: model.options) { _, _ in model.scheduleRender() }
            .fileImporter(isPresented: $showFiles, allowedContentTypes: [.image]) { result in
                importing = true
                Task {
                    defer { importing = false }
                    do {
                        let url = try result.get()
                        let access = url.startAccessingSecurityScopedResource()
                        defer { if access { url.stopAccessingSecurityScopedResource() } }
                        // File read happens off the UI thread; the security scope lives until it finishes.
                        let data = try await Task.detached { try BoundedPhotoFile.read(url) }.value
                        await model.importPhoto(data)
                    } catch { model.error = error.localizedDescription }
                }
            }
            .sheet(isPresented: $showAbout) { AboutView() }
            .alert("提示", isPresented: Binding(get: { model.error != nil || model.notice != nil },
                                                set: { if !$0 { model.error = nil; model.notice = nil } })) {
                Button("好") { model.error = nil; model.notice = nil }
            } message: { Text(model.error ?? model.notice ?? "") }
        }
    }

    private func canvas(height: CGFloat) -> some View {
        VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.5))
                if let image = compare ? model.original : (model.developed ?? model.original) {
                    Image(uiImage: image).resizable().scaledToFit().padding(8)
                } else {
                    Image(systemName: "camera.aperture").font(.system(size: 70, weight: .ultraLight))
                        .foregroundStyle(accent.opacity(0.5))
                }
                if model.busy || importing || model.exporting {
                    ProgressView(model.exporting ? "正在保存" : (importing ? "读取照片" : "正在冲印"))
                        .padding(16).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                }
            }.frame(height: height)
            HStack {
                Text(model.dimensions.isEmpty ? "光谱胶片与相纸模拟" : model.dimensions)
                    .font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Toggle("原图", isOn: $compare).toggleStyle(.button).font(.caption)
                    .disabled(model.original == nil)
            }
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("FILM / 胶片").font(.caption.monospaced()).foregroundStyle(accent)
            Picker("胶片", selection: Binding(get: { model.options.film }, set: { model.chooseFilm($0) })) {
                ForEach(model.films) { Text($0.name).tag($0.id) }
            }.pickerStyle(.menu)
            if model.film?.isSlide == true {
                Text("反转片直接扫描，无需相纸。 ").font(.caption).foregroundStyle(.secondary)
            } else {
                Picker("相纸", selection: $model.options.paper) {
                    ForEach(model.papers) { Text($0.name).tag($0.id) }
                }.pickerStyle(.menu)
            }
            Picker("胶片画幅", selection: $model.options.format) {
                Text("35 mm").tag(36.0)
                Text("中画幅 6×6").tag(56.0)
            }.pickerStyle(.segmented)
            Divider()
            control("胶片曝光", value: $model.options.filmExposure, range: -3...3, unit: " EV")
            if model.film?.isSlide != true {
                control("相纸亮度", value: $model.options.printBrightness, range: -2...2, unit: " EV")
                if model.film?.monochrome != true {
                    control("品红滤光", value: $model.options.magenta, range: -0.3...0.3)
                    control("黄色滤光", value: $model.options.yellow, range: -0.3...0.3)
                }
            }
            control("颗粒", value: $model.options.grain, range: 0...2)
            control("光晕", value: $model.options.halation, range: 0...4)
            Text("胶片曝光改变底片响应；相纸亮度调整最终明暗。颗粒默认关闭，可按照片需要添加。")
                .font(.caption).foregroundStyle(.secondary)
            Button("重新冲印") { model.scheduleRender() }.disabled(model.busy)
        }
        .disabled(model.exporting || importing)
        .padding(18).background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 14))
    }

    private func control(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, unit: String = "") -> some View {
        VStack(spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text(String(format: "%.2f", value.wrappedValue) + unit)
                    .monospacedDigit().foregroundStyle(.secondary)
            }.font(.subheadline)
            Slider(value: value, in: range)
        }
    }
}
