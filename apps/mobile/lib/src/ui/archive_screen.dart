import 'package:atode_core/atode_core.dart';
import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

import '../mobile_controller.dart';
import 'parts.dart';

/// The archived links, with Delete and a check box on each row, "Select
/// all", and "Delete selected" (GH69-AC11, GH69-AC12).
class ArchiveScreen extends StatelessWidget {
  const ArchiveScreen({super.key, required this.controller});

  final MobileController controller;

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
  Widget build(BuildContext context) => EdgeSwipeBack(
    child: ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final theme = ShadTheme.of(context);
        final links = controller.archivedLinks;
        final checked = [
          for (final link in links)
            if (controller.checked.contains(link.normalizedUrl))
              link.normalizedUrl,
        ];
        return AppScreen(
          title: 'Archived',
          leading: IconAction(
            buttonKey: const ValueKey('archive-back'),
            label: 'Back',
            icon: const Icon(LucideIcons.arrowLeft),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          body: links.isEmpty
              ? const Center(child: Text('No archived links.'))
              : ListView.separated(
                  key: const ValueKey('archived-links'),
                  padding: EdgeInsets.zero,
                  itemCount: links.length,
                  separatorBuilder: (_, _) =>
                      const ShadSeparator.horizontal(margin: EdgeInsets.zero),
                  itemBuilder: (context, i) => _ArchivedRow(
                    link: links[i],
                    checked: controller.checked.contains(
                      links[i].normalizedUrl,
                    ),
                    onChecked: () => controller.toggleChecked(links[i]),
                    onDelete: () =>
                        _askDelete(context, [links[i].normalizedUrl]),
                  ),
                ),
          bottom: links.isEmpty
              ? null
              : ColoredBox(
                  color: theme.colorScheme.muted,
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          ShadCheckbox(
                            key: const ValueKey('select-all'),
                            value: checked.length == links.length,
                            onChanged: (_) => controller.checkAll(),
                            label: const Text('Select all'),
                          ),
                          const Spacer(),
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
    ),
  );
}

class _ArchivedRow extends StatelessWidget {
  const _ArchivedRow({
    required this.link,
    required this.checked,
    required this.onChecked,
    required this.onDelete,
  });

  final Link link;
  final bool checked;
  final VoidCallback onChecked;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final title = link.title.isEmpty ? link.url : link.title;
    return Padding(
      key: const ValueKey('archived-row'),
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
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
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.p.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    Uri.tryParse(link.url)?.host ?? '',
                    style: mutedStyle(theme),
                  ),
                ],
              ),
            ),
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
