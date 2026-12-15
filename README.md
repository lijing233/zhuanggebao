# 装个包

macOS 菜单栏 APK 安装与 Android 投屏工具。

[下载首页](https://lijing233.github.io/zhuanggebao/) · [版本下载](https://github.com/lijing233/zhuanggebao/releases/latest)

支持 macOS 14 及以上，适用于 Apple 芯片和 Intel Mac。通用版内置 ADB、scrcpy 和 AAPT。手机需要开启 USB 调试并授权 Mac。

打开 DMG 后，把应用拖进「应用程序」。通过菜单栏的小包裹查看下载目录及其子文件夹中最新的 APK、拖入 APK 安装或启动投屏。双击 APK 安装可在设置中启用。

## 本地构建

使用 Xcode 命令行工具运行 `bash build.sh`。这个构建会查找本机安装的工具。独立版打包使用 `bash dmg.sh`，构建依赖见 `bundle-tools.sh`。模拟测试运行 `bash test.sh`。
