<p align="center">
  <img src="docs/images/icon.png" width="104" alt="卷舒的图标">
</p>

<h1 align="center">卷舒 · Unfurl</h1>

<p align="center">一款不申请任何权限的 Android 离线电子书阅读器</p>

<p align="center">
  <a href="https://github.com/mahiroiii/unfurl/releases/latest"><img src="https://img.shields.io/github/v/release/mahiroiii/unfurl?label=%E4%B8%8B%E8%BD%BD&color=d15b40" alt="下载最新版本"></a>
  <img src="https://img.shields.io/badge/Android-9%2B-2c2b27" alt="Android 9 及以上">
  <a href="LICENSE"><img src="https://img.shields.io/badge/%E8%AE%B8%E5%8F%AF-AGPL--3.0-2c2b27" alt="许可证 AGPL-3.0"></a>
</p>

<p align="center">
  <img src="docs/images/shelf.png" width="260" alt="立体书架">
  <img src="docs/images/reading.png" width="260" alt="阅读页">
  <img src="docs/images/curl.gif" width="260" alt="仿真翻页">
</p>

卷舒（Unfurl）是一款 Android 电子书阅读器。它不申请任何系统权限，连网络权限也没有，书和阅读进度只保存在手机上。支持 EPUB、PDF、MOBI、AZW3、TXT、DOCX、CAJ 等二十多种格式，提供立体书架、仿真翻页和细致的排版设置。

## 功能

- **立体书架**：书以 3D 模型排在一道浅浅的圆弧上，左右滑动浏览；也可以换成网格。没有封面的书会自动生成排版封面。
- **翻开即读**：点开一本书时，直接从上次读到的那一页展开，不用等加载；没读过的书展开第一页。
- **仿真翻页**：页面随手指卷起，由 Android 原生绘制（需要 Android 10 及以上）。也可以选平滑、覆盖或无动画，或者改用滚动阅读。
- **排版与配色**：六种配色；宋体、黑体或导入自己的字体；字号、行距、字间距、段间距、页边距都能调，可选两端对齐、加粗、首行缩进。
- **阅读细节**：音量键翻页、屏幕常亮、阅读时隐藏状态栏。亮度可以单独调节，离开应用后恢复系统亮度。
- **整理书架**：按最近阅读、最近添加或书名排序，搜索书名或作者，修改书在应用里显示的书名。
- **二十多种格式**：EPUB、PDF、MOBI、AZW、AZW3、FB2、TXT、MD、DOCX、DOC、RTF、HTML、MHTML、CBZ、CBR、CB7、CBT、PPTX、PPT、XPS、OXPS、DJVU、OFD、CAJ。
- **多语言界面**：简体中文、繁体中文、英文。

## 截图

<table>
  <tr>
    <td align="center"><img src="docs/images/opening.gif" width="250" alt="打开读过的书，直接从上次那一页展开"><br><sub>翻开即读：从上次那一页展开</sub></td>
    <td align="center"><img src="docs/images/settings.png" width="250" alt="配色、亮度、字体和间距设置"><br><sub>配色、字体与间距</sub></td>
    <td align="center"><img src="docs/images/settings-page.png" width="250" alt="版式、翻页动画和阅读模式设置"><br><sub>翻页动画与阅读模式</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/toc.png" width="250" alt="目录"><br><sub>目录</sub></td>
    <td align="center"><img src="docs/images/night.png" width="250" alt="夜读配色的阅读页"><br><sub>夜读配色</sub></td>
    <td align="center"><img src="docs/images/grid.png" width="250" alt="网格书架"><br><sub>网格书架</sub></td>
  </tr>
</table>

截图里的书都是为演示写的原创内容。

## 下载安装

从 [Releases](https://github.com/mahiroiii/unfurl/releases/latest) 下载最新的 APK 安装。

- 需要 Android 9 及以上；仿真翻页需要 Android 10 及以上。
- 第一次安装时，系统可能会要求你允许安装未知来源的应用。

## 隐私

卷舒不申请任何系统权限，连网络权限也没有。书和阅读进度只保存在你的手机上。

## 从源码构建

需要：

- Android SDK，含 build-tools 35.0.0 和 platform android-35；
- JDK 21；
- Node.js；
- python3；
- openssl。

```bash
./build.sh                # 正式版，输出 dist/Unfurl.apk
APK_DEBUG=1 ./build.sh    # 可调试版，可在 chrome://inspect 中调试 WebView
```

构建所需的 Koodo Reader 文件都在 `koodo/` 里，本项目可以单独构建。想换用新版 Koodo Reader 的阅读引擎时，可以让构建改为读取完整的 Koodo Reader 仓库：

```bash
KOODO_DIR=/path/to/koodo-reader ./build.sh
```

签名密钥在第一次构建时生成，保存在 `~/.local/share/unfurl/signing/`。之后的构建都使用这把密钥，才能覆盖安装。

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
├── icon/             图标源文件
└── docs/images/      README 用到的图片
```

图标先由 GPT 画出原稿（`icon/source.png`），再描成矢量母版（`icon/unfurl.svg`）；`android/res/drawable/ic_launcher_*.xml` 使用与母版相同的路径。

## 致谢与许可

阅读引擎来自开源阅读器 [Koodo Reader](https://github.com/koodo-reader/koodo-reader)（AGPL-3.0）。本项目以 AGPL-3.0 发布，见 [LICENSE](LICENSE)；从 Koodo Reader 取用的文件和第三方组件见 [NOTICE.md](NOTICE.md)。
