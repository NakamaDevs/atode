import 'package:atode_cli/atode_cli.dart' show ArticleReadStatus;
import 'package:atode_theme/atode_theme.dart';
import 'package:flutter/rendering.dart' show SelectedContent;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

import '../desktop_controller.dart';
import '../reader.dart';

/// The reader of one link (GH-73): the facts, the GoodLinks highlights and
/// notes, and the article text, with the reading settings, the keys, and
/// the search in the text.
class ReaderView extends StatefulWidget {
  const ReaderView({
    super.key,
    required this.controller,
    required this.content,
    required this.onClose,
  });

  final DesktopController controller;
  final ReaderContent content;

  /// Closes the reader: Escape and "Back".
  final VoidCallback onClose;

  @override
  State<ReaderView> createState() => _ReaderViewState();
}

class _ReaderViewState extends State<ReaderView> {
  final _focus = FocusNode(debugLabel: 'reader');
  final _searchFocus = FocusNode(debugLabel: 'reader search');
  final _search = TextEditingController();

  /// The mark of the current match, to scroll to it.
  final _current = GlobalKey(debugLabel: 'current match');
  (String, int)? _shown;

  /// The selectable article text, and what is selected in it (GH73-AC22).
  final _region = GlobalKey<SelectableRegionState>(debugLabel: 'article');
  var _selection = '';

  bool get _canHighlight => _selection.trim().isNotEmpty;

  Future<void> _highlight() async {
    if (!_canHighlight) return;
    await controller.addHighlight(_selection);
    _region.currentState?.clearSelection();
    if (mounted) setState(() => _selection = '');
  }

  void _selected(SelectedContent? content) {
    final text = content?.plainText ?? '';
    if (text != _selection) setState(() => _selection = text);
  }

