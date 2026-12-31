// Plain-text books: finding chapter headings, and the corrections readers make
// by selecting text in the book.
//
// Everything is addressed by offsets (UTF-16 units, as in JavaScript strings
// and the DOM) into the decoded text. A book file never changes, so an offset
// names the same character for good as long as the encoding stays the same;
// `marks` therefore records the encoding it was made with.
//
//   marks = { charset, add: [[start, end], …], cut: [start, …] }
//
// `add` holds passages set as headings by hand. `cut` holds lines the rules
// below take for headings but the reader does not.

// ------------------------------------------------------------------ numerals

const CN = "零〇○一二三四五六七八九十百千万萬两兩廿卅壹贰貳叁參肆伍陆陸柒捌玖拾佰仟";
const ARABIC = "0-9０-９";
const DIGIT = `[${ARABIC}${CN}ⅠⅡⅢⅣⅤⅥⅦⅧⅨⅩⅪⅫIVXLCivxlc]`;
// 一百二十三 · 12 · 1-2 · 一 百 二
const NUMBER = `${DIGIT}(?:[${ARABIC}${CN}ⅠⅡⅢⅣⅤⅥⅦⅧⅨⅩⅪⅫIVXLCivxlc\\s.．\\-—–~～至]{0,14}${DIGIT})?`;

const CN_DIGITS = {
  零: 0, "〇": 0, "○": 0, 一: 1, 壹: 1, 二: 2, 贰: 2, 貳: 2, 两: 2, 兩: 2, 三: 3,
  叁: 3, 參: 3, 四: 4, 肆: 4, 五: 5, 伍: 5, 六: 6, 陆: 6, 陸: 6, 七: 7, 柒: 7,
  八: 8, 捌: 8, 九: 9, 玖: 9,
};
const CN_UNITS = { 十: 10, 拾: 10, 百: 100, 佰: 100, 千: 1000, 仟: 1000 };

/** "167", "１６７", "一百六十七" and "一六七" → 167; null if it is no number. */
export function parseNumber(text) {
  const plain = text.replace(/[０-９]/g, (c) =>
    String.fromCharCode(c.charCodeAt(0) - 0xfee0)
  );
  if (/^\d+$/.test(plain)) return Number(plain);
  if (![...plain].some((c) => c in CN_UNITS || "万萬廿卅".includes(c))) {
    let digits = "";
    for (const c of plain) {
      if (!(c in CN_DIGITS)) return null;
      digits += CN_DIGITS[c];
    }
    return digits ? Number(digits) : null;
  }
  let total = 0;
  let section = 0;
  let digit = 0;
  for (const c of plain) {
    if (c in CN_DIGITS) digit = CN_DIGITS[c];
    else if (c in CN_UNITS) {
      section += (digit || 1) * CN_UNITS[c];
      digit = 0;
    } else if (c === "廿" || c === "卅") section += c === "廿" ? 20 : 30;
    else if (c === "万" || c === "萬") {
      total += (section + digit || 1) * 10000;
      section = 0;
      digit = 0;
    } else return null;
  }
  return total + section + digit;
}

// ----------------------------------------------------------- automatic rules

// Smaller ranks contain larger ones: 部 > 卷 > 章 > 节.
const CHAPTER = 2;
const RANKS = {
  部: 0, 季: 0, 卷: 1, 篇: 1, 集: 1, 册: 1, 冊: 1, 部分: 1,
  章: 2, 回: 2, 话: 2, 話: 2, 幕: 2, 折: 2, 节: 3, 節: 3,
};

