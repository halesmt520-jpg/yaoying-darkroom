# 耀映暗房 iOS 0.1.0 开发预览源码

这是基于 SpektraLab 的独立 iOS 衍生工程。产品名称暂用「耀映暗房」，源码目录和 Xcode target 为 `YaoYing`，默认 Bundle ID 为 `com.changyaoyu.yaoying.darkroom`。名称、Bundle ID 可在生成器与 Info.plist 中修改。

**当前交付的是源码工程，不是可安装 IPA。本环境为 Linux，没有 Xcode、Apple SDK、Metal 或 iPhone；尚未通过 Apple 平台编译、签名或真机测试。静态校验不能证明能运行。**

## 已实现的代码

- iPhone / iPad 中文 SwiftUI 界面，深色暗房布局。
- 系统相册选择器与文件导入；不请求整个相册的读取权限。
- 直接编译上游 C++20／Metal 引擎，使用原有光谱模型、profiles 与 LUT 数据。
- 从实际 profiles 生成胶片和相纸目录，包含反转片直接扫描和黑白相纸配对。
- 胶片曝光、相纸亮度、品红／黄色滤光、颗粒、光晕、35 mm／6×6 画幅。
- 250 ms 合并参数变化；串行引擎；旧结果不覆盖新参数；导出时冻结照片及参数。
- 原图切换、sRGB JPEG 编码、仅添加照片权限保存到相册。
- 关于页显示来源与完整许可证，构建阶段打包署名。

颗粒默认关闭，贴合真实、干净的照片偏好。无需模型 API Key、账号或远程服务器。

## 首版边界

导入后先缩放到最长边 2048 像素，显示和导出来自同一份 JPEG。这里的“原图”对比是解码、定向、缩放后的源图预览，不是全分辨率原文件。原文件不会修改。

输入最多 80 MB。相册使用文件传输表示，文件与相册均按块限量读取，超过上限即拒绝继续读取。JPEG / HEIF 为首批真机验收格式；RAW 能否打开取决于 iOS 对该文件的 ImageIO 支持，尚未承诺全格式 RAW。没有批量、裁剪、边框、半格拼接、编辑历史、持久照片库、P3／ProPhoto 输出或全分辨率导出。App 退出后当前编辑不会恢复。照片拍摄元数据不会透传到导出文件。

2048 像素是功能性限制，不是已测得的内存或性能保证。内存占用、颜色、方向及 GPU 支持均须真机验收。

## 在 Mac 上打开

1. 安装带 iOS SDK 与 Metal 工具链的完整 Xcode，选择它作为命令行开发工具。建议先使用能编译上游工程的 Xcode 26 系列；本工程部署目标为 iOS 17.0。
2. 在源码根目录执行：

   ```bash
   python3 ios/Tools/gen-project.py
   open ios/YaoYing.xcodeproj
   ```

3. 在 Xcode 的 **YaoYing → Signing & Capabilities** 中选择你自己的 Team。如 Bundle ID 不可用，换成自己唯一的 ID。无需把 Apple 密码或证书发给任何人。
4. 选择连接的 iPhone / iPad，点击 Run。根据设备与 Xcode 提示完成开发者模式、配对与信任。

这些步骤需要 Mac 与真实 Apple 开发环境。源码包不能直接用 Safari 安装。是否走个人开发调试、TestFlight 或其他分发方式，待编译验收后决定。

### 先验证无签名编译

在源码根目录执行：

```bash
xcodebuild -project ios/YaoYing.xcodeproj -scheme YaoYing \
  -configuration Debug -destination 'generic/platform=iOS' \
  -derivedDataPath ios/build CODE_SIGNING_ALLOWED=NO build
```

此命令产物未签名，不能据此宣称可安装。模拟器编译：

```bash
xcodebuild -project ios/YaoYing.xcodeproj -scheme YaoYing \
  -configuration Debug -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath ios/build-simulator CODE_SIGNING_ALLOWED=NO build
```

若模拟器 GPU 无法提供引擎所需功能，记录错误并在真机验证；不能跳过真实 Metal 渲染就宣称通过。

