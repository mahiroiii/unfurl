# 来源与许可

卷舒（Unfurl）的界面、原生部分、图标和大部分逻辑是本项目自己写的，但**阅读引擎来自 Koodo Reader**（<https://github.com/koodo-reader/koodo-reader>，许可为 AGPL-3.0）。

按 AGPL-3.0 的规定，只要分发的应用包含下面第一部分的内容，整个应用就要以 AGPL-3.0 发布，并向用户提供完整源代码。因此本项目整体以 AGPL-3.0 发布，许可证全文见根目录的 [LICENSE](LICENSE)，源代码见 <https://github.com/mahiroiii/unfurl>。

## 一、来自 Koodo Reader（AGPL-3.0）

这些文件保存在本项目的 `koodo/` 目录中，路径与在 Koodo Reader 仓库中相同，取自 Koodo Reader `dev` 分支的 commit 7269faf（2026-11-27），没有修改。

| 内容 | 在 Koodo Reader 中的位置 | 用途 | 在本项目中的标记 |
|---|---|---|---|
| 阅读引擎 kookit | `src/assets/lib/kookit.min.js` | 解析、排版除 PDF 外的所有格式 | `web/engine/engine.js` 开头的 import |
| 引擎样式 | `public/lib/kookit-css/` | 引擎页面的样式 | `web/build.mjs` |
| CAJ 转 PDF | `src/utils/file/cajUtil.ts` | 打开 CAJ 文件 | `web/engine/engine.js` 开头的 import |
| 许可证全文 | `LICENSE` | 打包进 APK 的 `LICENSE.txt` | `web/build.mjs` |

本项目中参照 Koodo Reader 代码写成的部分，属于 AGPL-3.0 作品的衍生代码：

- `web/engine/engine.js`，文件开头已标明。具体是以下四处，每处都注明了出处：
  - `readerConfig()` 和 `bookCss()` 中的配置项与 ConfigService 结构，对应 `src/utils/reader/styleUtil.ts`。
  - `renditionOptions()`，即 `BookHelper.getRendition()` 的参数，对应 `src/containers/viewer/component.tsx`。
  - `loadFont()`，对应 `src/utils/reader/styleUtil.ts` 的字体加载。
  - 恢复阅读位置时使用的 `isFirst`，对应同一个 viewer 组件。

## 二、随 Koodo Reader 分发的第三方库

这些库随 Koodo Reader 一起分发，同样保存在 `koodo/public/lib/`，但不是 Koodo Reader 自己的代码。

| 库 | 位置 | 许可 |
|---|---|---|
| pdf.js 4.7.76 | `public/lib/pdfjs/` | Apache-2.0 |
| 7-Zip（7z-wasm） | `public/lib/7z-wasm/` | LGPL-2.1，并附带 unRAR 限制，详见目录中的 `License.txt` |
| libunrar（unRAR 的 WebAssembly 版） | `public/lib/libunrar/` | RARLAB 的 unRAR 许可：不得用于重建 RAR 压缩算法。目录中没有附带许可文件 |
| caj2pdf-rust | `public/lib/caj2pdf-rust/` | MIT |

## 三、npm 依赖

阅读引擎和 CAJ 转换所需的依赖，打包进 `engine.js`。

| 包 | 许可 |
|---|---|
| jszip | MIT 或 GPL-3.0-or-later 双许可，本项目按 MIT 使用 |
| mammoth | BSD-2-Clause |
| react、react-dom、react-device-detect、liteofd、@web-ppt/core、js-untar、fflate、rangy、underscore、marked、mhtml2html、buffer、chardet | MIT |

## 四、Flutter、字体与图标

| 内容 | 位置 | 许可 |
|---|---|---|
| Flutter 引擎与框架，及其附带的组件 | 编译进应用 | BSD-3-Clause 等，全文随应用打包在 `flutter_assets/NOTICES.Z` |
| AndroidX、Kotlin 标准库 | 由 Flutter 引入 | Apache-2.0 |
| 思源宋体（Noto Serif SC），© 2017-2023 Adobe | `assets/fonts/UnfurlSerif.ttf`：取其中的常用字，改名为 Unfurl Serif | [OFL-1.1](http://scripts.sil.org/OFL) |
| Lucide 图标 | `lib/look/glyphs.dart` 中的图形路径 | ISC，部分来自 Feather（MIT） |

Lucide 的许可声明：

> Copyright (c) for portions of Lucide are held by Cole Bemis 2013-2022 as part of Feather (MIT). All other copyright (c) for Lucide are held by Lucide Contributors 2022.
>
> Permission to use, copy, modify, and/or distribute this software for any purpose with or without fee is hereby granted, provided that the above copyright notice and this permission notice appear in all copies.
>
> THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN AN ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.

## 五、本项目自己的部分

- `lib/`、`shaders/`：Flutter 界面、书架与主题。
- `android/`：原生部分与翻页动画。
- `web/engine/` 中与引擎接口无关的部分：TXT 的章节识别与手动标记（`txt.js`）、滚动阅读（`scroll.js`）、MHTML 的读取（`mhtml.js`），以及 `engine.js` 中的手势识别和 PDF 阅读。
- `web/host/`：阅读页与应用之间的连接、旧数据的迁移。
- `icon/`：应用图标。先由 GPT 为本项目绘制，再描成矢量。
