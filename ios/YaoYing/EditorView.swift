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
    @State private var selectedSection: EditingSection = .film

    private enum EditingSection: String, CaseIterable, Identifiable {
        case film = "胶片", exposure = "曝光", color = "色调", texture = "质感", format = "画幅"
        var id: String { rawValue }
        var symbol: String {
            switch self {
            case .film: "film"
            case .exposure: "sun.max"
            case .color: "slider.horizontal.3"
            case .texture: "sparkles"
            case .format: "aspectratio"
            }
        }
    }
    private let accent = Color(red: 0.89, green: 0.73, blue: 0.43)

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                VStack(spacing: 0) {
                    canvas
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 12)

                    if model.original != nil {
                        sectionBar
                        controls
                            .frame(height: min(max(geometry.size.height * 0.31, 190), 270))
                    } else {
                        VStack(spacing: 8) {
                            Text("让光穿过胶片").font(.title3.weight(.medium))
                            Text("从相册或文件选择一张照片，开始冲印。")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 22)
                    }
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

    private var canvas: some View {
        ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.5))
            if let image = compare ? model.original : (model.developed ?? model.original) {
                Image(uiImage: image).resizable().scaledToFit().padding(6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Image(systemName: "camera.aperture")
                    .font(.system(size: 64, weight: .ultraLight))
                    .foregroundStyle(accent.opacity(0.5))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if model.original != nil {
                Button { compare.toggle() } label: {
                    Text(compare ? "返回效果" : "原图")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(.black.opacity(0.65), in: Capsule())
                }
                .accessibilityLabel(compare ? "返回冲印效果" : "查看原图")
                .padding(12)
            }
            if model.busy || importing || model.exporting {
                ProgressView(model.exporting ? "正在保存" : (importing ? "读取照片" : "正在冲印"))
                    .padding(14).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .clipped()
        .accessibilityElement(children: .contain)
    }

    private var sectionBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(EditingSection.allCases) { section in
                    Button { selectedSection = section } label: {
                        VStack(spacing: 5) {
                            Image(systemName: section.symbol).font(.system(size: 16, weight: .medium))
                            Text(section.rawValue).font(.caption2.weight(.medium))
                        }
                        .frame(minWidth: 58, minHeight: 48)
                        .foregroundStyle(selectedSection == section ? accent : Color.secondary)
                        .background(selectedSection == section ? accent.opacity(0.12) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selectedSection == section ? .isSelected : [])
                }
            }.padding(.horizontal, 16)
        }
        .padding(.vertical, 7)
        .background(Color.white.opacity(0.025))
    }

    private var controls: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                HStack {
                    Text(selectedSection.rawValue).font(.subheadline.weight(.semibold))
                    Spacer()
                    if !model.dimensions.isEmpty {
                        Text(model.dimensions).font(.caption2).foregroundStyle(.secondary)
                            .lineLimit(1).minimumScaleFactor(0.75)
                    }
                }
                switch selectedSection {
                case .film:
                    Picker("胶片", selection: Binding(get: { model.options.film }, set: { model.chooseFilm($0) })) {
                        ForEach(model.films) { Text($0.name).tag($0.id) }
                    }.pickerStyle(.menu)
                    if model.film?.isSlide == true {
                        Text("反转片直接扫描，无需相纸。")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        Picker("相纸", selection: $model.options.paper) {
                            ForEach(model.papers) { Text($0.name).tag($0.id) }
                        }.pickerStyle(.menu)
                    }
                case .exposure:
                    Picker("测光方式", selection: $model.options.meter) {
                        Text("原版默认").tag("center_weighted")
                        Text("均衡测光").tag("balanced")
                        Text("中央测光").tag("center")
                        Text("保护高光").tag("protect_highlights")
                        Text("保护阴影").tag("protect_shadows")
                        Text("手动").tag("custom")
                    }.pickerStyle(.menu)
                    control("胶片曝光", value: $model.options.filmExposure, range: -3...3, unit: " EV")
                    if model.film?.isSlide != true {
                        control("相纸亮度", value: $model.options.printBrightness, range: -2...2, unit: " EV")
                    }
                case .color:
                    if model.film?.isSlide == true {
                        Text("反转片直接扫描，不使用相纸滤光。")
                            .font(.subheadline).foregroundStyle(.secondary)
                    } else if model.film?.monochrome == true {
                        Text("黑白相纸使用中性滤光设置。")
                            .font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        control("品红滤光", value: $model.options.magenta, range: -0.3...0.3)
                        control("黄色滤光", value: $model.options.yellow, range: -0.3...0.3)
                        control("相纸预闪", value: $model.options.preflash, range: 0...1)
                    }
                case .texture:
                    control("颗粒", value: $model.options.grain, range: 0...2)
                    control("光晕", value: $model.options.halation, range: 0...4)
                    Toggle("移除防光晕层", isOn: $model.options.antihalationRemoved)
                    control("光晕高光增强", value: $model.options.highlightBoost, range: 0...8, unit: " EV")
                    control("高光余量", value: $model.options.highlightHeadroom, range: 0...8, unit: " EV")
                    control("光散射", value: $model.options.scatter, range: 0...1)
                    if model.film?.monochrome != true {
                        control("成色剂耦合", value: $model.options.couplers, range: 0...1.5)
                    }
                    if model.film?.isSlide != true {
                        control("相纸眩光", value: $model.options.glare, range: 0...30)
                    }
                case .format:
                    Text("胶片画幅").font(.subheadline)
                    Picker("胶片画幅", selection: $model.options.format) {
                        Text("35 mm").tag(36.0)
                        Text("中画幅 6×6").tag(56.0)
                    }.pickerStyle(.segmented)
                    Picker("裁剪比例", selection: $model.options.cropAspect) {
                        Text("原始").tag(0.0)
                        Text("1:1").tag(1.0)
                        Text("3:2").tag(1.5)
                        Text("4:3").tag(4.0 / 3.0)
                        Text("16:9").tag(16.0 / 9.0)
                    }.pickerStyle(.menu)
                    HStack(spacing: 20) {
                        Button { model.options.quarterTurns = (model.options.quarterTurns + 1) % 4 } label: {
                            Label("旋转", systemImage: "rotate.right")
                        }
                        Button { model.options.flipHorizontal.toggle() } label: {
                            Label("水平翻转", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                        }
                        Button { model.options.flipVertical.toggle() } label: {
                            Label("垂直翻转", systemImage: "arrow.up.and.down")
                        }
                    }.font(.caption)
                    Text("胶片画幅影响模拟；裁剪、旋转和翻转同时用于预览与导出。")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20).padding(.vertical, 16)
        }
        .disabled(model.exporting || importing)
        .background(Color.white.opacity(0.035))
    }

    private func control(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, unit: String = "") -> some View {
        VStack(spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text(String(format: "%.2f", value.wrappedValue) + unit)
                    .monospacedDigit().foregroundStyle(.secondary)
            }.font(.caption)
            Slider(value: value, in: range)
        }
    }
}
