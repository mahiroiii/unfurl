import assert from "node:assert/strict";
import { test } from "node:test";
import { TxtBook, headingRank, parseNumber, readMarks, shapeOf } from "../engine/txt.js";

const heading = (line) => headingRank(line) >= 0;
const book = (text, marks) => new TxtBook(text, "UTF-8", marks);
const titles = (b) => b.headings.map((h) => h.title);
const at = (b, needle, from = 0) => {
  const i = b.text.indexOf(needle, from);
  assert.ok(i >= 0, needle);
  return [i, i + needle.length];
};
// The body text of every section, in order: nothing may be lost.
const strip = (html) =>
  html
    .replace(/<h1[^>]*>|<p[^>]*>/g, "")
    .replace(/<\/h1>|<\/p>/g, "\n")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&amp;/g, "&");
const allText = (b) => b.sections.map((_, i) => strip(b.sectionHtml(i))).join("");
const squash = (text) => text.replace(/\s+/g, "");

test("numbers", () => {
  for (const [text, value] of [
    ["167", 167], ["１６７", 167], ["一百六十七", 167], ["一六七", 167], ["十", 10],
    ["十二", 12], ["二十", 20], ["一百零三", 103], ["廿三", 23], ["一千零一", 1001],
    ["两百五十", 250], ["一万二千", 12000], ["壹佰贰拾", 120], ["天", null],
  ])
    assert.equal(parseNumber(text), value, text);
});

test("lines that are headings", () => {
  for (const line of [
    "第一章", "第一章 重逢", "第12章重逢", "　　第一百二十三章 夜雨", "第 12 章 归来",
    "第1-2章 合并", "第一回 甄士隐梦幻识通灵", "第三节 问答", "第二卷 风起", "第一部分 起源",
    "第一部：远行", "正文 第一章 开始", "第一卷 风起 第三章 相逢", "卷一 少年", "上卷",
    "楔子", "序章 雪夜", "番外一 春日", "番外：旧事", "尾声", "后记", "第十话 约定",
    "Chapter 12", "CHAPTER XII. The Door", "chapter one", "Part 2: Home", "Prologue",
    "第一章 你是谁？", "第一章：“你好”", "第Ⅱ卷 归途",
  ])
    assert.ok(heading(line), line);
});

test("lines that are not", () => {
  for (const line of [
    "第一天他回到了家里", "第一天回家的时候，天已经黑了", "第一回合他就输了", "第三节课快要下课了",
    "第二部手机响了起来", "第一集团军开始集结", "第一天的部队生活", "167、重逢", "1、苹果",
    "第一章讲的是一个少年离开故乡以后，在路上遇到的种种事情。", "他说第一次见她是在春天", "",
    "序列号已经失效", "前言不搭后语", "Chapter houses were common then", "Part 2 of the plan failed",
    "第二季度的报表", "尾声渐渐远去", "第一篇文章写完了", "引子弹入膛",
  ])
    assert.ok(!heading(line), line);
});

const novel = [
  "书名", "", "第一章 雨", "　　开头。", "第一天他们回家了", "　　下雨。", "",
  "167、重逢", "　　他推开门。", "168、别离", "　　她走了。", "第二章 晴", "　　天晴。",
].join("\n");

test("automatic chapters", () => {
  const b = book(novel);
  assert.deepEqual(titles(b), ["第一章 雨", "第二章 晴"]);
  assert.equal(squash(allText(b)), squash(novel));
});

test("a short opening shares the first chapter's page, a long one does not", () => {
  const b = book(novel);
  assert.equal(b.sections.length, 2);
  assert.match(b.sectionHtml(0), /^<p data-o="0">书名<\/p><h1/);
  assert.equal(b.headingAt(0), 0);
  const long = book("　　很长的序言。".repeat(60) + "\n第一章 雨\n　　甲。\n第二章 晴\n　　乙。");
  assert.equal(long.sections.length, 3);
  assert.equal(long.headingAt(0), -1);
  assert.equal(squash(allText(long)), squash(long.text));
});

test("set a line as a heading, then cancel it", () => {
  const b = book(novel);
  b.setMarks(b.withHeadings([at(b, "167、重逢")]));
  assert.deepEqual(titles(b), ["第一章 雨", "167、重逢", "第二章 晴"]);
  assert.equal(b.headings[1].manual, true);
  assert.equal(squash(allText(b)), squash(novel));
  b.setMarks(b.withoutHeadings([b.headings[1].start]));
  assert.deepEqual(titles(b), ["第一章 雨", "第二章 晴"]);
  assert.deepEqual(b.marks, { charset: "UTF-8", add: [], cut: [] });
});

