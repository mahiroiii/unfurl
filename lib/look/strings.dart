import 'dart:ui';

/// The languages of the interface.
enum Language { zhHans, zhHant, en }

/// The language of the device, re-read when it changes.
Language language = _detect();

void refreshLanguage() => language = _detect();

Language _detect() {
  final locale = PlatformDispatcher.instance.locale;
  if (locale.languageCode != 'zh') return Language.en;
  final traditional =
      locale.scriptCode == 'Hant' ||
      (locale.scriptCode == null && const {'TW', 'HK', 'MO'}.contains(locale.countryCode));
  return traditional ? Language.zhHant : Language.zhHans;
}

/// Every text of the interface, in each language. `{…}` marks a value.
enum Term {
  // The shelf
  library('书架', '書架', 'Library'),
  bookCount('{n} 本书', '{n} 本書', '{n} books'),
  search('搜索', '搜尋', 'Search'),
  searchHint('搜索书名或作者', '搜尋書名或作者', 'Search title or author'),
  noMatch('没有找到相关图书', '沒有找到相關圖書', 'No matching books'),
  importBooks('导入图书', '匯入圖書', 'Import books'),
  importing('正在导入 {a}/{b}', '正在匯入 {a}/{b}', 'Importing {a} of {b}'),
  imported('已导入 {n} 本书', '已匯入 {n} 本書', 'Imported {n} books'),
  importedSkipped(
    '另有 {n} 本已在书架上，已略过',
    '另有 {n} 本已在書架上，已略過',
    '{n} already on the shelf were skipped',
  ),
  chooseFiles('选择文件', '選擇檔案', 'Choose files'),
  chooseFolder('选择文件夹', '選擇資料夾', 'Choose a folder'),
  addFolder('添加文件夹', '新增資料夾', 'Add folder'),
  removeFolder('移除文件夹', '移除資料夾', 'Remove folder'),
  importAll('一键导入', '一鍵匯入', 'Import new books'),
  importCount('一键导入（{n}）', '一鍵匯入（{n}）', 'Import {n} books'),
  folderHint(
    '选一个放书的文件夹，以后点一下，就能把里面的新书全部导入，已经在书架上的会自动略过。',
    '選一個放書的資料夾，以後點一下，就能把裡面的新書全部匯入，已經在書架上的會自動略過。',
    'Share the folder you keep books in. From then on one tap imports everything new in it and skips what is already here.',
  ),
  folderLimit(
    '系统不允许共享“下载”本身，可以选它里面的子文件夹；或者点“选择文件”，在右上角菜单里全选。',
    '系統不允許共用「下載」本身，可以選它裡面的子資料夾；或者點「選擇檔案」，在右上角選單裡全選。',
    'Android does not share the Download folder itself. Pick a folder inside it, or choose files and select all.',
  ),
  scanning('正在查看文件夹…', '正在查看資料夾…', 'Looking through your folders…'),
  foundNew('发现 {n} 本新书', '發現 {n} 本新書', '{n} new books'),
  foundNone('没有新书', '沒有新書', 'Nothing new'),
  skippedKnown('已略过 {n} 本在书架上的', '已略過 {n} 本在書架上的', '{n} already on the shelf'),
  removedBefore('曾移除', '曾移除', 'Removed before'),
  folderGone('读不到这个文件夹', '讀不到這個資料夾', 'This folder cannot be read'),
  already('书架中已有这本书', '書架中已有這本書', 'Already in your library'),
  allKnown('这 {n} 本都已在书架上', '這 {n} 本都已在書架上', 'All {n} are already on the shelf'),
  unsupported('不支持的文件格式', '不支援的檔案格式', 'Unsupported file format'),
  importFailed('导入失败', '匯入失敗', 'Import failed'),
  error('出错了', '出錯了', 'Something went wrong'),
  emptyTitle('书架还空着', '書架還空著', 'Your shelf is empty'),
  emptyHint(
    '导入 EPUB、PDF、TXT 等格式的电子书，开始阅读',
    '匯入 EPUB、PDF、TXT 等格式的電子書，開始閱讀',
    'Import EPUB, PDF, TXT and more to start reading',
  ),
  continueReading('继续阅读', '繼續閱讀', 'Continue reading'),
  startReading('开始阅读', '開始閱讀', 'Start reading'),
  readPercent('已读 {p}', '已讀 {p}', '{p} read'),
  notStarted('未开始', '未開始', 'Not started'),
  finished('已读完', '已讀完', 'Finished'),

