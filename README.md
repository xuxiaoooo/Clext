# Clext

一个极致轻量的 macOS 菜单栏工具：清除文本格式、记录纯文本，以及区域截图并复制 PNG。

[下载最新版](https://github.com/xuxiaoooo/Clext/releases/latest)

## 功能

- **清除格式**：立即将当前剪贴板中的富文本转换为纯文本。
- **自动清除格式**：复制富文本后自动清理；关闭时停止全部剪贴板轮询。
- **纯文本记事本**：粘贴时始终去除格式，内容自动保存到本机。
- **区域截图**：按 `Control + Command + A`，拖选区域，松开后复制 PNG。
- **轻量退出**：`Command + W` 关闭当前窗口；两秒内再次按 `Command + Q` 退出。

Clext 只显示菜单栏图标，不占用 Dock。没有截图编辑器、账户体系、分析统计或第三方依赖。

## 安装

要求：macOS 14 或更高版本，Apple Silicon Mac。

1. 从 [GitHub Releases](https://github.com/xuxiaoooo/Clext/releases/latest) 下载 `Clext.zip`。
2. 解压并将 `Clext.app` 移到“应用程序”目录。
3. 打开应用。首次截图时，按系统提示允许“屏幕录制”权限。

当前版本使用本地签名。正式发布在本机固定使用 `Clext Local Code Signing` 证书，后续构建保持同一权限身份。首次打开如果 macOS 提示，右键点击应用并选择“打开”。

## 更新

打开菜单栏图标，进入 `Settings… → 检查更新…`。Clext 会读取 GitHub 最新正式 Release；发现新版本后，可打开发布页下载。

下载新版后，退出旧应用并替换 `Clext.app`。记事本和设置会保留。

## 数据与缓存

- 记事本保存在 `~/Library/Application Support/Clext/note.txt`。
- 自动清洗开关等少量设置保存在 macOS 用户默认设置中。
- 截图只写入系统剪贴板，不自动保存文件。
- 运行时不生成缓存，不上传笔记、剪贴板或截图。
- 更新检查使用临时网络会话，不保存响应缓存。

## 构建

只需要 Swift 命令行工具，不需要完整 Xcode。

```bash
# 构建 Release 应用，自动覆盖旧的 dist/Clext.app
./Scripts/build-app.sh

# 构建 Debug 应用
./Scripts/build-app.sh debug

# 生成 Release 应用、ZIP 和 SHA-256
./Scripts/package-release.sh

# 清理全部构建缓存和构建产物
./Scripts/build-app.sh clean

# 指定其他代码签名身份
CLEXT_CODESIGN_IDENTITY="你的证书名称" ./Scripts/build-app.sh
```

构建脚本优先使用 `Clext Local Code Signing`。将 `CLEXT_CODESIGN_IDENTITY` 设为 `-` 可显式使用 ad hoc 签名。

源代码位于 `Sources/Clext`，使用 AppKit、Carbon 和 ScreenCaptureKit。
