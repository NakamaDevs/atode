import 'package:atode_core/atode_core.dart';
import 'package:atode_theme/anchored_list.dart';
import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

import '../mobile_controller.dart';
import 'parts.dart';
import 'site_mark.dart';

/// The archived links, with Delete and a check box on each row, "Select
/// all", and "Delete selected" (GH69-AC11, GH69-AC12).
class ArchiveView extends StatelessWidget {
  const ArchiveView({
    super.key,
    required this.controller,
    required this.onBack,
  });

  final MobileController controller;

  /// Shows Saved links again.
  final VoidCallback onBack;

  /// Asks before the archived links of [keys] go, then deletes them.
  Future<void> _askDelete(BuildContext context, List<String> keys) async {
    if (keys.isEmpty) return;
    final count = keys.length;
    final confirmed = await showShadDialog<bool>(
      context: context,
      builder: (context) => ShadDialog.alert(
        title: Text(
          count == 1
              ? 'Delete 1 archived link?'
              : 'Delete $count archived links?',
        ),
        description: const Text('This cannot be undone.'),
        actions: [
          ShadButton.outline(
            key: const ValueKey('cancel-delete'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          ShadButton.destructive(
            key: const ValueKey('confirm-delete'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) await controller.deleteArchived(keys);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final links = controller.archive;
      final checked = controller.checked.toList();
      return DestinationView(
        title: 'Archived',
        count: links.length,
        leading: IconAction(
          buttonKey: const ValueKey('archive-back'),
          label: 'Back',
          icon: const Icon(LucideIcons.arrowLeft),
          onPressed: onBack,
        ),
        body: links.length == 0
            ? const Center(child: Text('No archived links.'))
            : AnchoredList(
                key: const ValueKey('archived-links'),
                changes: controller,
                move: () => links.move,
                length: () => links.length,
                onVisible: links.visible,
                onScrolling: (value) => links.scrolling = value,
                onSettled: controller.keepArchivePlace,
                prototype: const RowPrototype(padding: _ArchivedRow.padding),
                itemBuilder: (context, i) => SeparatedRow(
                  first: i == 0,
                  child: switch (links[i]) {
                    final link? => _ArchivedRow(
                      link: link,
                      checked: controller.checked.contains(link.normalizedUrl),
                      onChecked: () => controller.toggleChecked(link),
                      onDelete: () => _askDelete(context, [link.normalizedUrl]),
                    ),
                    // Its page loads.
                    null => const SizedBox.expand(),
                  },
                ),
              ),
        bottom: links.length == 0
            ? null
            : ColoredBox(
                color: tokensOf(context).surface,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: pageInset,
                    vertical: 8,
                  ),
                  // With large text, the button goes below the check box. Its
                  // label is one line, so it has a limit.
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 2,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      runSpacing: 8,
                      children: [
                        ShadCheckbox(
                          key: const ValueKey('select-all'),
                          value: checked.length == links.length,
                          onChanged: (_) => controller.checkAll(),
                          label: const Text('Select all'),
                        ),
                        ShadButton.destructive(
                          key: const ValueKey('delete-selected'),
                          enabled: checked.isNotEmpty,
                          onPressed: () => _askDelete(context, checked),
                          child: Text('Delete selected (${checked.length})'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      );
    },
  );
}

class _ArchivedRow extends StatelessWidget {
  const _ArchivedRow({
    required this.link,
    required this.checked,
    required this.onChecked,
    required this.onDelete,
  });

  static const padding = EdgeInsets.fromLTRB(pageInset, 11, 4, 11);

  final Link link;
  final bool checked;
  final VoidCallback onChecked;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final title = link.title.isEmpty ? link.url : link.title;
    return Padding(
      key: const ValueKey('archived-row'),
      padding: padding,
      child: Row(
        children: [
          Semantics(
            label: 'Select $title',
            child: ShadCheckbox(
              key: const ValueKey('check'),
              value: checked,
              onChanged: (_) => onChecked(),
            ),
          ),
          const SizedBox(width: 12),
          SiteMark(Uri.tryParse(link.url)?.host ?? ''),
          const SizedBox(width: 10),
          Expanded(
            child: MergeSemantics(child: LinkText(link: link)),
          ),
          IconAction(
            buttonKey: const ValueKey('delete'),
            label: 'Delete',
            icon: const Icon(LucideIcons.trash2),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}
