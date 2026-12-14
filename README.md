# 卷舒 · Unfurl

一款 Android 离线电子书阅读器，书只保存在手机本地。主要特性：

- 立体弧形书架；
- 打开书时的翻开动画；
- 仿真翻页；
- 可调的阅读样式。

本项目以 AGPL-3.0 许可发布，见 [LICENSE](LICENSE)。阅读引擎来自 Koodo Reader，详见 [NOTICE.md](NOTICE.md)。

## 目录

```
unfurl/
├── build.sh          构建 APK，输出 dist/Unfurl.apk
├── NOTICE.md         代码来源与许可，列出哪些部分来自 Koodo Reader
├── LICENSE           许可证全文（AGPL-3.0）
├── tsconfig.json     让 esbuild 以严格模式打包本项目的代码
├── android/          原生外壳：WebView、系统栏、亮度、翻页动画
│   ├── AndroidManifest.xml
│   ├── java/app/unfurl/
│   └── res/          应用名、主题、图标
├── web/              界面（React），打包进 APK 的 assets
│   ├── src/          书架、阅读器、设置
│   ├── engine/       阅读页框架，调用 Koodo Reader 的阅读引擎
│   ├── locales/      界面文字（en、zh-CN、zh-TW）
│   ├── build.mjs     打包脚本
│   └── index.html
├── koodo/            来自 Koodo Reader 的文件（AGPL-3.0），详见 NOTICE.md
└── icon/             图标源文件
```

## 构建

需要：

- Android SDK，含 build-tools 35.0.0 和 platform android-35；
- JDK 21；
- Node.js；
- python3；
- openssl。

```bash
./build.sh                # 正式版
APK_DEBUG=1 ./build.sh    # 可调试版，可在 chrome://inspect 中调试 WebView
```

构建所需的 Koodo Reader 文件都在 `koodo/` 里，本项目可以单独构建。想换用新版 Koodo Reader 的阅读引擎时，可以让构建改为读取完整的 Koodo Reader 仓库：

```bash
KOODO_DIR=/path/to/koodo-reader ./build.sh
```

签名密钥在第一次构建时生成，保存在 `~/.local/share/unfurl/signing/`。之后的构建都使用这把密钥，才能覆盖安装。

## 图标

- `icon/source.png`：GPT 画的原稿。
- `icon/unfurl.svg`：据原稿描出的矢量母版。
- `android/res/drawable/ic_launcher_*.xml`：使用与母版相同的路径。
