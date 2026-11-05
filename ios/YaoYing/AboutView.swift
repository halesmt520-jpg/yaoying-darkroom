// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var license = ""
    var body: some View {
        NavigationStack {
            List {
                Section("耀映暗房 · 开发预览版") {
                    Text("为 iPhone 与 iPad 新建的独立界面，基于 SpektraLab 开源 C++／Metal 引擎。所有处理在设备本地完成。")
                    Text("首版最长边 2048 像素，sRGB JPEG 输出。尚需 Mac 编译及真机验证。")
                }
                Section("作者与来源") {
                    Link("SpektraLab · JamesQiu2005 及贡献者", destination: URL(string: "https://github.com/JamesQiu2005/SpektraLab")!)
                    Text("Film simulation model, profiles and LUTs by Andrea Volpato (spektrafilm), CC BY-SA 4.0. Profiles and LUTs are unmodified.")
                    Link("spektrafilm · Andrea Volpato", destination: URL(string: "https://github.com/andreavolpato/spektrafilm")!)
                    Text("本版本新增 iOS 界面、桥接与构建配置。原有作者署名保留。完整对应源码随开发源码包提供；再分发时需同时提供本版本对应源码。")
                    Text("非官方衍生版本，与 Kodak、Fujifilm、Ilford 等品牌无隶属关系。")
                }
                Section("许可证原文") {
                    ForEach(["Application-GPL-3.0.txt", "Profiles-CC-BY-SA-4.0.txt", "metal-cpp-Apache-2.0.txt", "CHANGELOG.txt"], id: \.self) { name in
                        Button(name) {
                            if let url = Bundle.main.url(forResource: name, withExtension: nil, subdirectory: "Licenses") {
                                license = (try? String(contentsOf: url, encoding: .utf8)) ?? "无法读取许可证"
                            } else { license = "许可证缺失，请重新构建。" }
                        }
                    }
                }
                if !license.isEmpty {
                    Section("原文") { Text(license).font(.caption.monospaced()).textSelection(.enabled) }
                }
            }
            .navigationTitle("关于耀映暗房")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
}
