# Windows + iPhone：交给本地 Codex 的任务

用户暂时没有 Mac，当前可用设备为 Windows 电脑和 iPhone。请继续完成耀映暗房的代码检查，并利用 GitHub Actions 的 macOS runner 编译；不要要求用户先找 Mac。

## 先在本地检查

- 在源码根目录读取 AGENTS.md、ios/README.zh-CN.md、ios/REVIEW.md 和本任务。
- 运行 `python ios/Tools/gen-project.py --check`。`check_project.py` 中的 bash 校验需要 Git Bash / WSL；可在云端统一运行，不把缺少本地 bash 当成 App 缺陷。
- 检查 `.github/workflows/yaoying-ios-build.yml`，该工作流仅手动触发、只读仓库，不包含 Apple 证书与密码，不发布。
- Windows 无法运行本项目的 Xcode / Metal 构建。不要用本地检查通过替代云端实际编译。

## 再进行云端构建

1. 使用用户明确选定并授权上传的 GitHub 仓库。当前没有指定仓库，也没有授权公开上传；先把本地修改准备完整，再请用户提供或选择目标仓库与可见性。不要把照片、Apple 凭据或其他项目文件上传。
2. 上传的是**解压后的源文件**，不是只上传 zip。保留 `.github/workflows/yaoying-ios-build.yml`；根目录应直接含 `engine/`、`ios/`。检查原项目 `.gitignore` 没有排除生成的 iOS 工程和资源。
3. 目标仓库默认分支中出现该工作流后，从 Actions 手动运行 `YaoYing iOS cloud build`。云端资源使用用户的 Actions 配额；不要启用付费 runner 或购买额度。
4. 查看首个失败步骤的原始日志，修复代码再重跑。不要删掉失败的检查或改成只打印“通过”。工程新增／删除文件后重新生成 project.pbxproj。
5. 通过后下载 artifact。工作流会产生无签名 iPhone IPA、设备构建日志和模拟器 app／XCTest **编译**日志。`build-for-testing` 没有运行测试，不能称“测试通过”。

## 安装到 iPhone

云端 IPA 为自编译、未加密、未签名的衍生应用。先确认全部构建步骤成功，再评估用 Windows 上 AltServer / AltStore Classic 进行个人签名安装。具体安装路径需核实当前 Windows、iOS、工具版本与用户账户限制；免费账号可能需要周期刷新。

只从 https://altstore.io/ 和其官方说明获取软件。Apple 登录在用户自己的本机工具中完成，不向聊天发送密码、验证码、证书私钥。不要购买企业证书或代签。

安装后按 README 真机清单检查真实 Metal 渲染、照片导入、保存权限、2048 像素限制、方向、颜色及内存。任何签名或设备兼容失败都保留具体证据，不声称“已可用”。

## 完成标准

明确区分以下状态：静态检查、云端设备编译、模拟器测试代码编译、实际 XCTest 运行、个人签名安装、真机功能验收。交付日志与真实结果，以及剩余未完成项。