  // Settings of the shelf
  settings('设置', '設定', 'Settings'),
  theme('主题', '主題', 'Theme'),
  lightThemes('日间', '日間', 'Day'),
  darkThemes('夜间', '夜間', 'Night'),
  ambient('动态背景', '動態背景', 'Moving backdrop'),
  ambientHint(
    '云、雨和星光缓缓流动；关闭可以省电',
    '雲、雨和星光緩緩流動；關閉可以省電',
    'Clouds, rain and stars drift by; turn off to save power',
  ),
  appearance('外观', '外觀', 'Appearance'),
  followSystem('跟随系统', '跟隨系統', 'System'),
  light('浅色', '淺色', 'Light'),
  dark('深色', '深色', 'Dark'),
  shelfStyle('书架样式', '書架樣式', 'Shelf style'),
  shelf3D('立体书架', '立體書架', '3D shelf'),
  grid('网格', '網格', 'Grid'),
  spineStyle('书脊样式', '書脊樣式', 'Spine style'),
  minimal('素雅', '素雅', 'Minimal'),
  coverColors('封面取色', '封面取色', 'Cover colors'),
  sort('排序', '排序', 'Sort'),
  recentlyRead('最近阅读', '最近閱讀', 'Recently read'),
  recentlyAdded('最近添加', '最近新增', 'Recently added'),
  byTitle('书名', '書名', 'Title'),
  version('版本 {v}', '版本 {v}', 'Version {v}'),
  engineNote(
    '阅读引擎来自 Koodo Reader，采用 AGPL-3.0 许可',
    '閱讀引擎來自 Koodo Reader，採用 AGPL-3.0 授權',
    'Reading engine from Koodo Reader, licensed under AGPL-3.0',
  ),

  // Names of the themes
  scenePaper('晴窗', '晴窗', 'Sunlit paper'),
  sceneClouds('流云', '流雲', 'Drifting clouds'),
  scenePetals('落樱', '落櫻', 'Falling petals'),
  sceneHills('远山', '遠山', 'Distant hills'),
  sceneStars('星河', '星河', 'River of stars'),
  sceneRain('听雨', '聽雨', 'Listening to rain'),
  sceneFireflies('萤夏', '螢夏', 'Fireflies'),
  sceneAurora('极光', '極光', 'Aurora'),

  // One book
  details('详细信息', '詳細資訊', 'Details'),
  more('更多', '更多', 'More'),
  format('格式', '格式', 'Format'),
  size('大小', '大小', 'Size'),
  publisher('出版商', '出版商', 'Publisher'),
  addedOn('添加于', '新增於', 'Added'),
  lastRead('上次阅读', '上次閱讀', 'Last read'),
  progress('阅读进度', '閱讀進度', 'Progress'),
  editTitle('修改书名', '修改書名', 'Edit title'),
  titleHint('留空则恢复原书名', '留空則恢復原書名', 'Leave empty to use the original title'),
  cancel('取消', '取消', 'Cancel'),
  save('保存', '儲存', 'Save'),
  delete('删除', '刪除', 'Delete'),
  deleteAsk(
    '将从本设备移除这本书及其阅读进度，确定吗？',
    '將從本裝置移除這本書及其閱讀進度，確定嗎？',
    'Remove this book and its reading progress from this device?',
  ),
  close('关闭', '關閉', 'Close'),
  back('返回', '返回', 'Back'),

