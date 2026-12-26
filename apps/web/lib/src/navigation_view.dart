part of 'app_view.dart';

extension _NavigationView on _AppViewState {
  void _leave() {
    if (_menuOpen) _closeMenu(focus: false);
    if (_preview != null) _closePreview();
    _draft = null;
    _label = _passkeyLabel = _email = '';
  }

  void _resize() {
    final old = web.document.activeElement?.id ?? '';
    final fromDrawer = _menuOpen || old == 'menu-trigger';
    if (_menuOpen) _closeMenu(focus: false);
    _update(() {});
    afterPaint(() {
      if (_nav.narrow && (old.startsWith('nav-') || old == 'switch-layout')) {
        focusElement('menu-trigger');
      } else if (!_nav.narrow && fromDrawer) {
        focusElement('nav-${_c.destination.name}');
      }
    });
  }

  void _layout(String choice) {
    final list = web.document.querySelector('[data-window="links"]');
    final before = list?.getBoundingClientRect().top;
    _update(() => _nav.choose(choice));
    afterPaint(() {
      if (list != null && before != null && before < 0 && list.isConnected) {
        web.window.scrollBy(0.toJS, list.getBoundingClientRect().top - before);
      }
    });
  }

  void _openMenu() {
    (element('drawer') as web.HTMLDialogElement).showModal();
    _update(() => _menuOpen = true);
    focusElement('nav-${_c.destination.name}');
  }

  void _closeMenu({bool focus = true}) {
    (element('drawer') as web.HTMLDialogElement?)?.close();
    _update(() => _menuOpen = false);
    if (focus) focusElement('menu-trigger');
  }

  /// Keep both ends of a native modal's keyboard order inside the page.
  Map<String, void Function(web.Event)> _modalEvents(
    String id,
    void Function() close,
  ) => {
    'click': (event) {
      if (event.target == element(id)) close();
    },
    'cancel': (event) {
      event.preventDefault();
      close();
    },
    'keydown': (event) {
      final key = event as web.KeyboardEvent;
      if (key.key != 'Tab') return;
      final stops = element(id)!.querySelectorAll('button:enabled,a[href]');
      if (stops.length == 0) return;
      final first = stops.item(0) as web.HTMLElement;
      final last = stops.item(stops.length - 1) as web.HTMLElement;
      if (web.document.activeElement == (key.shiftKey ? first : last)) {
        key.preventDefault();
        (key.shiftKey ? last : first).focus();
      }
    },
  };

  Component _utility(
    String id,
    String name,
    String glyph,
    void Function() action,
  ) => button(
    id: id,
    type: ButtonType.button,
    classes: 'icon-button',
    attributes: {'aria-label': name, 'title': name},
    onClick: action,
    [icon(glyph)],
  );

