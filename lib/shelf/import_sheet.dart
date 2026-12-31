import 'package:flutter/widgets.dart';

import '../data/importer.dart';
import '../look/icon.dart';
import '../look/palette.dart';
import '../look/strings.dart';
import '../look/type.dart';
import '../ui/check_row.dart';
import '../ui/controls.dart';
import '../ui/sheet.dart';

/// Where books come in: everything new in the reader's folders with one tap,
/// or single files.
class ImportSheet extends StatelessWidget {
  const ImportSheet({
    super.key,
    required this.open,
    required this.onClose,
    required this.importer,
    required this.onImport,
    required this.onPick,
  });

  final bool open;
  final VoidCallback onClose;
  final Importer importer;

  /// Imports the chosen files of the folders.
  final VoidCallback onImport;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) => Sheet(
    open: open,
    onClose: onClose,
    maxHeight: 0.82,
    label: Term.importBooks.text,
    builder: (context) => ListenableBuilder(
      listenable: importer,
      builder: (context, _) => AnimatedSize(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: _content(context),
      ),
    ),
  );

  Widget _content(BuildContext context) {
    final palette = Palette.of(context);
    final folders = importer.folders;
    final found = importer.found;
    final chosen = found.where((candidate) => candidate.chosen).length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 4, 22, 12),
          child: Text(Term.importBooks.text, style: Type.title.copyWith(fontSize: 21)),
        ),
        if (folders.isEmpty)
          _introduction(palette)
        else ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final folder in folders)
                  _FolderChip(
                    folder: folder,
                    broken: importer.unreadable.contains(folder.uri),
                    onRemove: () => importer.removeFolder(folder),
                  ),
                ChoiceChip(
                  text: Term.addFolder.text,
                  selected: false,
                  outlined: true,
                  icon: Glyph.plus,
                  onTap: importer.addFolder,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _summary(palette, chosen),
          if (found.isNotEmpty)
            Flexible(
              child: ListView.builder(
                shrinkWrap: found.length < 30,
                padding: const EdgeInsets.only(top: 4),
                itemExtent: 46,
                itemCount: found.length,
                itemBuilder: (context, index) {
                  final candidate = found[index];
                  return CheckRow(
                    text: candidate.file.name,
                    on: candidate.chosen,
                    onChanged: (on) => importer.choose(candidate, on),
                    trailing: Padding(
                      padding: const EdgeInsets.only(left: 10),
                      child: Text(
                        candidate.removed
                            ? Term.removedBefore.text
                            : candidate.file.size > 0
                            ? formatSize(candidate.file.size)
                            : '',
                        style: Type.small.merge(Type.numbers).copyWith(color: palette.text3),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 18),
          child: Row(
            children: [
              Expanded(
                child: PillButton(
                  text: Term.chooseFiles.text,
                  icon: Glyph.upload,
                  kind: ButtonKind.plain,
                  onTap: onPick,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: folders.isEmpty ? 1 : 2,
                child: folders.isEmpty
                    ? PillButton(
                        text: Term.chooseFolder.text,
                        icon: Glyph.folder,
                        kind: ButtonKind.accent,
                        onTap: importer.addFolder,
                      )
                    : PillButton(
                        text: chosen > 0 ? Term.importCount({'n': chosen}) : Term.importAll.text,
                        icon: Glyph.plus,
                        kind: ButtonKind.accent,
                        onTap: chosen > 0 && !importer.scanning ? onImport : null,
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _introduction(Palette palette) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 22),
    child: Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: palette.fill, borderRadius: BorderRadius.circular(18)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LineIcon(Glyph.folder, size: 26, weight: 1.8, color: palette.accent),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(Term.folderHint.text, style: const TextStyle(fontSize: 14, height: 1.6)),
                const SizedBox(height: 8),
                Text(
                  Term.folderLimit.text,
                  style: Type.small.copyWith(color: palette.text2, height: 1.6),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _summary(Palette palette, int chosen) {
    final found = importer.found;
    final fresh = found.where((candidate) => !candidate.removed).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 0, 12, 4),
      child: Row(
        children: [
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              layoutBuilder: (child, previous) =>
                  Stack(alignment: Alignment.centerLeft, children: [...previous, ?child]),
              child: Column(
                key: ValueKey((importer.scanning, fresh, importer.known)),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    importer.scanning
                        ? Term.scanning.text
                        : fresh > 0
                        ? Term.foundNew({'n': fresh})
                        : Term.foundNone.text,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (!importer.scanning && importer.known > 0)
                    Text(
                      Term.skippedKnown({'n': importer.known}),
                      style: Type.small.copyWith(color: palette.text2),
                    ),
                ],
              ),
            ),
          ),
          if (found.length > 1)
            Pressable(
              onTap: () => importer.chooseAll(chosen < found.length),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Text(
                  chosen < found.length ? Term.selectAll.text : Term.selectNone.text,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: palette.accent,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FolderChip extends StatelessWidget {
  const _FolderChip({required this.folder, required this.broken, required this.onRemove});

  final Folder folder;
  final bool broken;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final ink = broken ? palette.danger : palette.text;
    return Container(
      height: 38,
      padding: const EdgeInsets.only(left: 13, right: 3),
      decoration: BoxDecoration(color: palette.fill, borderRadius: BorderRadius.circular(19)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          LineIcon(Glyph.folder, size: 16, color: broken ? palette.danger : palette.accent),
          const SizedBox(width: 7),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 190),
            child: Text(
              broken ? Term.folderGone.text : folder.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: ink),
            ),
          ),
          RoundButton(
            icon: Glyph.close,
            label: '${Term.removeFolder.text} ${folder.name}',
            size: 32,
            iconSize: 14,
            bare: true,
            color: palette.text2,
            onTap: onRemove,
          ),
        ],
      ),
    );
  }
}
