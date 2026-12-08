import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/strings.dart';

import 'helpers/fake_catalog.dart';

void main() {
  testWidgets('shows the app name in the app bar and no error', (tester) async {
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: fakeCollection(),
      ),
    );

    expect(find.text(Strings.appName), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
