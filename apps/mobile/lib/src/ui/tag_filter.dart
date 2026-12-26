import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

import '../mobile_controller.dart';
import 'parts.dart';

/// Asks for the tags of the main list (GH126-AC5).
Future<void> showTagFilter(BuildContext context, MobileController controller) =>
    showShadDialog<void>(
      context: context,
      builder: (context) => _TagFilterDialog(controller: controller),
    );

class _TagFilterDialog extends StatefulWidget {
  const _TagFilterDialog({required this.controller});

  final MobileController controller;

  @override
  State<_TagFilterDialog> createState() => _TagFilterDialogState();
}

class _TagFilterDialogState extends State<_TagFilterDialog> {
  late final _tags = TextEditingController(
    text: widget.controller.filterTags.join(', '),
  );
  final _focus = FocusNode();

  @override
  void dispose() {
    _tags.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _apply() {
    widget.controller.filterByTags(_tags.text.split(','));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => ShadDialog(
    title: const Text('Filter by tag'),
    description: const Text(
      'The list shows the links that have each tag. Put a comma between tags.',
    ),
    actions: [
      ShadButton.outline(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      ShadButton(
        key: const ValueKey('apply-filter'),
        onPressed: _apply,
        child: const Text('Apply'),
      ),
    ],
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Field(
        label: 'Tags',
        focusNode: _focus,
        child: ShadInput(
          key: const ValueKey('filter-tags'),
          controller: _tags,
          focusNode: _focus,
          autofocus: true,
          autocorrect: false,
          onSubmitted: (_) => _apply(),
        ),
      ),
    ),
  );
}

/// The active filter above the list, with a button that clears it.
class TagFilterBar extends StatelessWidget {
  const TagFilterBar({super.key, required this.controller});

  final MobileController controller;

  @override
  Widget build(BuildContext context) {
    final tags = controller.filterTags;
    return ColoredBox(
      color: ShadTheme.of(context).colorScheme.muted,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(pageInset, 0, 10, 0),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '${tags.length == 1 ? 'Tag' : 'Tags'}: ${tags.join(', ')}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconAction(
              buttonKey: const ValueKey('clear-filter'),
              label: 'Clear the filter',
              icon: const Icon(LucideIcons.x),
              onPressed: () => controller.filterByTags(const []),
            ),
          ],
        ),
      ),
    );
  }
}
