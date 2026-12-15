import 'package:flutter/widgets.dart';
import 'package:shad/shad.dart';

import '../desktop_controller.dart';
import '../search.dart';

/// Any value, only yes, or only no.
enum _Choice { any, yes, no }

_Choice _choiceOf(bool? value) => switch (value) {
  null => _Choice.any,
  true => _Choice.yes,
  false => _Choice.no,
};

bool? _valueOf(_Choice choice) => switch (choice) {
  _Choice.any => null,
  _Choice.yes => true,
  _Choice.no => false,
};

/// The sources of the source filter, by `LinkSource` name.
const _sources = {
  '': 'Any',
  'chromeExtension': 'Chrome',
  'manual': 'Manual',
  'goodLinks': 'GoodLinks',
};

/// The filters of the link list (GH-97): tags, highlights, article text,
/// source, the saved date range, and one `customAttributes` filter.
class SearchFilters extends StatefulWidget {
  const SearchFilters({super.key, required this.controller});

  final DesktopController controller;

  @override
  State<SearchFilters> createState() => _SearchFiltersState();
}

class _SearchFiltersState extends State<SearchFilters> {
  DesktopSearch get _search => widget.controller.search;

  late final _tags = TextEditingController(text: _search.tags.join(', '));
  late final _from = TextEditingController(text: _day(_search.savedFrom));
  late final _before = TextEditingController(text: _day(_search.savedBefore));
  late final _path = TextEditingController(text: _search.attributePath);
  late final _value = TextEditingController(text: _search.attributeValue);
  late var _highlights = _choiceOf(_search.hasHighlights);
  late var _article = _choiceOf(_search.hasArticle);
  late var _source = _search.source ?? '';
  String? _error;

  static String _day(DateTime? time) =>
      time == null ? '' : time.toIso8601String().substring(0, 10);

  /// The day of [text] as `YYYY-MM-DD`, at 00:00 UTC, or null when empty.
  static DateTime? _parseDay(String text, String name) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(trimmed);
    final day = match == null
        ? null
        : DateTime.utc(
            int.parse(match[1]!),
            int.parse(match[2]!),
            int.parse(match[3]!),
          );
    if (day == null || _day(day) != trimmed) {
      throw FormatException('Write the $name date as YYYY-MM-DD.');
    }
    return day;
  }

  @override
  void dispose() {
    for (final field in [_tags, _from, _before, _path, _value]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _apply() async {
    final DesktopSearch next;
    try {
      final from = _parseDay(_from.text, 'from');
      final before = _parseDay(_before.text, 'before');
      next = _search.copyWith(
        tags: [
          for (final tag in _tags.text.split(','))
            if (tag.trim().isNotEmpty) tag.trim(),
        ],
        hasHighlights: () => _valueOf(_highlights),
        hasArticle: () => _valueOf(_article),
        source: () => _source.isEmpty ? null : _source,
        savedFromOrNull: () => from,
        savedBeforeOrNull: () => before,
        attributePath: _path.text.trim(),
        attributeValue: _value.text,
      );
      // Check the path before the query goes to the server.
      attributesJson(next.attributePath, next.attributeValue);
    } on FormatException catch (error) {
      setState(() => _error = error.message);
      return;
    }
    setState(() => _error = null);
    await widget.controller.setSearch(next);
  }

  Future<void> _clear() async {
    for (final field in [_tags, _from, _before, _path, _value]) {
      field.clear();
    }
    setState(() {
      _highlights = _Choice.any;
      _article = _Choice.any;
      _source = '';
      _error = null;
    });
    await widget.controller.setSearch(_search.withoutFilters());
  }

  Widget _choice(
    String label,
    Key key,
    _Choice value,
    void Function(_Choice) set,
  ) => _row(
    label,
    ShadTabs<_Choice>(
      key: key,
      value: value,
      onChanged: (choice) => setState(() => set(choice)),
      tabs: const [
        ShadTab(value: _Choice.any, child: Text('Any')),
        ShadTab(value: _Choice.yes, child: Text('With')),
        ShadTab(value: _Choice.no, child: Text('Without')),
      ],
    ),
  );

  Widget _row(String label, Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        SizedBox(width: 120, child: Text(label)),
        Expanded(
          child: Align(alignment: Alignment.centerLeft, child: child),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return ShadCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _row(
            'Tags',
            ShadInput(
              key: const Key('filter-tags'),
              controller: _tags,
              placeholder: const Text('travel, rail'),
            ),
          ),
          _choice(
            'Highlights',
            const Key('filter-highlights'),
            _highlights,
            (value) => _highlights = value,
          ),
          _choice(
            'Article text',
            const Key('filter-article'),
            _article,
            (value) => _article = value,
          ),
          _row(
            'Source',
            ShadTabs<String>(
              key: const Key('filter-source'),
              value: _source,
              onChanged: (value) => setState(() => _source = value),
              tabs: [
                for (final entry in _sources.entries)
                  ShadTab(value: entry.key, child: Text(entry.value)),
              ],
            ),
          ),
          _row(
            'Saved',
            Row(
              children: [
                Expanded(
                  child: ShadInput(
                    key: const Key('filter-from'),
                    controller: _from,
                    placeholder: const Text('From YYYY-MM-DD'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ShadInput(
                    key: const Key('filter-before'),
                    controller: _before,
                    placeholder: const Text('Before YYYY-MM-DD'),
                  ),
                ),
              ],
            ),
          ),
          _row(
            'Attribute',
            Row(
              children: [
                Expanded(
                  child: ShadInput(
                    key: const Key('filter-attribute-path'),
                    controller: _path,
                    placeholder: const Text('goodlinks.fields.author'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ShadInput(
                    key: const Key('filter-attribute-value'),
                    controller: _value,
                    placeholder: const Text('Value'),
                  ),
                ),
              ],
            ),
          ),
          if (_error case final error?)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                error,
                key: const Key('filter-error'),
                style: theme.textTheme.small.copyWith(
                  color: theme.colorScheme.destructive,
                ),
              ),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              ShadButton.outline(
                key: const Key('clear-filters'),
                onPressed: _clear,
                child: const Text('Clear'),
              ),
              const SizedBox(width: 8),
              ShadButton(
                key: const Key('apply-filters'),
                onPressed: _apply,
                child: const Text('Apply'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
