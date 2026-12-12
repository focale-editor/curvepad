import 'package:curvepad_example/main.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('renders the CurvePad controls in desktop and compact windows', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final double width in [1024, 360]) {
      await tester.binding.setSurfaceSize(Size(width, 740));
      await tester.pumpWidget(const DemoApp());
      await tester.pump();
      expect(find.text('Tone curve'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