  // Reading
  contents('目录', '目錄', 'Contents'),
  day('日间', '日間', 'Day'),
  night('夜间', '夜間', 'Night'),
  pageLook('阅读设置', '閱讀設定', 'Reading settings'),
  brightness('亮度', '亮度', 'Brightness'),
  auto('自动', '自動', 'Auto'),
  fontSize('字号', '字級', 'Font size'),
  typeface('字体', '字型', 'Typeface'),
  fontDefault('默认', '預設', 'Default'),
  serif('宋体', '宋體', 'Serif'),
  sans('黑体', '黑體', 'Sans'),
  addFont('导入字体', '匯入字型', 'Add font'),
  fontFailed('无法读取这个字体文件', '無法讀取這個字型檔', 'Could not read this font file'),
  removeFont('移除字体', '移除字型', 'Remove font'),
  spacing('间距', '間距', 'Spacing'),
  lineHeight('行距', '行距', 'Line height'),
  paragraphs('段距', '段距', 'Paragraphs'),
  letters('字距', '字距', 'Letters'),
  margin('页边距', '頁邊距', 'Margin'),
  page('页面', '頁面', 'Page'),
  indent('首行缩进', '首行縮排', 'First-line indent'),
  justify('两端对齐', '兩端對齊', 'Justify'),
  bold('粗体', '粗體', 'Bold'),
  pageTurn('翻页动画', '翻頁動畫', 'Page turn'),
  none('无', '無', 'None'),
  slide('平滑', '平滑', 'Slide'),
  overlay('覆盖', '覆蓋', 'Cover'),
  curl('仿真', '仿真', 'Curl'),
  curlNeeds(
    '仿真翻页需要 Android 10 或更高版本',
    '仿真翻頁需要 Android 10 或更高版本',
    'Page curl needs Android 10 or later',
  ),
  readingMode('阅读模式', '閱讀模式', 'Reading mode'),
  paged('分页', '分頁', 'Paged'),
  scrolling('滚动', '捲動', 'Scrolling'),
  reading('阅读', '閱讀', 'Reading'),
  volumeKeys('音量键翻页', '音量鍵翻頁', 'Volume keys turn pages'),
  keepAwake('屏幕常亮', '螢幕常亮', 'Keep screen on'),
  hideBars('阅读时隐藏状态栏', '閱讀時隱藏狀態列', 'Hide status bar while reading'),
  lastPage('已经是最后一页', '已經是最後一頁', 'This is the last page'),
  firstPage('已经是第一页', '已經是第一頁', 'This is the first page'),
  couldNotOpen('无法打开这本书', '無法開啟這本書', 'Could not open this book'),
  previousChapter('上一章', '上一章', 'Previous chapter'),
  nextChapter('下一章', '下一章', 'Next chapter'),

  // Headings of plain-text books
  setHeading('设为章节', '設為章節', 'Set as chapter'),
  dropHeading('取消章节', '取消章節', 'Not a chapter'),
  copy('复制', '複製', 'Copy'),
  copied('已复制', '已複製', 'Copied'),
  headingSet('已设为章节', '已設為章節', 'Set as a chapter'),
  headingDropped('已取消章节', '已取消章節', 'No longer a chapter'),
  headingsSet('已设置 {n} 个章节', '已設定 {n} 個章節', 'Set {n} chapters'),
  headingsDropped('已取消 {n} 个章节', '已取消 {n} 個章節', 'Removed {n} chapters'),
  undo('撤销', '復原', 'Undo'),
  similarToSet('还有 {n} 行也是“{p}”的格式', '還有 {n} 行也是「{p}」的格式', '{n} more lines look like “{p}”'),
  similarToDrop('还有 {n} 章也是“{p}”的格式', '還有 {n} 章也是「{p}」的格式', '{n} more chapters look like “{p}”'),
  review('一起处理', '一起處理', 'Review'),
  similarSetTitle('一起设为章节', '一起設為章節', 'Set these as chapters too'),
  similarDropTitle('一起取消章节', '一起取消章節', 'Remove these chapters too'),
  similarHint(
    '已勾选序号连续的行，可以逐行调整',
    '已勾選序號連續的行，可以逐行調整',
    'Lines that continue the numbering are checked',
  ),
  setCount('设为章节（{n}）', '設為章節（{n}）', 'Set {n} chapters'),
  dropCount('取消章节（{n}）', '取消章節（{n}）', 'Remove {n} chapters'),
  selectAll('全选', '全選', 'Select all'),
  selectNone('全不选', '全不選', 'Select none'),
  tooLong('选中的文字太长，不能作为章节名', '選取的文字太長，不能作為章節名', 'Too long for a chapter title'),
  tidy('整理', '整理', 'Edit'),
  done('完成', '完成', 'Done'),
  tidyHint(
    '点 × 取消误认的章节。漏掉的章节，在正文里长按它的标题就能添加。',
    '點 × 取消誤認的章節。漏掉的章節，在正文裡長按它的標題就能加入。',
    'Tap × to remove a wrong chapter. To add a missing one, long-press its title on the page.',
  ),
  manual('手动', '手動', 'By hand'),
  cancelledHeadings('已取消', '已取消', 'Removed'),
  restore('恢复', '恢復', 'Restore'),
  resetHeadings('恢复自动识别', '恢復自動識別', 'Back to automatic'),
  noChapters('没有识别到章节', '沒有識別到章節', 'No chapters found'),
  noChaptersHint(
    '在正文里长按章节的标题，再点“设为章节”',
    '在正文裡長按章節的標題，再點「設為章節」',
    'Long-press a chapter title on the page, then tap “Set as chapter”',
  ),

