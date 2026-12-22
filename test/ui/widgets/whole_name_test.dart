// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/ui/widgets/whole_name.dart';

void main() {
  testWidgets('breaks at the joint it is given, and speaks the whole name', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    Widget at(List<String> joints) => Directionality(
      textDirection: TextDirection.ltr,
      // The test font is as wide as it is tall: ten letters fit.
      child: Center(
        child: SizedBox(
          width: 100,
          child: WholeName(
            'Satamakalatori',
            joints: joints,
            style: const TextStyle(fontSize: 10),
          ),
        ),
      ),
    );

    await tester.pumpWidget(at(const ['Satama|kalatori']));
    expect(find.text('Satama-\nkalatori'), findsOneWidget);
    expect(find.bySemanticsLabel('Satamakalatori'), findsOneWidget);

    // New joints for the same name are not answered from before.
    await tester.pumpWidget(at(const ['Satamaka|latori']));
    expect(find.text('Satamaka-\nlatori'), findsOneWidget);
    handle.dispose();
  });
}
