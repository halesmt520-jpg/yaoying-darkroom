# 2026-11-04 代码复核记录

范围：新增 iOS 代码、Xcode 生成器、打包／资源脚本、原引擎 C ABI 与参数协议。当前设备条件按 Windows + iPhone 设计，编译计划改为 GitHub 云端 macOS。暂未上传至任何用户仓库或触发云端构建。

## 发现并修复

**文件导入存在过量内存读取风险。** 旧版先 `Data(contentsOf:)` 或 Photos 的 Data 传输把完整文件载入内存，随后才检查 80 MB 上限。已改为 Photos 文件表示和共用的 `BoundedPhotoFile`，以最多 1 MiB 块读取，最多读取限制值加一字节后立即拒绝。仍由引擎入口二次检查大小。外部照片提供方创建临时表示本身的系统开销不在此读取上限的保证范围内。

**补齐验证缺口。** 旧版没有独立 iOS XCTest target。现已增加覆盖读取边界、默认色彩空间、黑白滤光隔离、反转片扫描、真实 Metal 渲染与胶片往返切换、错误导入保留旧源图的测试。测试已进入工程与 scheme，尚未在 Apple 平台执行，不能算通过。

## 已完成的实际检查

- Python 生成器与校验工具语法检查通过。
- iOS 生成器 `--check` 通过；工程包含 30 个应用编译输入、34 种胶片／相纸配置，23 个参数名对应原引擎 schema。
- plist 和 scheme XML 解析、脚本 bash 语法通过。
- 原 macOS 工程生成器 `--check` 通过；原引擎、profiles、LUT 和 macOS 应用无本次修改。
- 通过系统 g++ 实际编译 `engine/tests/dump_json.cpp` 与 `engine/src/core/*.cpp`，并运行到 `engine/resources`，成功生成 schema 与 6 组 stock-pair 参数及内部配置。该检查覆盖纯 C++ 参数和配置加载，不覆盖 C ABI 管线、Apple SDK、Metal、Swift 或画布。
- 编译纯 C++ 模块时 GCC 对上游 `setup_cache.cpp` 的缓存键 snprintf 长度发出潜在截断警告；模块正常编译运行。本次没有修改该上游实现，也没有将其报告为已解决。

## 尚未完成

- Apple SDK 下的 Swift / C++ 编译与 iOS Metal shader 编译。
- 新增 XCTest 的实际执行（包括大文件读取行为回归）。
- 无签名 IPA 生成、个人签名安装、真实 iPhone 验收。
- 方向、颜色、透明照片、相册授权、后台恢复、峰值内存和长时间稳定性。

## 后续入口

- 当前 Windows：`ios/CODEX_WINDOWS_REVIEW.md`。
- 云端构建：`.github/workflows/yaoying-ios-build.yml`，仅手动运行。
- Mac 日后可用：`bash ios/Tools/mac-review.command`。

云端 workflow 仅执行构建与 `build-for-testing`，不把无 GPU 的托管环境当作真实 Metal 测试。未签名 IPA 不能直接安装。只有实际签名并在用户 iPhone 验收，才能确认当前版本可用。