  // Moving the library of version 2
  moving('正在搬书', '正在搬書', 'Moving your books'),
  movingHint(
    '新版本换了书架，正在把原来的书和阅读进度搬过来。',
    '新版本換了書架，正在把原來的書和閱讀進度搬過來。',
    'This version has a new shelf. Your books and reading progress are on their way.',
  ),
  movingSpace(
    '存储空间不够，请先腾出约 {s}，再继续搬书。',
    '儲存空間不夠，請先騰出約 {s}，再繼續搬書。',
    'Not enough storage. Free up about {s}, then continue.',
  ),
  movingFailed(
    '搬书时出了点问题。原来的书都还在，可以再试一次。',
    '搬書時出了點問題。原來的書都還在，可以再試一次。',
    'Something went wrong. Your books are still there; please try again.',
  ),
  retry('重试', '重試', 'Try again'),

  // Colours of the page
  paper('素白', '素白', 'Paper'),
  cream('暖黄', '暖黃', 'Cream'),
  mint('护眼', '護眼', 'Mint'),
  mist('青灰', '青灰', 'Mist'),
  petal('樱粉', '櫻粉', 'Petal'),
  dusk('夜读', '夜讀', 'Dusk'),
  indigo('黛蓝', '黛藍', 'Indigo'),
  pine('松夜', '松夜', 'Pine'),
  umber('赭褐', '赭褐', 'Umber'),
  black('纯黑', '純黑', 'Black');

  const Term(this.zhHans, this.zhHant, this.en);

  final String zhHans;
  final String zhHant;
  final String en;

  String get text => switch (language) {
    Language.zhHans => zhHans,
    Language.zhHant => zhHant,
    Language.en => en,
  };

  /// The text with values put in, as in `Term.importing({'a': 1, 'b': 5})`.
  String call(Map<String, Object> values) {
    var result = text;
    values.forEach((name, value) => result = result.replaceAll('{$name}', '$value'));
    if (language == Language.en && values['n'] == 1) {
      result = result
          .replaceFirst('1 books', '1 book')
          .replaceFirst('1 chapters', '1 chapter')
          .replaceFirst('1 more lines look', '1 more line looks')
          .replaceFirst('1 more chapters look', '1 more chapter looks');
    }
    return result;
  }
}

// ----------------------------------------------------------- numbers and dates

String formatPercent(double value, {int? digits}) {
  final fraction = value.clamp(0.0, 1.0);
  final places = digits ?? (fraction > 0 && fraction < 0.1 ? 1 : 0);
  return '${(fraction * 100).toStringAsFixed(places)}%';
}

String formatSize(num bytes) {
  if (bytes >= 1e9) return '${(bytes / 1e9).toStringAsFixed(1)} GB';
  if (bytes >= 1e6) return '${(bytes / 1e6).toStringAsFixed(1)} MB';
  return '${(bytes / 1e3).toStringAsFixed(bytes < 1e4 ? 1 : 0)} KB';
}

String formatDate(int milliseconds) {
  final date = DateTime.fromMillisecondsSinceEpoch(milliseconds);
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return language == Language.en
      ? '${months[date.month - 1]} ${date.day}, ${date.year}'
      : '${date.year}年${date.month}月${date.day}日';
}