test("cancel an automatic heading, then restore it by setting it again", () => {
  const b = book(novel);
  b.setMarks(b.withoutHeadings([b.headings[0].start]));
  assert.deepEqual(titles(b), ["第二章 晴"]);
  assert.deepEqual(b.cancelled().map((c) => c.title), ["第一章 雨"]);
  assert.equal(squash(allText(b)), squash(novel));
  b.setMarks(b.withHeadings([at(b, "第一章 雨")]));
  assert.deepEqual(titles(b), ["第一章 雨", "第二章 晴"]);
  assert.deepEqual(b.marks.add, []);
  assert.deepEqual(b.marks.cut, []);
});

test("a passage inside a paragraph splits it without losing text", () => {
  const text = "　　开头的几段话。".repeat(40) + "\n他说完 167、重逢 他推开门，走了进去。\n后来。";
  const b = book(text);
  b.setMarks(b.withHeadings([at(b, " 167、重逢 ")]));
  assert.deepEqual(titles(b), ["167、重逢"]);
  assert.equal(b.sections.length, 2);
  assert.match(b.sectionHtml(0), /他说完/);
  assert.match(b.sectionHtml(1), /^<h1[^>]*>167、重逢<\/h1><p[^>]*> 他推开门/);
  assert.equal(squash(allText(b)), squash(text));
});

test("a heading may span two lines", () => {
  const b = book("甲\n第一六七\n重逢\n他推开门。");
  const start = b.text.indexOf("第一六七");
  b.setMarks(b.withHeadings([[start, b.text.indexOf("他推") ]]));
  assert.deepEqual(titles(b), ["第一六七 重逢"]);
  assert.equal(squash(allText(b)), squash(b.text));
});

test("what cannot be a heading", () => {
  const b = book("甲".repeat(300) + "\n一\n二\n三\n四\n\n   \n");
  assert.equal(b.check(0, 300), "long");
  const [s] = at(b, "一");
  assert.equal(b.check(s, s + 7), "long");
  assert.equal(b.check(s, s + 5), "ok");
  assert.equal(b.check(b.text.length - 4, b.text.length), "empty");
});

test("a contents page is not a run of chapters", () => {
  const text = [
    "目录", "第一卷 风起", "第一章 雨", "第二章 晴", "",
    "第一卷 风起", "第一章 雨", "　　甲。", "第二章 晴", "　　乙。",
  ].join("\n");
  const b = book(text);
  assert.deepEqual(titles(b), ["第一卷 风起", "第一章 雨", "第二章 晴"]);
  assert.deepEqual(b.headings.map((h) => h.level), [0, 1, 1]);
  assert.equal(b.headings[0].section, b.headings[1].section);
  assert.equal(squash(allText(b)), squash(text));
});

test("a title printed twice is shown once", () => {
  const b = book("第一章 雨\n\n第一章 雨\n　　甲。\n第二章 晴\n　　乙。");
  assert.deepEqual(titles(b), ["第一章 雨", "第二章 晴"]);
  assert.equal(b.sections.length, 2);
  assert.equal((b.sectionHtml(0).match(/第一章/g) || []).length, 1);
});

test("offsets in the page name the same text", () => {
  const text = "\ufeff<b>第一行</b> & 其他\r\n　　第二行😀尾\r第三行";
  const b = book(text);
  for (let i = 0; i < b.sections.length; i++)
    for (const match of b.sectionHtml(i).matchAll(/data-o="(\d+)">([^<]*)</g)) {
      const plain = strip(match[2]).replace(/\n$/, "");
      assert.equal(b.text.slice(+match[1], +match[1] + plain.length), plain);
    }
  assert.match(b.sectionHtml(0), /&lt;b&gt;第一行&lt;\/b&gt; &amp; 其他/);
});

test("lines like the marked one", () => {
  const lines = [];
  for (let i = 160; i <= 175; i++) lines.push(`${i}、标题${i}`, "　　正文。", "　　1、列表", "　　2、列表");
  const b = book(lines.join("\n"));
  const start = b.text.indexOf("167、");
  b.setMarks(b.withHeadings([[start, start + 8]]));
  const { pattern, items } = b.similar(start);
  assert.equal(pattern, "…、");
  assert.equal(items.length, 15);
  assert.ok(items.every((item) => item.on));
  b.setMarks(b.withHeadings(items.map((item) => [item.start, item.end])));
  assert.equal(b.headings.length, 16);
});

