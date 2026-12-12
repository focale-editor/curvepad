import 'package:curvepad/curvepad.dart';
import 'package:material_ui/material_ui.dart';

/// Starts the standalone CurvePad playground.
void main() => runApp(const DemoApp());

/// Demonstrates a host application with an independent layout and theme.
class DemoApp extends StatelessWidget {
  /// Creates the sample application.
  const DemoApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'CurvePad',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff315995)),
      scaffoldBackgroundColor: const Color(0xffebeff6),
    ),
    home: const Scaffold(body: SafeArea(child: _Demo())),
  );
}

/// Holds the editable example data.
class _Demo extends StatefulWidget {
  /// Creates the interactive example.
  const _Demo();

  @override
  State<_Demo> createState() => _DemoState();
}

/// Rebuilds the example on each user edit.
class _DemoState extends State<_Demo> {
  /// Initial S curve.
  ToneCurve _curve = ToneCurve(const [ToneCurvePoint(0, 0), ToneCurvePoint(0.28, 0.17), ToneCurvePoint(0.72, 0.83), ToneCurvePoint(1, 1)]);

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          child: Padding(
            padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 500 ? 14 : 28),
            child: Column(
              mainAxisSize: .min,
              crossAxisAlignment: .stretch,
              children: [
                const Text(
                  'CurvePad',
                  style: TextStyle(color: Color(0xff335ca1), fontWeight: .w700, letterSpacing: 1.2),
                ),
                const SizedBox(height: 8),
                Text('Tone curve', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: .w700)),
                const SizedBox(height: 6),
                const Text('Click the graph to add a point. Drag to reshape the curve or type exact input and output levels.', style: TextStyle(color: Color(0xff475675), height: 1.5)),
                const SizedBox(height: 22),
                Column(
                  children: [
                    CurveEditor(value: _curve, maximumGraphSize: 300, onChanged: (value) => setState(() => _curve = value)),
                    const SizedBox(height: 12),
                    Wrap(
                      alignment: .spaceBetween,
                      crossAxisAlignment: .center,
                      spacing: 8,
                      children: [
                        Text('${_curve.points.length} points'),
                        TextButton(onPressed: () => setState(() => _curve = ToneCurve.identity), child: const Text('Reset curve')),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
