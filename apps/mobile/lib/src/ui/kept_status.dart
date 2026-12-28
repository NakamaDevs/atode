import 'package:flutter/widgets.dart';

import '../mobile_controller.dart';

/// Keeps the message of the last share when Android makes the activity
/// again (GH169-AC3).
///
/// Each activity has its own Flutter engine, so the memory of the
/// controller goes away. The restoration data goes to the saved state of
/// the activity after each frame.
class KeptStatus extends StatefulWidget {
  const KeptStatus({super.key, required this.controller, required this.child});

  final MobileController controller;
  final Widget child;

  @override
  State<KeptStatus> createState() => _KeptStatusState();
}

class _KeptStatusState extends State<KeptStatus> with RestorationMixin {
  final _status = RestorableStringN(null);
  final _at = RestorableDateTimeN(null);

  @override
  String get restorationId => 'status';

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_keep);
  }

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(_status, 'message');
    registerForRestoration(_at, 'at');
    // A share that is newer than the saved state has the newer message.
    if (widget.controller.status == null) {
      widget.controller.restoreStatus(_status.value, _at.value);
    }
    _keep();
  }

  void _keep() {
    _status.value = widget.controller.status;
    _at.value = widget.controller.statusAt;
  }

  @override
  void dispose() {
    widget.controller.removeListener(_keep);
    _status.dispose();
    _at.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
