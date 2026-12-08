import 'package:flutter/widgets.dart';

import '../data/collection_store.dart';

/// Saves the collection at once when the app leaves the screen, so a change
/// made a moment before the phone kills the app is not lost.
class FlushOnPause extends StatefulWidget {
  const FlushOnPause({super.key, required this.store, required this.child});

  final CollectionStore store;
  final Widget child;

  @override
  State<FlushOnPause> createState() => _FlushOnPauseState();
}

class _FlushOnPauseState extends State<FlushOnPause>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) widget.store.flush();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
