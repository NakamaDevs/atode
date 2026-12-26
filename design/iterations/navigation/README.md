# Navigation iteration

- Date: 2026-12-26.
- Choice: the owner chose the Jaspr preview. It has top tabs or a left sidebar on a wide screen, and a menu on a phone.
- Issues: [#133](https://github.com/NakamaDevs/atode/issues/133) has the decision. [#143](https://github.com/NakamaDevs/atode/issues/143) saves the files.
- Spec: [Prototype iterations and the saved iteration](../../../docs/specs/gh-133-global-navigation.md#prototype-iterations-and-the-saved-iteration).

[surface.json](surface.json) is the list of A2UI messages. It gives the destinations, their labels, their order and
their event names. It does not contain the selected state or the layout. The contract tests check that an app selects
only the current destination. The screenshots show the layouts.

No app reads these files at runtime. See [how a new iteration replaces this one](../../README.md#replace-a-saved-iteration).

## Screenshots

The wide views are 1024 × 660. The phone views are 390 × 844. All content is synthetic.
The dark bar at the bottom belongs to the preview tool. It is not part of the iteration.

| View | Light | Dark |
| --- | --- | --- |
| Top tabs | ![Top tabs in light](screenshots/wide-tabs-light.png) | ![Top tabs in dark](screenshots/wide-tabs-dark.png) |
| Left sidebar | ![Left sidebar in light](screenshots/wide-sidebar-light.png) | ![Left sidebar in dark](screenshots/wide-sidebar-dark.png) |
| Phone | ![Phone in light](screenshots/phone-links-light.png) | ![Phone in dark](screenshots/phone-links-dark.png) |
| Phone menu | ![Phone menu in light](screenshots/phone-menu-light.png) | ![Phone menu in dark](screenshots/phone-menu-dark.png) |