test("numbers that break the sequence start unchecked", () => {
  const b = book("1、甲\n文。\n2、乙\n文。\n1、清单\n文。\n2、清单\n文。\n3、丙\n文。\n4、丁\n文。");
  const { items } = b.similar(0);
  assert.deepEqual(
    items.filter((item) => item.on).map((item) => item.title),
    ["2、乙", "3、丙", "4、丁"]
  );
});

test("cancelling suggests headings of the same shape", () => {
  const b = book("第一章 雨\n文。\n第二章 晴\n文。\n第三章 雪\n文。");
  const start = b.headings[0].start;
  b.setMarks(b.withoutHeadings([start]));
  const { pattern, items } = b.similar(start, true);
  assert.equal(pattern, "第…章");
  assert.deepEqual(items.map((item) => item.title), ["第二章 晴", "第三章 雪"]);
  b.setMarks(b.withoutHeadings(items.map((item) => item.start)));
  assert.equal(b.headings.length, 0);
});

test("shapes", () => {
  assert.equal(shapeOf("167、重逢").key, shapeOf("8．别离").key);
  assert.equal(shapeOf("第一天出发").key, shapeOf("第十二天归来").key);
  assert.notEqual(shapeOf("167、重逢").key, shapeOf("　　167、重逢").key);
  assert.equal(shapeOf("楔子"), null);
});

test("long chapters are laid out in pieces", () => {
  const body = Array.from({ length: 4000 }, (_, i) => `　　第${i}行的正文内容。`).join("\n");
  const b = book("第一章 长\n" + body + "\n第二章 短\n　　完。");
  assert.ok(b.sections.length > 3);
  assert.deepEqual(titles(b), ["第一章 长", "第二章 短"]);
  assert.equal(squash(allText(b)), squash(b.text));
  for (let i = 1; i < b.sections.length; i++)
    assert.equal(b.sections[i].start, b.sections[i - 1].end);
  const middle = b.text.indexOf("第2500行");
  assert.equal(b.headings[b.headingAt(middle)].title, "第一章 长");
  assert.equal(b.engineBook().toc.length, 2);
});

test("positions saved by version 2.0", () => {
  const lines = [];
  for (let i = 1; i <= 50; i++) lines.push(`第${i}章 名`, "　　相同的一行。", `　　第${i}段独有的文字。`);
  const b = book(lines.join("\n"));
  const where = b.text.indexOf("　　第30段");
  const close = (value) => value / b.text.length;
  assert.equal(b.offsetOf({ text: "　　第30段独有的文字。", percentage: close(where) }), where + 2);
  // A repeated line: the one nearest the saved progress.
  const near = b.offsetOf({ text: "　　相同的一行。", percentage: String(close(where)) });
  assert.equal(b.headings[b.headingAt(near)].title, "第30章 名");
  assert.equal(b.offsetOf({ offset: 12 }), 12);
  assert.equal(b.offsetOf(null), 0);
});

test("stored marks are checked", () => {
  assert.deepEqual(
    readMarks({ add: [[5, 3], [1, 4], ["x", 2], [90, 200]], cut: [7, -1, 7, 2.5] }, "GB18030", 100),
    { charset: "GB18030", add: [[1, 4]], cut: [7] }
  );
  assert.deepEqual(readMarks(null, "UTF-8"), { charset: "UTF-8", add: [], cut: [] });
});

test("books without chapters and empty files", () => {
  const b = book("只有一段。\n又一段。");
  assert.equal(b.headings.length, 0);
  assert.equal(b.sections.length, 1);
  assert.deepEqual(b.engineBook().toc, []);
  assert.equal(book("").sections.length, 1);
});

test("a large book is quick to read", () => {
  const lines = [];
  for (let i = 1; i <= 3000; i++) {
    lines.push(`第${i}章 标题`);
    for (let j = 0; j < 60; j++) lines.push("　　这是一段用来测量速度的正文，长度和普通小说的段落差不多，大约四十多个字。");
  }
  const text = lines.join("\n");
  const started = performance.now();
  const b = book(text);
  const took = performance.now() - started;
  assert.equal(b.headings.length, 3000);
  console.log(`    ${(text.length / 1e6).toFixed(1)}M characters in ${took.toFixed(0)} ms`);
  assert.ok(took < 4000);
});
