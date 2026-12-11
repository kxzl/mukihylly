// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/capture_diagnostics.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/widgets/diagnostics_panel.dart';

Widget host(CaptureDiagnostics? d) => MaterialApp(
  theme: AppTheme.light,
  home: Scaffold(body: DiagnosticsPanel(diagnostics: d)),
);

final Finder panel = find.byKey(const ValueKey('diagnostics-panel'));

void main() {
  testWidgets('draws nothing without diagnostics', (tester) async {
    await tester.pumpWidget(host(null));

    expect(panel, findsNothing);
  });

  testWidgets('draws nothing while there is nothing to show', (tester) async {
    await tester.pumpWidget(host(CaptureDiagnostics()));

    expect(panel, findsNothing);
  });

  testWidgets('shows the values and events, and follows changes', (
    tester,
  ) async {
    final d = CaptureDiagnostics(now: () => DateTime(2026, 12, 11, 8, 0, 1));
    await tester.pumpWidget(host(d));

    d.set('camera', 'id 0, back');
    d.event('app paused');
    await tester.pump();

    expect(panel, findsOneWidget);
    expect(find.textContaining('camera: id 0, back'), findsOneWidget);
    expect(find.textContaining('08:00:01 app paused'), findsOneWidget);

    d.set('camera error', 'CameraAccessDenied: no');
    await tester.pump();

    expect(
      find.textContaining('camera error: CameraAccessDenied'),
      findsOneWidget,
    );
  });

  testWidgets('does not take touches', (tester) async {
    final d = CaptureDiagnostics()..set('a', 'b');
    await tester.pumpWidget(host(d));

    // The Material app puts its own IgnorePointer above every widget, so only
    // the panel's own subtree counts.
    expect(
      find.descendant(
        of: find.byType(DiagnosticsPanel),
        matching: find.byType(IgnorePointer),
      ),
      findsOneWidget,
    );
  });
}
