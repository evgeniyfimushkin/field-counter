import 'package:flutter/material.dart';

import 'model.dart';

/// A short path stays inline. Long paths keep their ends and open as a list.
class FolderPath extends StatelessWidget {
  const FolderPath({super.key, required this.store, required this.folderId});
  final Store store;
  final String folderId;

  @override
  Widget build(BuildContext context) {
    final path = store.folderTrail(folderId);
    final title = store.english ? 'Folder path' : 'Путь к папке';
    const style = TextStyle(
      fontSize: 12,
      color: Color(0xffc7baa6),
      height: 1.35,
    );
    const separator = ' › ';
    String join() => path.map((f) => f.name).join(separator);
    void showPath() {
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        useSafeArea: true,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: path.length,
                  itemBuilder: (context, index) => ListTile(
                    leading: Icon(
                      index == 0
                          ? Icons.folder_outlined
                          : Icons.subdirectory_arrow_right,
                    ),
                    title: Text(path[index].name),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget label(String text) =>
        Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    return LayoutBuilder(
      builder: (context, c) {
        if (path.length <= 5) {
          final text = join();
          final painter = TextPainter(
            text: TextSpan(
              text: text,
              style: DefaultTextStyle.of(context).style.merge(style),
            ),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          )..layout(maxWidth: c.maxWidth);
          final fits = !painter.didExceedMaxLines;
          painter.dispose();
          if (fits) return label(text);
        }
        return Semantics(
          label: title,
          button: true,
          child: InkWell(
            onTap: showPath,
            child: Row(
              children: [
                Expanded(child: label(path.first.name)),
                if (path.length > 1) ...[
                  label(path.length > 2 ? ' › … › ' : separator),
                  Expanded(child: label(path.last.name)),
                ],
                const Icon(
                  Icons.unfold_more,
                  size: 16,
                  color: Color(0xffffb65c),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
