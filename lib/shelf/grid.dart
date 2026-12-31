import 'dart:math';

import 'package:flutter/widgets.dart';

import '../data/book.dart';
import '../look/motion.dart';
import '../look/palette.dart';
import '../look/type.dart';
import '../native.dart';
import '../ui/controls.dart';
import 'cover.dart';
import 'geometry.dart';
import 'panel.dart';

/// Covers side by side, for large libraries.
class ShelfGrid extends StatelessWidget {
  const ShelfGrid({
    super.key,
    required this.books,
    required this.numbers,
    required this.onOpen,
    required this.onMore,
    required this.hiddenId,
    required this.shift,
  });

  final List<Book> books;
  final Map<String, int> numbers;

  /// Opens a book from where its cover is on the screen.
  final void Function(Book book, Rect cover) onOpen;
  final ValueChanged<Book> onMore;

  /// The book being opened, which is drawn above the grid meanwhile.
  final String? hiddenId;
  final ValueNotifier<double> shift;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final insets = Native.instance.insets.value;
      final columns = max(3, (box.maxWidth / 132).floor());
      const gap = 18.0;
      final width = (box.maxWidth - insets.horizontal - 40 - gap * (columns - 1)) / columns;
      return NotificationListener<ScrollUpdateNotification>(
        onNotification: (scroll) {
          // The backdrop slides along a little.
          shift.value = scroll.metrics.pixels / 90;
          return false;
        },
        child: ScrollConfiguration(
          behavior: const _GridScroll(),
          child: GridView.builder(
            padding: EdgeInsets.fromLTRB(
              insets.left + 20,
              insets.top + headerHeight + 8,
              insets.right + 20,
              insets.bottom + 32,
            ),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: gap,
              mainAxisSpacing: 22,
              mainAxisExtent: width / 0.69 + 62,
            ),
            itemCount: books.length,
            itemBuilder: (context, index) {
              final book = books[index];
              return Appear(
                key: ValueKey(book.id),
                delay: Duration(milliseconds: 36 * min(index, 14)),
                offset: const Offset(0, 30),
                child: _GridItem(
                  book: book,
                  number: numbers[book.id] ?? 1,
                  width: width,
                  hidden: book.id == hiddenId,
                  onOpen: onOpen,
                  onMore: onMore,
                ),
              );
            },
          ),
        ),
      );
    },
  );
}

class _GridItem extends StatelessWidget {
  const _GridItem({
    required this.book,
    required this.number,
    required this.width,
    required this.hidden,
    required this.onOpen,
    required this.onMore,
  });

  final Book book;
  final int number;
  final double width;
  final bool hidden;
  final void Function(Book book, Rect cover) onOpen;
  final ValueChanged<Book> onMore;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final cover = GlobalObjectKey((book.id, 'cover'));
    return Pressable(
      label: book.title,
      depth: 0.04,
      onTap: () {
        final frame = cover.currentContext!.findRenderObject()! as RenderBox;
        onOpen(book, frame.localToGlobal(Offset.zero) & frame.size);
      },
      onLongPress: () => onMore(book),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Opacity(
            opacity: hidden ? 0 : 1,
            child: Container(
              key: cover,
              width: width,
              height: width / 0.69,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(5),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x4D0A0E18),
                    blurRadius: 18,
                    offset: Offset(0, 11),
                    spreadRadius: -7,
                  ),
                  BoxShadow(color: Color(0x1F0A0E18), blurRadius: 5, offset: Offset(0, 2)),
                ],
              ),
              child: CoverArt(book: book, number: number),
            ),
          ),
          const SizedBox(height: 9),
          Text(
            book.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.3),
          ),
          const SizedBox(height: 1),
          Text(
            progressText(book),
            maxLines: 1,
            style: Type.small.merge(Type.numbers).copyWith(fontSize: 11.5, color: palette.text3),
          ),
        ],
      ),
    );
  }
}

class _GridScroll extends ScrollBehavior {
  const _GridScroll();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => const BouncingScrollPhysics();

  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) =>
      child;
}