  DesktopController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    // The list goes away in this frame, and its focus goes back to the search
    // field. So the reader asks for it: autofocus never takes the focus from
    // another control (GH151-AC1).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    _searchFocus.dispose();
    _search.dispose();
    super.dispose();
  }

  void _larger() =>
      controller.setReaderSettings(controller.readerSettings.larger());

  void _smaller() =>
      controller.setReaderSettings(controller.readerSettings.smaller());

  /// Scrolls to the current match after the frame, when it changed.
  void _scrollToMatch() {
    final now = (controller.readerQuery, controller.readerMatch);
    if (controller.readerMatches.isEmpty || now == _shown) return;
    _shown = now;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _current.currentContext;
      if (context == null || !context.mounted) return;
      Scrollable.ensureVisible(context, alignment: 0.3);
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = controller.readerSettings;
    final page = switch (settings.theme) {
      ReaderTheme.app => ShadTheme.of(context),
      ReaderTheme.light => atodeLightTheme,
      ReaderTheme.dark => atodeDarkTheme,
    };
    _scrollToMatch();
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): widget.onClose,
        const SingleActivator(LogicalKeyboardKey.keyF, meta: true):
            _searchFocus.requestFocus,
        const SingleActivator(LogicalKeyboardKey.keyG, meta: true):
            controller.nextMatch,
        const SingleActivator(LogicalKeyboardKey.keyG, meta: true, shift: true):
            controller.previousMatch,
        const SingleActivator(LogicalKeyboardKey.enter, shift: true):
            controller.previousMatch,
        const SingleActivator(LogicalKeyboardKey.equal, meta: true): _larger,
        const SingleActivator(LogicalKeyboardKey.minus, meta: true): _smaller,
        const SingleActivator(LogicalKeyboardKey.keyH, meta: true, shift: true):
            _highlight,
      },
      child: Focus(
        focusNode: _focus,
        child: Column(
          key: const Key('reader'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _controls(settings),
            const ShadSeparator.horizontal(margin: EdgeInsets.zero),
            Expanded(
              child: ShadTheme(
                data: page,
                child: ColoredBox(
                  key: const Key('reader-page'),
                  color: page.colorScheme.background,
                  child: _Page(
                    controller: controller,
                    content: widget.content,
                    settings: settings,
                    theme: page,
                    matches: controller.readerMatches,
                    current: controller.readerMatch,
                    currentKey: _current,
                    regionKey: _region,
                    onSelected: _selected,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _controls(ReaderSettings settings) {
    final matches = controller.readerMatches.length;
    final query = controller.readerQuery.trim();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      // One row. A narrow window scrolls it to the side.
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          spacing: 12,
          children: [
            ShadButton.ghost(
              key: const Key('reader-back'),
              onPressed: widget.onClose,
              leading: const Icon(LucideIcons.arrowLeft),
              child: const Text('Back'),
            ),
            SizedBox(
              width: 220,
              child: ShadInput(
                key: const Key('reader-search'),
                controller: _search,
                focusNode: _searchFocus,
                onChanged: controller.setReaderQuery,
                onSubmitted: (_) {
                  controller.nextMatch();
                  _searchFocus.requestFocus();
                },
                placeholder: const Text('Find in the text'),
                leading: const Icon(LucideIcons.search, size: 16),
              ),
            ),
            ShadTooltip(
              builder: (_) => const Text('Highlight the selected text (⌘⇧H)'),
              child: ShadIconButton.outline(
                key: const Key('reader-highlight'),
                semanticLabel: 'Highlight the selected text',
                enabled: _canHighlight,
                onPressed: _highlight,
                icon: const Icon(LucideIcons.highlighter, size: 16),
              ),
            ),
            if (query.isNotEmpty)
              Text(
                matches == 0
                    ? 'No match'
                    : '${controller.readerMatch + 1} of $matches',
              ),
            ShadTabs<ReaderFont>(
              key: const Key('reader-font'),
              value: settings.font,
              onChanged: (font) =>
                  controller.setReaderSettings(settings.copyWith(font: font)),
              tabs: [
                for (final font in ReaderFont.values)
                  ShadTab(value: font, child: Text(font.label)),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ShadButton.outline(
                  key: const Key('reader-smaller'),
                  size: ShadButtonSize.sm,
                  enabled: settings.size > ReaderSettings.smallest,
                  onPressed: _smaller,
                  child: const Text('A−'),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text('${settings.size} pt'),
                ),
                ShadButton.outline(
                  key: const Key('reader-larger'),
                  size: ShadButtonSize.sm,
                  enabled: settings.size < ReaderSettings.largest,
                  onPressed: _larger,
                  child: const Text('A+'),
                ),
              ],
            ),
            ShadTabs<ReaderWidth>(
              key: const Key('reader-width'),
              value: settings.width,
              onChanged: (width) =>
                  controller.setReaderSettings(settings.copyWith(width: width)),
              tabs: [
                for (final width in ReaderWidth.values)
                  ShadTab(value: width, child: Text(width.label)),
              ],
            ),
            ShadTabs<ReaderTheme>(
              key: const Key('reader-theme'),
              value: settings.theme,
              onChanged: (theme) =>
                  controller.setReaderSettings(settings.copyWith(theme: theme)),
              tabs: [
                for (final theme in ReaderTheme.values)
                  ShadTab(value: theme, child: Text(theme.label)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Page extends StatelessWidget {
  const _Page({
    required this.controller,
    required this.content,
    required this.settings,
    required this.theme,
    required this.matches,
    required this.current,
    required this.currentKey,
    required this.regionKey,
    required this.onSelected,
  });

  final DesktopController controller;
  final ReaderContent content;
  final ReaderSettings settings;
  final ShadThemeData theme;
  final List<TextMatch> matches;
  final int current;
  final GlobalKey currentKey;
  final GlobalKey<SelectableRegionState> regionKey;
  final ValueChanged<SelectedContent?> onSelected;

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style;
    final body = base.copyWith(
      // Sans is the font of the app (Inter).
      fontFamily: settings.font == ReaderFont.sans
          ? base.fontFamily
          : settings.font.family,
      fontSize: settings.size.toDouble(),
      height: 1.6,
      color: theme.colorScheme.foreground,
    );
    final muted = body.copyWith(
      fontSize: settings.size * 0.8,
      color: theme.colorScheme.mutedForeground,
    );
    TextStyle heading(double scale) => body.copyWith(
      fontSize: settings.size * scale,
      fontWeight: FontWeight.w700,
      height: 1.3,
    );
    // Each searched text, in the order of ReaderContent.segments.
    var segment = 0;
    Widget text(String value, TextStyle style, {String prefix = ''}) =>
        _marked(value, segment++, style, prefix: prefix);

    final facts = [
      ?content.author,
      if (content.wordCount case final words?) '$words words',
      if (content.readingMinutes case final minutes?) '$minutes min read',
    ];
    final gap = SizedBox(height: settings.size * 0.9);
    final space = settings.size * 0.7;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          key: const Key('reader-column'),
          constraints: BoxConstraints(maxWidth: settings.width.pixels),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              text(content.title, heading(1.6)),
              gap,
              if (facts.isNotEmpty) Text(facts.join(' · '), style: muted),
              Text(content.link.url, style: muted),
              if (content.summary case final summary?) ...[
                gap,
                text(summary, body.copyWith(fontStyle: FontStyle.italic)),
              ],
              gap,
              _Annotations(
                controller: controller,
                content: content,
                // The note is a searched text, after the summary.
                note: content.note == null ? null : text(content.note!, body),
                heading: heading(1.15),
                muted: muted,
                error: theme.colorScheme.destructive,
              ),
              if (content.highlights.isNotEmpty) ...[
                gap,
                Text('Highlights', style: heading(1.15)),
                for (final highlight in content.highlights)
                  _HighlightItem(
                    controller: controller,
                    highlight: highlight,
                    // The searched texts, in the order of the segments.
                    content: text(highlight.content, body),
                    note: highlight.note == null
                        ? null
                        : text(highlight.note!, muted),
                    muted: muted,
                    border: theme.colorScheme.primary,
                  ),
              ],
              gap,
              if (content.hasArticle)
                // Only the article text is selectable: a highlight comes
                // from it (GH73-AC22).
                SelectableRegion(
                  key: regionKey,
                  selectionControls: emptyTextSelectionControls,
                  onSelectionChanged: onSelected,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final block in content.blocks)
                        Padding(
                          padding: EdgeInsets.only(
                            bottom: block.kind == BlockKind.listItem
                                ? space / 3
                                : space,
                          ),
                          child: switch (block.kind) {
                            BlockKind.heading1 => text(
                              block.text,
                              heading(1.45),
                            ),
                            BlockKind.heading2 => text(
                              block.text,
                              heading(1.25),
                            ),
                            BlockKind.heading3 => text(
                              block.text,
                              heading(1.1),
                            ),
                            BlockKind.paragraph => text(block.text, body),
                            BlockKind.listItem => text(
                              block.text,
                              body,
                              prefix: '• ',
                            ),
                            BlockKind.quote => Container(
                              padding: const EdgeInsets.only(left: 12),
                              decoration: BoxDecoration(
                                border: Border(
                                  left: BorderSide(
                                    color: theme.colorScheme.border,
                                    width: 3,
                                  ),
                                ),
                              ),
                              child: text(
                                block.text,
                                body.copyWith(
                                  fontStyle: FontStyle.italic,
                                  color: theme.colorScheme.mutedForeground,
                                ),
                              ),
                            ),
                          },
                        ),
                    ],
                  ),
                )
              else
                _ArticleStatus(controller: controller, style: muted),
            ],
          ),
        ),
      ),
    );
  }

  /// [value] with each match of the search marked (GH73-AC13).
  Widget _marked(
    String value,
    int segment,
    TextStyle style, {
    String prefix = '',
  }) {
    final hits = [
      for (var i = 0; i < matches.length; i++)
        if (matches[i].segment == segment) (i, matches[i]),
    ];
    if (hits.isEmpty) return Text('$prefix$value', style: style);
    final spans = <InlineSpan>[if (prefix.isNotEmpty) TextSpan(text: prefix)];
    var at = 0;
    for (final (index, match) in hits) {
      if (match.start > at) {
        spans.add(TextSpan(text: value.substring(at, match.start)));
      }
      final isCurrent = index == current;
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: DecoratedBox(
            key: Key(isCurrent ? 'reader-match-current' : 'reader-match'),
            decoration: BoxDecoration(
              color: isCurrent
                  ? const Color(0xFFFFB020)
                  : const Color(0x66FFD060),
              borderRadius: BorderRadius.circular(2),
            ),
            child: KeyedSubtree(
              key: isCurrent ? currentKey : null,
              child: Text(
                value.substring(match.start, match.end),
                style: isCurrent
                    ? style.copyWith(color: const Color(0xFF000000))
                    : style,
              ),
            ),
          ),
        ),
      );
      at = match.end;
    }
    if (at < value.length) spans.add(TextSpan(text: value.substring(at)));
    return Text.rich(TextSpan(children: spans), style: style);
  }
}

/// The note and the tags of the link, which the person can change
/// (GH73-AC15, GH73-AC21).
class _Annotations extends StatefulWidget {
  const _Annotations({
    required this.controller,
    required this.content,
    required this.note,
    required this.heading,
    required this.muted,
    required this.error,
  });

  final DesktopController controller;
  final ReaderContent content;

  /// The shown note, with the search marks, or null for no note.
  final Widget? note;
  final TextStyle heading;
  final TextStyle muted;
  final Color error;

  @override
  State<_Annotations> createState() => _AnnotationsState();
}

class _AnnotationsState extends State<_Annotations> {
  final _note = TextEditingController();
  final _tag = TextEditingController();
  var _editing = false;

  DesktopController get controller => widget.controller;

  @override
  void dispose() {
    _note.dispose();
    _tag.dispose();
    super.dispose();
  }

  void _edit() {
    _note.text = widget.content.note ?? '';
    setState(() => _editing = true);
  }

  void _cancel() => setState(() => _editing = false);

  Future<void> _save() async {
    await controller.saveNote(_note.text);
    if (mounted && controller.readerError == null) {
      setState(() => _editing = false);
    }
  }

  /// Shift-Return is "previous match" in the reader. In the note it adds a
  /// line, as Return does.
  void _newLine() {
    final value = _note.value;
    final selection = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: value.text.length);
    _note.value = TextEditingValue(
      text: value.text.replaceRange(selection.start, selection.end, '\n'),
      selection: TextSelection.collapsed(offset: selection.start + 1),
    );
  }

  Future<void> _addTag(String value) async {
    final tag = value.trim();
    if (tag.isEmpty) return;
    _tag.clear();
    await controller.addTag(tag);
  }

  @override
  Widget build(BuildContext context) {
    final error = controller.readerError;
    final tags = widget.content.link.tags;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text('Note', style: widget.heading),
        if (_editing) ...[
          CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): _cancel,
              const SingleActivator(LogicalKeyboardKey.enter, meta: true):
                  _save,
              const SingleActivator(LogicalKeyboardKey.enter, shift: true):
                  _newLine,
            },
            child: ShadTextarea(
              key: const Key('reader-note-input'),
              controller: _note,
              autofocus: true,
              minHeight: 96,
              maxHeight: 320,
              placeholder: const Text('Write a note on this link'),
            ),
          ),
          Row(
            spacing: 8,
            children: [
              ShadButton(
                key: const Key('reader-note-save'),
                size: ShadButtonSize.sm,
                onPressed: _save,
                child: const Text('Save'),
              ),
              ShadButton.outline(
                key: const Key('reader-note-cancel'),
                size: ShadButtonSize.sm,
                onPressed: _cancel,
                child: const Text('Cancel'),
              ),
            ],
          ),
        ] else ...[
          widget.note ?? Text('No note.', style: widget.muted),
          Align(
            alignment: Alignment.centerLeft,
            child: ShadButton.outline(
              key: const Key('reader-note-edit'),
              size: ShadButtonSize.sm,
              onPressed: _edit,
              leading: const Icon(LucideIcons.pencil, size: 14),
              child: Text(
                widget.content.note == null ? 'Write a note' : 'Edit note',
              ),
            ),
          ),
        ],
        if (error != null)
          Text(
            error,
            key: const Key('reader-error'),
            style: widget.muted.copyWith(color: widget.error),
          ),
        const SizedBox(height: 4),
        Text('Tags', style: widget.heading),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final tag in tags)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ShadBadge.outline(
                    key: Key('reader-tag-$tag'),
                    child: Text(tag),
                  ),
                  ShadIconButton.ghost(
                    key: Key('reader-tag-remove-$tag'),
                    semanticLabel: 'Remove the tag $tag',
                    icon: const Icon(LucideIcons.x, size: 14),
                    width: 24,
                    height: 24,
                    onPressed: () => controller.removeTag(tag),
                  ),
                ],
              ),
            SizedBox(
              width: 180,
              child: ShadInput(
                key: const Key('reader-tag-input'),
                controller: _tag,
                placeholder: const Text('Add a tag'),
                onSubmitted: _addTag,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// One highlight. A highlight that the person made has "Note…" and
/// "Delete". A GoodLinks highlight is read-only (GH73-AC23).
class _HighlightItem extends StatefulWidget {
  const _HighlightItem({
    required this.controller,
    required this.highlight,
    required this.content,
    required this.note,
    required this.muted,
    required this.border,
  });

  final DesktopController controller;
  final ReaderHighlight highlight;
  final Widget content;
  final Widget? note;
  final TextStyle muted;
  final Color border;

  @override
  State<_HighlightItem> createState() => _HighlightItemState();
}

class _HighlightItemState extends State<_HighlightItem> {
  final _note = TextEditingController();
  var _editing = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _edit() {
    _note.text = widget.highlight.note ?? '';
    setState(() => _editing = true);
  }

  void _cancel() => setState(() => _editing = false);

  Future<void> _save() async {
    await widget.controller.saveHighlightNote(widget.highlight.id!, _note.text);
    if (mounted && widget.controller.readerError == null) {
      setState(() => _editing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final highlight = widget.highlight;
    final id = highlight.id;
    final small = widget.muted.copyWith(fontSize: 13);
    return Container(
      key: id == null ? null : Key('reader-highlight-$id'),
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 4, 0, 4),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: widget.border, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          widget.content,
          if (_editing) ...[
            CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.escape): _cancel,
                const SingleActivator(LogicalKeyboardKey.enter, meta: true):
                    _save,
              },
              child: ShadTextarea(
                key: const Key('reader-highlight-note-input'),
                controller: _note,
                autofocus: true,
                minHeight: 72,
                maxHeight: 240,
                placeholder: const Text('Write a note on this highlight'),
              ),
            ),
            Row(
              spacing: 8,
              children: [
                ShadButton(
                  key: const Key('reader-highlight-note-save'),
                  size: ShadButtonSize.sm,
                  onPressed: _save,
                  child: const Text('Save'),
                ),
                ShadButton.outline(
                  size: ShadButtonSize.sm,
                  onPressed: _cancel,
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ] else
            ?widget.note,
          if (id == null)
            Text('From GoodLinks', style: small)
          else if (!_editing)
            Row(
              children: [
                ShadButton.ghost(
                  key: Key('reader-highlight-note-$id'),
                  size: ShadButtonSize.sm,
                  onPressed: _edit,
                  child: const Text('Note…'),
                ),
                ShadButton.ghost(
                  key: Key('reader-highlight-delete-$id'),
                  size: ShadButtonSize.sm,
                  onPressed: () => widget.controller.deleteHighlight(id),
                  child: const Text('Delete'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// What the reader shows in the place of the article text (GH73-AC25 to
/// AC28).
class _ArticleStatus extends StatelessWidget {
  const _ArticleStatus({required this.controller, required this.style});

  final DesktopController controller;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final status = controller.readerArticleStatus;
    final message = switch (status) {
      null => 'Loading the article text…',
      ArticleReadStatus.text || ArticleReadStatus.none =>
        'Atode has no text of this article. Open the link to read it.',
      ArticleReadStatus.notSignedIn =>
        'Sign in to read the article text in Atode.',
      ArticleReadStatus.serverTooOld =>
        'The server has no article text yet. Open the link to read it.',
      ArticleReadStatus.failed => 'The article text did not load.',
    };
    return Column(
      key: const Key('reader-article-status'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(message, style: style),
        if (status == ArticleReadStatus.failed) ...[
          const SizedBox(height: 8),
          ShadButton.outline(
            key: const Key('reader-article-retry'),
            onPressed: controller.retryArticle,
            child: const Text('Try again'),
          ),
        ],
      ],
    );
  }
}
