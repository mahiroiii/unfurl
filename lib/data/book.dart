/// One book in the library: its record in library.json. Books are compared by
/// identity; every change makes a new record.
class Book {
  Book(this.json);

  final Map<String, Object?> json;

  Book merge(Map<String, Object?> patch) => Book({...json, ...patch});

  String _text(String key) => (json[key] as String? ?? '').trim();

  String get id => json['id']! as String;

  /// The file name it was imported under.
  String get name => json['name'] as String? ?? '';
  String get format => json['format'] as String? ?? '';
  int get size => (json['size'] as num? ?? 0).toInt();
  int get added => (json['added'] as num? ?? 0).toInt();
  int get lastRead => (json['lastRead'] as num? ?? 0).toInt();
  String get author => _text('author');
  String get publisher => _text('publisher');
  double get progress => (json['progress'] as num? ?? 0).toDouble();
  bool get finished => progress >= 0.995;

  /// Whether its metadata has been looked for, found or not.
  bool get inspected => json['metaVersion'] != null;
  bool get hasCover => json['hasCover'] == true;

  /// Changes whenever its cover file does.
  int get coverVersion => (json['coverVersion'] as num? ?? 0).toInt();
  double? get coverAspect => (json['coverAspect'] as num?)?.toDouble();
  List<int>? get tint => (json['tint'] as List?)?.cast<num>().map((v) => v.toInt()).toList();

  bool get isText => format == 'TXT';

  Map<String, Object?>? get position => (json['position'] as Map?)?.cast<String, Object?>();

  /// The picture kept of the page it was left on: { look, at }.
  Map<String, Object?>? get page => (json['page'] as Map?)?.cast<String, Object?>();

  /// The reader's own name for it, then its metadata, then its file name.
  String get title {
    final custom = _text('customTitle');
    return custom.isNotEmpty ? custom : originalTitle;
  }

  String get originalTitle {
    final title = _text('title');
    if (title.isNotEmpty) return title;
    final bare = name.replaceFirst(RegExp(r'\.[^.]+$'), '').trim();
    return bare.isNotEmpty ? bare : name;
  }

  int get recency => lastRead > added ? lastRead : added;
}

const bookFormats = {
  'EPUB', 'PDF', 'MOBI', 'AZW', 'AZW3', 'FB2', 'TXT', 'CBZ', 'CBR', 'CB7', //
  'CBT', 'MD', 'DOCX', 'DOC', 'RTF', 'HTML', 'HTM', 'XHTML', 'XML', 'MHTML',
  'PPTX', 'PPT', 'XPS', 'OXPS', 'DJVU', 'DJV', 'OFD', 'CAJ',
};

/// The format of a file by its name, or null if the app cannot open it.
String? formatOf(String name) {
  final extension = name.split('.').last.toUpperCase();
  return bookFormats.contains(extension) ? extension : null;
}

/// "书名(作者).txt", the usual naming of plain-text novels.
({String title, String author})? splitTextName(String name) {
  final bare = name.replaceFirst(RegExp(r'\.[^.]+$'), '');
  final match = RegExp(r'^(.+?)\s*[（(]([^()（）]{1,20})[)）]\s*$').firstMatch(bare);
  if (match == null) return null;
  final author = match[2]!.trim();
  if (RegExp(r'\d|版|卷|集|篇|部|章|edition', caseSensitive: false).hasMatch(author)) {
    return null;
  }
  return (title: match[1]!.trim(), author: author.replaceFirst(RegExp(r'^作者[:：]\s*'), ''));
}
