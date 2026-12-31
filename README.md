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
  <img src="docs/images/opening.gif" width="260" alt="打开读过的书，直接从上次那一页展开">
  <img src="docs/images/curl.gif" width="260" alt="仿真翻页">
</p>

卷舒（Unfurl）是一款 Android 电子书阅读器。它不申请任何系统权限，连网络权限也没有，书和阅读进度只保存在手机上。支持 EPUB、PDF、MOBI、AZW3、TXT、DOCX、CAJ 等二十多种格式，提供立体书架、仿真翻页、八套会动的主题和细致的排版设置。

## 功能

- **立体书架**：书以 3D 模型排在一道浅浅的圆弧上，左右滑动浏览；也可以换成网格。没有封面的书会自动生成排版封面。
- **八套主题**：晴窗、流云、落樱、远山，星河、听雨、萤夏、极光。云在飘，雨在落，萤火虫慢慢飞；日夜可以各选一套，跟随系统切换。想省电时，动态背景可以关掉。
- **翻开即读**：点开一本书时，直接从上次读到的那一页展开，不用等加载；没读过的书先展开书名页。
- **TXT 章节随手改**：没认出来的章节，在正文里选中它，点“设为章节”；误认的句子，选中后点“取消章节”。格式相同的其他行可以一起处理，改错了随时撤销，不用写正则表达式。
- **一键导入**：选一次放书的文件夹，以后点一下就能把里面的新书全部导入，已经在书架上的自动略过。单独选文件时，会回到上次选择的位置。
- **仿真翻页与滚动阅读**：页面随手指卷起，由 Android 原生绘制（需要 Android 10 及以上）；也可以选平滑、覆盖或无动画。改用滚动阅读时，TXT 各章首尾相接，一路滚到底。
- **排版与配色**：十种配色；宋体、黑体或导入自己的字体；字号、行距、字间距、段间距、页边距都能调，可选两端对齐、加粗、首行缩进。
- **阅读细节**：音量键翻页、屏幕常亮、阅读时隐藏状态栏。亮度可以单独调节，离开应用后恢复系统亮度。
- **整理书架**：按最近阅读、最近添加或书名排序，搜索书名或作者，修改书在应用里显示的书名。
- **二十多种格式**：EPUB、PDF、MOBI、AZW、AZW3、FB2、TXT、MD、DOCX、DOC、RTF、HTML、MHTML、CBZ、CBR、CB7、CBT、PPTX、PPT、XPS、OXPS、DJVU、OFD、CAJ。
- **多语言界面**：简体中文、繁体中文、英文。

## 截图

<p align="center">
  <img src="docs/images/themes.png" width="780" alt="八套主题：晴窗、流云、落樱、远山、星河、听雨、萤夏、极光"><br>
  <sub>八套主题</sub>
</p>

<table>
  <tr>
    <td align="center"><img src="docs/images/chapters.png" width="250" alt="长按没认出来的章节名，点设为章节"><br><sub>选中一行，设为章节</sub></td>
    <td align="center"><img src="docs/images/similar.png" width="250" alt="格式相同的行可以一起设为章节"><br><sub>格式相同的一起处理</sub></td>
    <td align="center"><img src="docs/images/contents.png" width="250" alt="在目录里整理章节"><br><sub>在目录里整理</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/settings.png" width="250" alt="配色、亮度、字体和间距设置"><br><sub>配色、字体与间距</sub></td>
    <td align="center"><img src="docs/images/night.png" width="250" alt="黛蓝配色的阅读页"><br><sub>黛蓝配色</sub></td>
    <td align="center"><img src="docs/images/grid.png" width="250" alt="网格书架"><br><sub>网格书架</sub></td>
  </tr>
</table>

截图里的书都是为演示写的原创内容。

## 下载安装

从 [Releases](https://github.com/mahiroiii/unfurl/releases/latest) 下载最新的 APK 安装。

- 需要 Android 9 及以上；仿真翻页需要 Android 10 及以上。
- 第一次安装时，系统可能会要求你允许安装未知来源的应用。
- 从 2.0 升级时直接覆盖安装，不要先卸载。第一次打开时，书、阅读进度和设置会自动搬到新书架，核对无误后才清理旧数据。

## 隐私

卷舒不申请任何系统权限，连网络权限也没有。书和阅读进度只保存在你的手机上。一键导入只能看到你亲手选定的那个文件夹，随时可以取消。

## 从源码构建

需要：

- Flutter 3.50.4；
- JDK 21；
- Android SDK，含 platform android-36；
- Node.js。

Windows（PowerShell 7）：

```powershell
.\build.ps1               # 正式版，输出 dist\Unfurl.apk
.\build.ps1 -DebugBuild   # 可调试版，可在 chrome://inspect 中调试阅读页
```

Linux 或 macOS：

```bash
./build.sh           # 正式版，输出 dist/Unfurl.apk
DEBUG=1 ./build.sh   # 可调试版
```

构建所需的 Koodo Reader 文件都在 `koodo/` 里，本项目可以单独构建。想换用新版 Koodo Reader 的阅读引擎时，把环境变量 `KOODO_DIR` 设为完整的 Koodo Reader 仓库即可。

签名密钥保存在用户目录的 `.local/share/unfurl/signing/`，没有时会在第一次构建时生成。之后的构建都要用同一把密钥，才能覆盖安装。

测试：

```bash
flutter test               # 界面与书架几何
cd web && npm test         # TXT 章节识别与手动标记
```

## 目录

```
unfurl/
├── build.ps1、build.sh   构建 APK，输出到 dist/
├── NOTICE.md             代码来源与许可，列出哪些部分来自 Koodo Reader
├── LICENSE               许可证全文（AGPL-3.0）
├── lib/                  界面（Flutter）
│   ├── shelf/            书架：3D 几何与绘制、封面、导入
│   ├── reader/           阅读时的工具栏、目录、设置、选字工具条
│   ├── look/             主题、配色、动效、图标、界面文字
│   ├── ui/               通用控件
│   └── data/             书库、设置、导入与 2.0 数据迁移
├── shaders/              主题背景的片段着色器
├── assets/fonts/         界面用的宋体（思源宋体的子集）
├── android/              原生部分：窗口、文件选择、翻页动画、承载阅读页的 WebView
├── web/                  阅读页，打包进 APK 的 assets
│   ├── engine/           调用 Koodo Reader 的阅读引擎；TXT 章节、滚动阅读
│   ├── host/             连接 Flutter、Android 与引擎；旧数据的读取
│   └── build.mjs         打包脚本
├── test/、web/test/      测试
├── koodo/                来自 Koodo Reader 的文件（AGPL-3.0），详见 NOTICE.md
├── icon/                 图标源文件
└── docs/images/          README 用到的图片
```

界面由 Flutter 绘制，正文由下层的 WebView 排版：Flutter 画面是透明的，叠在正文上面，翻页动画由 Android 原生绘制。

图标先由 GPT 画出原稿（`icon/source.png`），再描成矢量母版（`icon/unfurl.svg`）；`android/app/src/main/res/drawable/ic_launcher_*.xml` 使用与母版相同的路径。

## 致谢与许可

阅读引擎来自开源阅读器 [Koodo Reader](https://github.com/koodo-reader/koodo-reader)（AGPL-3.0）。本项目以 AGPL-3.0 发布，见 [LICENSE](LICENSE)；从 Koodo Reader 取用的文件和第三方组件见 [NOTICE.md](NOTICE.md)。