Xcode 的资源脚本会为当前 `iphoneos` 或 `iphonesimulator` 单独编译原项目的 Metal kernels，保留 safe / precise 数学参数，再复制原始 constants / profiles。它不会调用 macOS 的 `engine/build.sh bundle`，也不会复用 macOS metallib。不要把引擎 `.metal` 文件直接加入普通 Sources 编译阶段。

## 验证状态与验收步骤

本次还实际编译并运行了原引擎的纯 C++ 参数模块，成功加载 6 组胶片／相纸配置。它不使用 Metal，不能代替 iOS 渲染验证。

本次能运行的检查：生成器确定性、工程文件引用、胶片与相纸数据闭合、参数名与原引擎 schema 对应、原引擎和资源未修改、脚本语法及 plist／scheme 解析。

```bash
python3 ios/Tools/gen-project.py --check
python3 ios/Tests/check_project.py
bash -n ios/Tools/build-resources.sh
```

仍必须在 Mac / iPhone 上完成：

1. 无签名编译和个人 Team 签名安装均成功。
2. 首次打开，胶片目录加载，许可证四份全文可读。
3. 导入有方向标记的横向、竖向 JPEG / HEIF，以及一张透明 PNG，确认方向、颜色和透明区域处理。
4. Portra 400 + Portra Endura 渲染到可见图像；曝光、亮度、滤光各自能产生预期变化。
5. 快速拖动滑块和反复切换胶片，最终预览对应最后的参数。
6. 反转片不打印到相纸；黑白使用 Multigrade filter 2，彩色／黑白互换不残留另一组滤光参数。
7. 导出前修改参数会暂时禁用导出；保存权限拒绝时明确提示，授权后正常保存。
8. 保存结果与画布方向、尺寸、颜色一致；小图不被放大，最长边不超过 2048。
9. 多次换图、转屏、退后台再返回，记录崩溃、峰值内存和热量。至少覆盖一台 iOS 17 设备与一台较新设备。

没有完成以上步骤前，不发布安装包、不宣称正式可用。上游 engine 自身的 parity harness 仍需 Apple Metal 环境与 spektrafilm Python 参考工程，本次未运行。

## 来源和完整对应源码

上游：`https://github.com/JamesQiu2005/SpektraLab`

固定基线：`02d82b56cf65f0f8e802a708612edc4e9a4790af`

本次只新增 `ios/`，没有修改原引擎、原模型、胶片测量数据和原 macOS App。完整上游跟踪文件与新增 iOS 源码一并提供在源码包内；编译不依赖开发者自己的磁盘路径。

程序及新增代码沿用 GPL-3.0-or-later。Andrea Volpato 的 spektrafilm profiles / LUTs 保留 CC BY-SA 4.0，metal-cpp 保留 Apache-2.0。有关原文见根目录 `LICENSE.txt`、`license/` 与 `engine/third_party/metal-cpp/LICENSE.txt`；修改说明见 `ios/CHANGELOG.txt`。衍生产品名称独立，关于页保留原作者归属。

## Mac 上一键复核

```bash
bash ios/Tools/mac-review.command
```

脚本运行真实无签名设备编译、检查实际 App 内的资源，并运行模拟器 XCTest（包括真实 Metal 渲染及彩色／黑白切换回归）。会保留日志与 `.xcresult`。没有模拟器或 SDK 时明确失败，不自动安装依赖、不修改签名配置。仍需在真实 iPhone 上验证保存权限、方向与内存。新增的 XCTest 在本次 Linux 环境**未运行**。

如要让 Mac 上的 Codex 接手，直接把 `ios/CODEX_MAC_REVIEW.md` 的任务交给它执行。

## 当前只有 Windows 与 iPhone

使用 `ios/CODEX_WINDOWS_REVIEW.md`，通过 `.github/workflows/yaoying-ios-build.yml` 在 GitHub macOS runner 编译。无需你当前拥有 Mac，但需要你选择并授权上传的仓库。该配置已写入，尚未在任何仓库触发。

工作流产物 `YaoYing-unsigned.ipa` 仅在设备构建成功后产生，仍需个人签名才能安装。Windows 可考虑官方 AltServer / AltStore Classic 路径；以届时的系统和工具兼容性为准。云端只编译测试代码，不执行真实 Metal XCTest，不代表真机验收通过。
