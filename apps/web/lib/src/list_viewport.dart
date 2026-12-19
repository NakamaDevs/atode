/// The place of the link list in the browser window (GH-108). The browser
/// gives it in browser_viewport.dart, so the view has no DOM call.
abstract interface class ListViewport {
  /// Runs [onMove] at most one time each frame, after a scroll or a new
  /// window size.
  void listen(void Function() onMove);

  /// The pixels of the list above the top of the window, the height of the
  /// window, and the height of a row. Null while no list shows.
  ({double top, double height, double row})? measure();

  /// Scrolls the page by [pixels].
  void scrollBy(double pixels);

  /// Runs [body] after the next frame.
  void afterFrame(void Function() body);

  /// The value that this tab keeps for a reload, or null.
  String? stored();
  void store(String? value);
}