  Component _identity({bool duplicate = false}) {
    final words = _c.login
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty);
    final initials = words
        .take(2)
        .map((word) => String.fromCharCode(word.runes.first))
        .join()
        .toUpperCase();
    return div(classes: 'identity', [
      span(
        classes: 'avatar',
        attributes: {'aria-hidden': 'true'},
        [Component.text(initials)],
      ),
      span(
        classes: 'user',
        attributes: {if (!duplicate) 'data-test': 'login', 'title': _c.login},
        [Component.text(_c.login)],
      ),
    ]);
  }

  Component _destinations() => nav(
    classes: 'destinations',
    attributes: {'aria-label': 'Main'},
    [
      for (final page in Destination.values)
        navigationLink(
          _c,
          'nav-${page.name}',
          switch (page) {
            Destination.links => _c.linksAddress,
            Destination.sessions => '/#sessions',
            Destination.settings => '/#settings',
          },
          [icon(page.name), Component.text(page.label)],
          attributes: {
            'data-page': page.name,
            if (page == _c.destination) 'aria-current': 'page',
            if (page == Destination.sessions) 'data-action': 'open-sessions',
          },
        ),
    ],
  );

  Component _drawer() => dialog(
    id: 'drawer',
    open: _menuOpen,
    classes: 'drawer',
    attributes: {'aria-label': 'Navigation'},
    events: _modalEvents('drawer', _closeMenu),
    [
      div(classes: 'drawer-inside', [
        div(classes: 'drawer-title', [
          brand(),
          _utility('drawer-close', 'Close menu', 'close', _closeMenu),
        ]),
        _destinations(),
        _identity(duplicate: true),
      ]),
    ],
  );

  Component _top() => header(classes: 'chrome', [
    if (_nav.narrow)
      button(
        id: 'menu-trigger',
        type: ButtonType.button,
        classes: 'icon-button',
        attributes: {
          'aria-label': 'Open menu',
          'aria-controls': 'drawer',
          'aria-expanded': '$_menuOpen',
        },
        onClick: _openMenu,
        [icon('menu')],
      ),
    brand(),
    if (!_nav.narrow) _destinations(),
    div(classes: 'profile', [
      if (!_nav.narrow)
        _utility(
          'switch-layout',
          _nav.wide == 'tabs' ? 'Use left sidebar' : 'Use top tabs',
          _nav.wide == 'tabs' ? 'sidebar' : 'tabs',
          () => _layout(_nav.wide == 'tabs' ? 'sidebar' : 'tabs'),
        ),
      _identity(),
    ]),
  ]);

  Component _settings() => div(
    classes: 'settings',
    attributes: {'data-test': 'settings'},
    [
      if (_c.shownToken != null) _tokenPanel(),
      section(classes: 'clients preferences', [
        sectionTitle('Navigation', 'settings'),
        p(classes: 'help', [
          Component.text('Choose the layout for wide screens on this device.'),
        ]),
        div(
          classes: 'layout-options',
          attributes: {'role': 'group', 'aria-label': 'Wide layout'},
          [
            for (final (choice, label) in [
              ('tabs', 'Top tabs'),
              ('sidebar', 'Left sidebar'),
            ])
              button(
                type: ButtonType.button,
                attributes: {
                  'aria-pressed': '${_nav.wide == choice}',
                  'data-layout-choice': choice,
                },
                onClick: () => _layout(choice),
                [icon(choice), Component.text(label)],
              ),
          ],
        ),
      ]),
      if (_c.passkeysOffered) _passkeys(),
      if (_c.emailOffered) _emailSection(),
      _clients(),
      _backups(),
      // The demo has no account to sign out of or to delete (GH-147).
      if (component.demo == null) ...[
        _accountData(),
        form(
          action: '/auth/sign-out',
          method: FormMethod.post,
          attributes: {'data-test': 'sign-out-form'},
          events: {'submit': (_) => _nav.forget()},
          [
            button(
              type: ButtonType.submit,
              attributes: {'data-action': 'sign-out'},
              [Component.text('Sign out')],
            ),
          ],
        ),
      ],
    ],
  );

  String? get _count {
    if (_c.loadingPage || _c.loadFailed || _c.archived != null) return null;
    return switch (_c.destination) {
      Destination.links when _c.results != null =>
        _c.moreResults ? null : groupedNumber(_c.results!.length),
      Destination.links =>
        _c.pager.hasMore ? null : groupedNumber(_c.pager.length),
      Destination.sessions =>
        _c.sessions.current?.links.toString() ??
            (_c.sessions.rows.length == shownSessions
                ? null
                : groupedNumber(_c.sessions.rows.length)),
      Destination.settings => null,
    };
  }

  Component _shell() => div(
    classes: 'workspace',
    attributes: {'data-layout': _nav.layout},
    [
      a(
        href: '#heading',
        classes: 'skip',
        events: {
          'click': (event) {
            event.preventDefault();
            focusElement('heading', stay: false);
          },
        },
        [Component.text('Skip to content')],
      ),
      _top(),
      main_(
        id: 'content',
        attributes: {'aria-busy': '${_c.busy}'},
        [
          if (component.demo case final demo?) demo.banner,
          if (_c.sessions.current != null)
            navigationLink(
              _c,
              'all-sessions',
              '/#sessions',
              [icon('back'), Component.text('All sessions')],
              classes: 'breadcrumb',
              attributes: {'data-action': 'all-sessions'},
            ),
          div(classes: 'headline', [
            h1(
              id: 'heading',
              attributes: {
                'tabindex': '-1',
                if (_c.sessions.current != null) 'data-test': 'session-title',
              },
              [Component.text(_c.heading)],
            ),
            if (_count case final count?)
              span(classes: 'count', [Component.text(count)]),
          ]),
          p(
            classes: 'hidden',
            attributes: {
              'data-test': 'destination',
              'role': 'status',
              'aria-live': 'polite',
              'aria-atomic': 'true',
            },
            [Component.text(_c.loadingPage ? 'Loading…' : _c.heading)],
          ),
          if (_c.notice != null) _notice(),
          // A recovery code stays visible even when the next load fails.
          if (_c.shownRecoveryCode != null) _recoveryPanel(),
          if (_c.loadingPage)
            p(classes: 'help', [Component.text('Loading…')])
          else if (_c.loadFailed)
            _button('retry-page', 'Try again', _c.retryPage)
          else
            switch (_c.destination) {
              Destination.links => _c.archived == null ? _links() : _archive(),
              Destination.sessions => SessionsView(_c, linkItem: _linkItem),
              Destination.settings => _settings(),
            },
        ],
      ),
      if (_nav.narrow) _drawer(),
      _reader(),
    ],
  );
}
