part of 'app_view.dart';

extension _LinkView on _AppViewState {
  Component _listTools() => div(classes: 'list-tools', [
    div(
      classes: 'states',
      attributes: {'role': 'group', 'aria-label': 'Reading state'},
      [
        for (final state in SearchState.values)
          button(
            type: ButtonType.button,
            disabled: _c.busy,
            attributes: {
              'aria-pressed': '${_c.search.state == state}',
              'data-state': state.name,
            },
            onClick: () {
              final next = _form.copyWith(state: state);
              _draft = null;
              _c.find(next);
            },
            [Component.text(_capital(state.name))],
          ),
      ],
    ),
    if (!_c.search.isEmpty)
      _button('clear-search', 'Clear filters', () {
        _draft = null;
        _c.clearSearch();
      }),
    span(classes: 'order', [Component.text('Newest first')]),
    navigationLink(
      _c,
      'open-archive',
      '/#archive',
      [icon('archive')],
      classes: 'archive-link',
      attributes: {
        'data-action': 'open-archive',
        'aria-label': 'Manage archived links',
        'title': 'Manage archived links',
      },
    ),
  ]);

  String _capital(String word) => word[0].toUpperCase() + word.substring(1);

  String _shortDate(String date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final value = DateTime.parse(date);
    return '${months[value.month - 1]} ${value.day}';
  }

  Component _linkItem(LinkRow row, int index, {Key? key}) {
    final group = row.groups.firstOrNull;
    return li(
      key: key,
      classes: 'link story ${row.state}',
      attributes: {'data-test': 'link', 'data-url': row.url},
      [
        siteMark(row.site),
        div(classes: 'story-copy', [
          a(
            id: 'link-$index',
            classes: 'story-title',
            href: row.url,
            target: Target.blank,
            attributes: {'rel': 'noopener noreferrer', 'title': row.title},
            [Component.text(row.title)],
          ),
          div(classes: 'meta', [
            span(classes: 'site', [Component.text(row.site)]),
            if (group != null && !_c.sessions.open)
              navigationLink(
                _c,
                'group-$index',
                SessionsController.address(group),
                [
                  icon('sessions'),
                  span([Component.text(group.substring(sessionPrefix.length))]),
                  if (row.groups.length > 1)
                    Component.text('+${row.groups.length - 1}'),
                ],
                classes: 'membership',
                attributes: {
                  'data-action': 'open-session',
                  'title': group.substring(sessionPrefix.length),
                },
              ),
          ]),
        ]),
        span(classes: 'reading ${row.state}', [
          if (row.state == 'unread')
            span(classes: 'dot', [])
          else
            icon(row.state == 'read' ? 'check' : 'archive'),
          Component.text(_capital(row.state)),
        ]),
        span(
          classes: 'date',
          attributes: {'title': row.saved},
          [Component.text(_shortDate(row.saved))],
        ),
        if (component.demo case final demo?) demo.rowActions(row, index),
        _utility(
          'preview-$index',
          'Details for ${row.title}',
          'forward',
          () => _inspect(row, index),
        ),
      ],
    );
  }

  void _inspect(LinkRow link, int index) {
    (element('reader') as web.HTMLDialogElement).showModal();
    _update(() => _preview = (link, index));
    afterPaint(() => focusElement('close-reader'));
  }

  void _closePreview() {
    final index = _preview?.$2;
    (element('reader') as web.HTMLDialogElement?)?.close();
    _update(() => _preview = null);
    if (index != null) focusElement('preview-$index');
  }

  Component _reader() => dialog(
    id: 'reader',
    classes: 'reader',
    open: _preview != null,
    attributes: {
      'aria-labelledby': 'preview-title',
      if (_preview case (_, final index)) 'data-return': 'preview-$index',
    },
    events: _modalEvents('reader', _closePreview),
    [
      if (_preview case (final row, _))
        div(classes: 'reader-inside', [
          div(classes: 'reader-heading', [
            siteMark(row.site),
            span([Component.text(row.site)]),
            _utility('close-reader', 'Close details', 'close', _closePreview),
          ]),
          h2(id: 'preview-title', [Component.text(row.title)]),
          p(classes: 'help', [
            Component.text('Saved ${row.saved} · ${_capital(row.state)}'),
          ]),
          a(
            href: row.url,
            target: Target.blank,
            attributes: {'rel': 'noopener noreferrer'},
            classes: 'open-link',
            [Component.text(row.url), icon('up')],
          ),
          for (final (i, tag) in row.groups.indexed)
            navigationLink(_c, 'related-$i', SessionsController.address(tag), [
              icon('sessions'),
              Component.text(tag.substring(sessionPrefix.length)),
              icon('forward'),
            ], classes: 'related'),
        ]),
    ],
  );
}