// What may follow "第三回" in a heading. Anything else has to look like a
// title rather than the rest of a sentence.
const SEPARATED = /^(?:$|[\s:：、.．·・\-—–_~～|｜/／(（[【<《「『“"'‘!！?？])/;
const PREFIX = "(?:\\S{1,12}\\s+)?";
const CHAPTER_LINE = new RegExp(`^${PREFIX}第\\s*${NUMBER}\\s*章(?!程|法|鱼|魚)`);
const PART_LINE = new RegExp(
  `^(?:正文\\s*|\\S{0,11}[卷部篇集]\\s+)?第\\s*${NUMBER}\\s*(部分|[节節回卷部篇集册冊话話幕折季])`
);
// "第一回合", "第三节课", "第二部手机": the unit belongs to a longer word.
const COMPOUNDS = {
  回: /^[合事来來到去家头頭过過想见見听聽答应應国國]/,
  节: /^[课課车車目能日约約]/,
  節: /^[课課车車目能日约約]/,
  部: /^[手电電作门門队隊落署长長下位件委级級属屬族车車曲戏戲小]/,
  集: /^[团團合体體训訓市中会會]/,
  篇: /^[文章小课課作报報论論]/,
  卷: /^[子轴軸入起走土]/,
  话: /^[题題费費剧劇音说說]/,
  話: /^[题題费費剧劇音说說]/,
  幕: /^[后後僚布]/,
  季: /^[度节節军軍后後]/,
  折: /^[扣叠疊磨射]/,
};
const VOLUME_LINE = new RegExp(`^(?:卷\\s*${NUMBER}|[上中下前后後][卷部篇册冊])(.*)$`);
const NAMED_LINE =
  /^(序章|序幕|序曲|序言|自序|代序|总序|總序|楔子|引子|引言|前言|导言|導言|导读|導讀|开篇|開篇|尾声|尾聲|终章|終章|终曲|終曲|末章|大结局|大結局|后记|後記|后序|後序|番外篇?|外传|外傳|附录|附錄|完结感言|完結感言|完本感言|上架感言|作者的话|作者的話|写在前面的话|写在前面|写在最后的话|写在最后|写在后面|卷首语|卷首語|卷末语|题记|題記|致读者|致讀者|内容简介|內容簡介|作品相关|作品相關|序|跋)(.*)$/;
const ENGLISH_NUMBER =
  "(?:\\d+|[ivxlcdm]+|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty)";
const ENGLISH_LINE = new RegExp(
  `^(chapter|part|book|volume|episode|act|section)\\s+${ENGLISH_NUMBER}(?![\\w'’])(.*)$`,
  "i"
);
const ENGLISH_NAMED =
  /^(?:prologue|epilogue|preface|foreword|introduction|afterword|interlude)(?=$|\s*[.:：\-–—])/i;

const MAX_LINE = 90;
const SENTENCE = /[，。；！？…,;]/;
const SENTENCE_END = /[，。；、,;]$/;

/** The rank of a line that reads like a chapter heading, or -1. */
export function headingRank(line) {
  const text = line.trim();
  const length = text.length;
  if (!length || length > MAX_LINE || SENTENCE_END.test(text)) return -1;
  const first = text.charCodeAt(0);
  if (first < 0x250) {
    const match = ENGLISH_LINE.exec(text);
    if (match) {
      const part = match[1].toLowerCase();
      const rest = match[2];
      if (part === "chapter") return CHAPTER;
      if (/^(?:$|\s*[.:：\-–—])/.test(rest))
        return part === "section" ? 3 : part === "act" || part === "episode" ? 2 : 1;
      return -1;
    }
    if (ENGLISH_NAMED.test(text) && length <= 60) return CHAPTER;
  }
  const at = text.indexOf("第");
  if (at >= 0 && at < 14 && length <= 60) {
    const chapter = CHAPTER_LINE.exec(text);
    if (chapter) {
      const rest = text.slice(chapter[0].length);
      if (SEPARATED.test(rest)) return CHAPTER;
      return rest.length > 14 && SENTENCE.test(rest) ? -1 : CHAPTER;
    }
    const part = PART_LINE.exec(text);
    if (part) {
      const unit = part[1];
      const rest = text.slice(part[0].length);
      if (SEPARATED.test(rest)) return RANKS[unit];
      if (COMPOUNDS[unit]?.test(rest) || rest.length > 16 || SENTENCE.test(rest))
        return -1;
      return RANKS[unit];
    }
  }
  if (length <= 32) {
    const volume = VOLUME_LINE.exec(text);
    if (volume) return SEPARATED.test(volume[1]) ? 1 : -1;
    const named = NAMED_LINE.exec(text);
    if (named) {
      const rest = named[2];
      if (SEPARATED.test(rest)) return CHAPTER;
      if (/^(?:番外|外传|外傳|附录|附錄|尾声|尾聲|终章|終章)/.test(named[1]))
        return new RegExp(`^${DIGIT}`).test(rest) && !SENTENCE.test(rest)
          ? CHAPTER
          : -1;
    }
  }
  return -1;
}

// -------------------------------------------------------------------- shapes

// Punctuation written interchangeably after a chapter number.
const suffixClass = (c) =>
  !c || /\s/.test(c) ? " " : /[、.．·]/.test(c) ? "、" : /[:：]/.test(c) ? "：" : c;
const COUNTED = /[天日夜年月周週章节節回卷部篇集话話幕折季册冊页頁层層关關次场場站封]/;
const SHAPE = new RegExp(`^([^${ARABIC}${CN}\\s]{0,5}?)([${ARABIC}]+|[${CN}]+)(\\s*)`);

/**
 * How a line is numbered: "167、重逢" is a bare number followed by "、",
 * "第一天" is 第 + number + 天. Null for lines without a number up front.
 */
export function shapeOf(line) {
  const lead = /^\s*/.exec(line)[0];
  const body = line.slice(lead.length).trimEnd();
  const match = SHAPE.exec(body);
  if (!match) return null;
  const value = parseNumber(match[2]);
  if (value === null) return null;
  const next = match[3] ? " " : suffixClass(body[match[0].length]);
  const suffix = /[\p{P}\p{S} ]/u.test(next) || COUNTED.test(next) ? next : "";
  const arabic = new RegExp(`^[${ARABIC}]`).test(match[2]);
  return {
    key: [lead, match[1], arabic ? "1" : "一", suffix].join("\u0001"),
    value,
    // Shown to the reader: "…、", "第…天".
    pattern: match[1] + "…" + suffix.trim(),
  };
}

// ---------------------------------------------------------------------- book

const MAX_TITLE = 100;
const MAX_TITLE_LINES = 3;
// A title and an author's name before the first chapter share its first page.
const SHORT_OPENING = 160;
// Longer sections are laid out in pieces.
const PIECE_CHARS = 26000;
const PIECE_LINES = 700;

const tidy = (text) => text.replace(/\s+/g, " ").trim();
const bare = (text) => text.replace(/[\s\p{P}]+/gu, "");
const isBlank = (text) => !/\S/.test(text);
const escapeHtml = (text) =>
  text
    .replace(/\0/g, "\ufffd")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;");

export const emptyMarks = (charset) => ({ charset, add: [], cut: [] });

/** Marks from storage, with anything malformed dropped. */
export function readMarks(value, charset, length = Infinity) {
  const offset = (n) => Number.isInteger(n) && n >= 0 && n < length;
  const add = (Array.isArray(value?.add) ? value.add : [])
    .filter(
      (range) =>
        Array.isArray(range) &&
        offset(range[0]) &&
        Number.isInteger(range[1]) &&
        range[1] > range[0] &&
        range[1] <= length
    )
    .map(([start, end]) => [start, end])
    .sort((a, b) => a[0] - b[0]);
  const cut = [...new Set((Array.isArray(value?.cut) ? value.cut : []).filter(offset))];
  return { charset, add, cut: cut.sort((a, b) => a - b) };
}

export class TxtBook {
  constructor(text, charset, marks) {
    this.text = text;
    this.charset = charset;
    this.splitLines();
    this.findCandidates();
    this.setMarks(marks);
  }

  // ------------------------------------------------------------------- lines

  splitLines() {
    const { text } = this;
    const starts = [];
    const ends = [];
    // filled[i] counts the lines before line i that hold text.
    const filled = [0];
    let at = 0;
    while (at <= text.length) {
      let end = at;
      while (end < text.length) {
        const code = text.charCodeAt(end);
        if (code === 10 || code === 13) break;
        end++;
      }
      starts.push(at);
      ends.push(end);
      filled.push(
        filled[filled.length - 1] + (isBlank(text.slice(at, end)) ? 0 : 1)
      );
      if (end >= text.length) break;
      at = end + (text.charCodeAt(end) === 13 && text.charCodeAt(end + 1) === 10 ? 2 : 1);
    }
    this.starts = starts;
    this.ends = ends;
    this.filled = filled;
  }

  /** The line holding an offset. */
  lineAt(offset) {
    const { starts } = this;
    let low = 0;
    let high = starts.length - 1;
    while (low < high) {
      const middle = (low + high + 1) >> 1;
      if (starts[middle] <= offset) low = middle;
      else high = middle - 1;
    }
    return low;
  }

  lineText(line) {
    return this.text.slice(this.starts[line], this.ends[line]);
  }

  /** [start, end) without the white space around it. */
  trim(start, end) {
    const { text } = this;
    while (start < end && /\s/.test(text[start])) start++;
    while (end > start && /\s/.test(text[end - 1])) end--;
    return [start, end];
  }

  /** The part of a line between its white space. */
  trimmedLine(line) {
    return this.trim(this.starts[line], this.ends[line]);
  }

  // ---------------------------------------------------------------- headings

  /** Every line the automatic rules accept, before the reader's marks. */
  findCandidates() {
    this.candidates = [];
    for (let line = 0; line < this.starts.length; line++) {
      const length = this.ends[line] - this.starts[line];
      if (!length || length > MAX_LINE * 2) continue;
      const rank = headingRank(this.lineText(line));
      if (rank < 0) continue;
      const [start, end] = this.trimmedLine(line);
      this.candidates.push({ line, start, end, rank });
    }
    this.candidateLines = new Map(this.candidates.map((entry) => [entry.line, entry]));
  }

  setMarks(value) {
    this.marks = readMarks(value, this.charset, this.text.length);
    const added = [];
    let edge = -1;
    for (const [from, to] of this.marks.add) {
      const [start, end] = this.trim(from, to);
      if (start >= end || start < edge) continue;
      edge = end;
      const rank = headingRank(tidy(this.text.slice(start, end)));
      added.push({
        start,
        end,
        rank: rank < 0 ? CHAPTER : rank,
        line: this.lineAt(start),
        last: this.lineAt(end - 1),
        manual: true,
      });
    }
    const taken = new Set(this.marks.cut.map((offset) => this.lineAt(offset)));
    for (const entry of added)
      for (let line = entry.line; line <= entry.last; line++) taken.add(line);
    const found = this.candidates
      .filter((entry) => !taken.has(entry.line))
      .map((entry) => ({ ...entry, last: entry.line, manual: false }));
    const all = [...added, ...found].sort((a, b) => a.start - b.start);
    this.headings = this.withoutListings(all).map((entry) => ({
      ...entry,
      title: tidy(this.text.slice(entry.start, entry.end)),
    }));
    this.setLevels();
    this.buildSections();
  }

  /** Whether any text lies between two headings. */
  hasTextBetween(before, after) {
    if (after && !isBlank(this.text.slice(before.end, Math.min(after.start, this.ends[before.last]))))
      return true;
    if (!after)
      return (
        !isBlank(this.text.slice(before.end, this.ends[before.last])) ||
        this.filled[this.starts.length] > this.filled[before.last + 1]
      );
    if (after.line === before.last) return false;
    if (!isBlank(this.text.slice(this.starts[after.line], after.start))) return true;
    return this.filled[after.line] > this.filled[before.last + 1];
  }

  /**
   * Drops automatic headings with nothing under them, such as the entries of
   * a contents page, keeping "第一卷" right above "第一章". A heading printed
   * twice in a row counts once.
   */
  withoutListings(all) {
    const kept = [];
    let end = all.length;
    while (end > 0) {
      let start = end - 1;
      while (start > 0 && !this.hasTextBetween(all[start - 1], all[start])) start--;
      const run = all.slice(start, end);
      const group = [];
      let below = null;
      for (let i = run.length - 1; i >= 0; i--) {
        const entry = { ...run[i], from: run[i].start };
        const lonely =
          i === run.length - 1 && end === all.length && !this.hasTextBetween(entry, null);
        const same =
          below &&
          !below.stopped &&
          !entry.manual &&
          bare(this.text.slice(entry.start, entry.end)) ===
            bare(this.text.slice(below.start, below.end));
        if (same) {
          below.from = entry.start;
        } else if (
          entry.manual ||
          (!below && !lonely) ||
          (below && !below.stopped && entry.rank < below.rank)
        ) {
          group.unshift(entry);
          below = entry;
        } else if (below) {
          // An entry of a contents page: nothing above it belongs here.
          below.stopped = true;
        }
      }
      kept.unshift(...group);
      end = start;
    }
    return kept;
  }

  setLevels() {
    const ranks = [...new Set(this.headings.map((entry) => entry.rank))].sort();
    for (const entry of this.headings) entry.level = ranks.indexOf(entry.rank);
  }

  // ---------------------------------------------------------------- sections

  /**
   * The pieces the engine lays out one at a time: a chapter with its heading,
   * cut further when it is very long, so that every chapter starts a page.
   */
  buildSections() {
    const { headings, text } = this;
    const sections = [];
    const push = (start, end, heads) => {
      let body = heads.length ? heads[heads.length - 1].end : start;
      const long =
        end - body > PIECE_CHARS * 1.6 ||
        this.lineAt(Math.max(body, end - 1)) - this.lineAt(body) > PIECE_LINES * 1.6;
      if (!long) {
        sections.push({ start, end, body, heads });
        return;
      }
      let from = start;
      let first = heads;
      let line = this.lineAt(body);
      const last = this.lineAt(end - 1);
      while (from < end) {
        let to = line;
        while (
          to < last &&
          this.ends[to] - body < PIECE_CHARS &&
          to - line < PIECE_LINES
        )
          to++;
        const stop = to >= last ? end : this.starts[to + 1];
        sections.push({ start: from, end: stop, body, heads: first });
        from = stop;
        body = stop;
        first = [];
        line = to + 1;
      }
    };
    const opening = headings.length ? headings[0].from : text.length;
    const before = tidy(text.slice(0, Math.min(opening, SHORT_OPENING * 4)));
    const short = headings.length > 0 && opening <= SHORT_OPENING * 4 && before.length <= SHORT_OPENING;
    if (!short) push(0, opening, []);
    for (let i = 0; i < headings.length; ) {
      let next = i + 1;
      while (next < headings.length && !this.hasTextBetween(headings[next - 1], headings[next]))
        next++;
      const end = next < headings.length ? headings[next].from : text.length;
      push(i === 0 && short ? 0 : headings[i].from, end, headings.slice(i, next));
      i = next;
    }
    this.sections = sections;
    sections.forEach((section, index) => {
      for (const heading of section.heads) heading.section = index;
    });
  }

  sectionAt(offset) {
    let low = 0;
    let high = this.sections.length - 1;
    while (low < high) {
      const middle = (low + high + 1) >> 1;
      if (this.sections[middle].start <= offset) low = middle;
      else high = middle - 1;
    }
    return low;
  }

  /** The heading an offset lies under, or -1 before the first one. */
  headingAt(offset) {
    const { headings } = this;
    let found = -1;
    let low = 0;
    let high = headings.length - 1;
    while (low <= high) {
      const middle = (low + high) >> 1;
      if (headings[middle].from <= offset) {
        found = middle;
        low = middle + 1;
      } else high = middle - 1;
    }
    if (found < 0 && headings.length && headings[0].section === 0) found = 0;
    // "第一卷" and "第一章" on one page: the chapter is the current one.
    while (
      found >= 0 &&
      found + 1 < headings.length &&
      headings[found + 1].section === headings[found].section
    )
      found++;
    return found;
  }

  sectionHtml(index) {
    const { start, end, body, heads } = this.sections[index];
    const html = [];
    const paragraphs = (from, to) => {
      for (let line = this.lineAt(from); this.starts[line] < to; line++) {
        const first = Math.max(this.starts[line], from);
        const last = Math.min(this.ends[line], to);
        if (first >= last) continue;
        const text = this.text.slice(first, last);
        if (!isBlank(text)) html.push(`<p data-o="${first}">${escapeHtml(text)}</p>`);
      }
    };
    // Only the first section starts with text of its own before the heading.
    if (heads.length && index === 0) paragraphs(start, heads[0].from);
    for (const heading of heads)
      html.push(
        `<h1 data-o="${heading.start}" data-h="${this.headings.indexOf(heading)}">${escapeHtml(heading.title)}</h1>`
      );
    paragraphs(body, end);
    return html.join("") || `<p data-o="${start}"></p>`;
  }

  /** The book in the form Koodo Reader's engine parses a TXT file into. */
  engineBook() {
    const index = (href) => ({ index: parseInt(href.slice(5), 10) });
    return {
      getCover: () => "",
      sections: this.sections.map((section, i) => ({
        id: i,
        load: async () =>
          URL.createObjectURL(new Blob([this.sectionHtml(i)], { type: "text/html" })),
        unload: () => {},
        size: Math.max(1, section.end - section.start),
      })),
      // The engine reads labels as HTML.
      toc: this.sections.flatMap((section, i) =>
        section.heads.length
          ? [
              {
                label: escapeHtml(section.heads[section.heads.length - 1].title),
                href: "title" + i,
              },
            ]
          : []
      ),
      rendition: { layout: "pre-paginated" },
      resolveHref: index,
      resolveHrefIndex: index,
      splitTOCHref: (href) => [href, null],
      getTOCFragment: (doc) => doc.documentElement,
    };
  }

  /** The table of contents as the app shows it. */
  chapters() {
    return this.headings.map(({ title, level, manual, start }) => ({
      label: title,
      level,
      manual,
      start,
    }));
  }

  // ------------------------------------------------------------------- marks

  /** Whether [start, end) can be a heading: "ok", "empty" or "long". */
  check(start, end) {
    [start, end] = this.trim(start, end);
    if (start >= end) return "empty";
    if (
      end - start > MAX_TITLE ||
      this.lineAt(end - 1) - this.lineAt(start) >= MAX_TITLE_LINES
    )
      return "long";
    return "ok";
  }

  /** Marks with each passage of `ranges` set as a heading. */
  withHeadings(ranges) {
    let { add, cut } = this.marks;
    for (const range of ranges) {
      const [start, end] = this.trim(range[0], range[1]);
      if (this.check(start, end) !== "ok") continue;
      add = add.filter(([from, to]) => to <= start || from >= end);
      const candidate = this.candidateLines.get(this.lineAt(start));
      const whole = candidate && candidate.start === start && candidate.end === end;
      const wasCut = cut.some((offset) => this.lineAt(offset) === candidate?.line);
      if (whole && wasCut) {
        // Undoes an earlier cancellation.
        cut = cut.filter((offset) => this.lineAt(offset) !== candidate.line);
      } else add = [...add, [start, end]];
    }
    return readMarks({ add, cut }, this.charset, this.text.length);
  }

  /** Marks without the headings that start at `starts`. */
  withoutHeadings(starts) {
    let { add, cut } = this.marks;
    for (const start of starts) {
      const manual = add.some(([from, to]) => from <= start && start < to);
      if (manual) add = add.filter(([from, to]) => !(from <= start && start < to));
      // The rules may take the same line for a heading.
      const line = this.lineAt(start);
      if (this.candidateLines.has(line)) cut = [...cut, this.trimmedLine(line)[0]];
    }
    return readMarks({ add, cut }, this.charset, this.text.length);
  }

  /** Lines the reader has cancelled, for putting them back. */
  cancelled() {
    return this.marks.cut
      .map((offset) => this.candidateLines.get(this.lineAt(offset)))
      .filter(Boolean)
      .map(({ start, end }) => ({ start, title: tidy(this.text.slice(start, end)) }));
  }

  /**
   * Other lines numbered like the one at `start`: lines that could become
   * headings with it, or with `cancel`, headings that could go with it.
   * `on` marks those that continue its numbering.
   */
  similar(start, cancel = false) {
    const origin = this.lineAt(start);
    const shape = shapeOf(this.lineText(origin));
    if (!shape) return { pattern: "", items: [] };
    const isHeading = new Map(this.headings.map((entry) => [entry.line, entry]));
    const [from, to] = this.trimmedLine(origin);
    const limit = Math.max(40, (to - from) * 2);
    const items = [];
    const consider = (line) => {
      if (line === origin) {
        items.push({ line, value: shape.value, origin: true });
        return;
      }
      if (this.ends[line] - this.starts[line] > limit + 20) return;
      const other = shapeOf(this.lineText(line));
      if (other?.key !== shape.key) return;
      const [s, e] = this.trimmedLine(line);
      if (e - s <= limit) items.push({ line, value: other.value, start: s, end: e });
    };
    if (cancel) {
      const lines = this.headings.filter((entry) => !entry.manual).map((entry) => entry.line);
      if (!lines.includes(origin)) lines.push(origin);
      lines.sort((a, b) => a - b).forEach(consider);
    } else {
      for (let line = 0; line < this.starts.length; line++) {
        if (line !== origin && isHeading.has(line)) continue;
        if (this.starts[line] < this.ends[line]) consider(line);
      }
    }
    const middle = items.findIndex((item) => item.origin);
    if (cancel) for (const item of items) item.on = true;
    else {
      // Follow the numbers up and down from this line, over small gaps.
      const follow = (step) => {
        let value = shape.value;
        for (let i = middle + step; i >= 0 && i < items.length; i += step) {
          const distance = (items[i].value - value) * step;
          if (distance < 1 || distance > 3) continue;
          items[i].on = true;
          value = items[i].value;
        }
      };
      follow(1);
      follow(-1);
    }
    return {
      pattern: shape.pattern,
      items: items
        .filter((item) => !item.origin)
        .map(({ start: s, end: e, on }) => ({
          start: s,
          end: e,
          title: tidy(this.text.slice(s, e)),
          on: !!on,
        })),
    };
  }

  // --------------------------------------------------------------- positions

  /**
   * Finds a position saved before offsets were kept (version 2.0): the text
   * at the top of the page, and how far into the book it was.
   */
  offsetOf(position) {
    if (Number.isInteger(position?.offset))
      return Math.min(Math.max(0, position.offset), Math.max(0, this.text.length - 1));
    const near = (Number(position?.percentage) || 0) * this.text.length;
    const nearest = (needle) => {
      let best = -1;
      if (!needle) return best;
      for (
        let at = this.text.indexOf(needle);
        at >= 0;
        at = this.text.indexOf(needle, at + 1)
      ) {
        if (best < 0 || Math.abs(at - near) < Math.abs(best - near)) best = at;
        else if (at > near) break;
      }
      return best;
    };
    const lines = String(position?.text || "").trim();
    for (const length of [120, 40, 16]) {
      const at = nearest(lines.slice(0, length));
      if (at >= 0) return at;
    }
    const title = nearest(String(position?.chapterTitle || "").trim());
    if (title >= 0) return title;
    return Math.min(Math.round(near), Math.max(0, this.text.length - 1));
  }
}
