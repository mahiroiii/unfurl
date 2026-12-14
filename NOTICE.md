# 来源与许可

卷舒（Unfurl）的界面、原生外壳、图标和大部分逻辑是本项目自己写的，但**阅读引擎来自 Koodo Reader**（<https://github.com/koodo-reader/koodo-reader>，许可为 AGPL-3.0），另有几样资源也取自 Koodo Reader。

按 AGPL-3.0 的规定，只要分发的应用包含下面第一部分的内容，整个应用就要以 AGPL-3.0 发布，并向用户提供完整源代码。因此本项目整体以 AGPL-3.0 发布，许可证全文见根目录的 [LICENSE](LICENSE)。

## 一、来自 Koodo Reader（AGPL-3.0）

这些文件保存在本项目的 `koodo/` 目录中，路径与在 Koodo Reader 仓库中相同，取自 Koodo Reader `dev` 分支的 commit 7269faf（2026-11-27）。翻译文件只保留了用到的 36 个词条，其余文件都没有修改。

| 内容 | 在 Koodo Reader 中的位置 | 用途 | 在本项目中的标记 |
|---|---|---|---|
| 阅读引擎 kookit | `src/assets/lib/kookit.min.js` | 解析、排版除 PDF 外的所有格式 | `web/engine/engine.js` 开头的 import |
| 引擎样式 | `public/lib/kookit-css/` | 引擎页面的样式 | `web/build.mjs` |
| CAJ 转 PDF | `src/utils/file/cajUtil.ts` | 打开 CAJ 文件 | `web/engine/engine.js` 开头的 import |
| 界面翻译 | `src/assets/locales/*.json` 中的 36 个通用词条 | 各语言界面里的通用词，如“返回”“亮度” | `web/build.mjs` 的 `sharedKeys` |
| 许可证全文 | `LICENSE` | 打包进 APK 的 `LICENSE.txt` | `build.sh` |

本项目中参照 Koodo Reader 代码写成的部分，属于 AGPL-3.0 作品的衍生代码：

- `web/engine/engine.js`，文件开头已标明。具体是以下四处，每处都注明了出处：
  - `readerConfig()` 和 `bookCss()` 中的配置项与 ConfigService 结构，对应 `src/utils/reader/styleUtil.ts`。
  - `renditionOptions()`，即 `BookHelper.getRendition()` 的参数，对应 `src/containers/viewer/component.tsx`。
  - `loadFonts()`，对应 `src/utils/reader/styleUtil.ts` 的字体加载。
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

打包进 `app.js` 和 `engine.js`。其中 jszip、mammoth、liteofd、@web-ppt/core、js-untar、fflate、rangy、underscore、react-device-detect、buffer、chardet 是阅读引擎和 CAJ 转换所需的依赖。

| 包 | 许可 |
|---|---|
| react、react-dom、motion、i18next、react-i18next | MIT |
| lucide-react | ISC |
| @fontsource-variable/inter、@fontsource/jetbrains-mono | OFL-1.1 |
| jszip | MIT 或 GPL-3.0-or-later 双许可，本项目按 MIT 使用 |
| mammoth | BSD-2-Clause |
| liteofd、@web-ppt/core、js-untar、fflate、rangy、underscore、mhtml2html、react-device-detect、buffer、chardet | MIT |

## 四、本项目自己的部分

- `web/src/`：书架、阅读器、设置等界面。
- `web/engine/engine.js` 中与引擎接口无关的部分：手势识别、PDF 阅读。
- `web/engine/mhtml.js`、`web/engine/engine.css`。
- `android/`：原生外壳与翻页动画。
- `icon/`：应用图标。先由 GPT 为本项目绘制，再描成矢量。

这些文件已与 Koodo Reader 源码逐行比对过。共有的只有 `const { t } = useTranslation();` 这类通用写法，没有复制的代码。
