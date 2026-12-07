import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';

void main() {
  testWidgets('shows the app name in the app bar and no error', (tester) async {
    await tester.pumpWidget(const MukihyllyApp());

    expect(find.text(appName), findsOneWidget);
    expect(find.text('Mukihylly'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
