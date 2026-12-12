import 'package:curvepad/curvepad.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Exercises pointer and keyboard editing of curve points.
void main() {
  testWidgets('insert, type, remove and preserve the two fixed endpoints', (tester) async {
    ToneCurve curve = ToneCurve.identity;
    int commits = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, update) => CurveEditor(value: curve, onChanged: (value) => update(() => curve = value), onChangeEnd: () => commits++),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Add point'));
    await tester.pump();
    expect(curve.points.length, 3);
    await tester.enterText(find.byType(TextFormField).last, '201');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(curve.points[1].y, closeTo(201 / 255, 1e-8));
    await tester.enterText(find.byType(TextFormField).last, '201.0');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, '201'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove point'));
    await tester.pump();
    expect(curve, ToneCurve.identity);
    expect(commits, 3);
  });
  testWidgets('click and drag adds one point and commits one change', (tester) async {
    ToneCurve curve = ToneCurve.identity;
    int edits = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, update) => CurveEditor(showTonalAxes: false, value: curve, onChanged: (value) => update(() => curve = value), onChangeEnd: () => edits++),
          ),
        ),
      ),
    );
    final Rect graph = tester.getRect(find.byType(AspectRatio).first);
    final TestGesture drag = await tester.startGesture(graph.center);
    await tester.pump();
    await drag.moveTo(graph.topLeft + Offset(graph.width * 0.4, graph.height * 0.3));
    await tester.pump();
    await drag.up();
    expect(curve.points[1].x, closeTo(0.4, 1e-6));
    expect(curve.points[1].y, closeTo(0.7, 1e-6));
    expect(edits, 1);
    await tester.pump();
    await tester.tapAt(graph.topLeft + Offset(graph.width * 0.4, graph.height * 0.3));
    await tester.pump();
    expect(curve.points.length, 3);
    expect(edits, 1);
  });
  testWidgets('a point added and dragged before the next frame keeps both endpoints', (tester) async {
    ToneCurve curve = ToneCurve.identity;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, update) => CurveEditor(showTonalAxes: false, value: curve, onChanged: (value) => update(() => curve = value)),
          ),
        ),
      ),
    );
    final Rect graph = tester.getRect(find.byType(AspectRatio).first);
    final TestGesture drag = await tester.startGesture(graph.topLeft + Offset(graph.width * 0.5, graph.height * 0.8));
    await drag.moveBy(const Offset(0, -20));
    await tester.pump();
    await drag.up();
    expect(curve.points.length, 3);
    expect(curve.points.first, const ToneCurvePoint(0, 0));
    expect(curve.points.last, const ToneCurvePoint(1, 1));
    expect(curve.points[1].x, closeTo(0.5, 1e-6));
  });
}
