import 'package:curvepad/src/tone_curve.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// One control point shown by [PointCurveEditor], in normalized 0..1 coordinates.
typedef PointCurveHandle = ({double x, double y, bool corner});

/// Localizable labels for graph and coordinate commands.
@immutable
class CurveLabels {
  /// Name of the point selector.
  final String point;

  /// Accessible insert action.
  final String add;

  /// Accessible delete action.
  final String remove;

  /// Horizontal input axis.
  final String input;

  /// Vertical output axis.
  final String output;

  /// Creates editor strings.
  const CurveLabels({
    this.point = 'Point',
    this.add = 'Add point',
    this.remove = 'Remove point',
    this.input = 'Input',
    this.output = 'Output',
  });
}

/// Edits a normalized tone curve, keeping its endpoints anchored.
class CurveEditor extends StatefulWidget {
  /// Currently displayed curve.
  final ToneCurve value;

  /// Receives each edit. Rebuild the editor with this new curve.
  final ValueChanged<ToneCurve> onChanged;

  /// Marks a single undo boundary after a drag or coordinate edit.
  final VoidCallback? onChangeEnd;

  /// Localized control names.
  final CurveLabels labels;

  /// Largest width of the curve and its axes.
  final double maximumGraphSize;

  /// Optional curve stroke override.
  final Color? accentColor;

  /// Whether to include grayscale strips along the axes.
  final bool showTonalAxes;

  /// Binds the graph to an immutable curve owned by the caller.
  const CurveEditor({
    super.key,
    required this.value,
    required this.onChanged,
    this.onChangeEnd,
    this.labels = const CurveLabels(),
    this.maximumGraphSize = 320,
    this.accentColor,
    this.showTonalAxes = true,
  });

  @override
  State<CurveEditor> createState() => _CurveEditorState();
}

/// Applies consecutive pointer events to the latest curve, even between frames.
class _CurveEditorState extends State<CurveEditor> {
  /// Latest curve, including edits reported since the last rebuild.
  late ToneCurve _live = widget.value;

  @override
  void didUpdateWidget(CurveEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    _live = widget.value;
  }

  @override
  Widget build(BuildContext context) => PointCurveEditor(
    points: [for (final ToneCurvePoint point in _live.points) (x: point.x, y: point.y, corner: false)],
    evaluate: _live.compile(),
    labels: widget.labels,
    showTonalAxes: widget.showTonalAxes,
    maximumGraphSize: widget.maximumGraphSize,
    accentColor: widget.accentColor,
    onAdd: _add,
    onMove: (index, x, y, {required mergeable}) => _publish(_live.withMovedPoint(index, ToneCurvePoint(x, y))),
    onRemove: (index) => _publish(_live.withoutPointAt(index)),
    onChangeEnd: widget.onChangeEnd,
  );

  /// Inserts a point unless another one already occupies its input.
  int? _add(double x, double y) {
    if (_live.points.any((point) => (point.x - x).abs() < 0.0001)) {
      return null;
    }
    final ToneCurve updated = _live.withPoint(ToneCurvePoint(x, y));
    _publish(updated);
    return updated.points.indexWhere((point) => point.x == x);
  }

  /// Records [curve] as the latest value before notifying the owner.
  void _publish(ToneCurve curve) {
    _live = curve;
    widget.onChanged(curve);
  }
}

/// A square graph editing a curve through its control points.
///
/// The owner keeps the curve model and applies each edit; this widget only
/// turns gestures and numeric fields into those edits. Clicking empty space
/// adds a point and drags it; right-clicking a point removes it; endpoints
/// keep their input. The y axis is flipped so that "up" means more.
class PointCurveEditor extends StatefulWidget {
  /// Control points sorted by x, endpoints included.
  final List<PointCurveHandle> points;

  /// Evaluates the curve at a normalized input.
  final double Function(double x) evaluate;

  /// Adds a point at the supplied coordinates and returns its new index.
  final int? Function(double x, double y) onAdd;

  /// Moves a point by index. The `mergeable` flag marks continuous edits.
  final void Function(int index, double x, double y, {required bool mergeable}) onMove;

  /// Removes an interior point by index.
  final ValueChanged<int> onRemove;

  /// Called after a drag, coordinate edit, or point addition or removal settles.
  final VoidCallback? onChangeEnd;

  /// Smallest input gap that still leaves room for a new point.
  final double minimumGap;

  /// Whether another point may be added at all.
  final bool canGrow;

  /// Colour used for the curve and its selected point.
  final Color? accentColor;

  /// Largest width and height of the square graph.
  final double maximumGraphSize;

  /// Whether black-to-white scales label both axes.
  final bool showTonalAxes;

  /// Whether the identity diagonal is drawn as a reference.
  final bool showDiagonal;

  /// Key of the painted graph, which tests and layouts can locate.
  final Key? graphKey;

  /// Extra controls for the selected point, shown below the coordinates.
  final Widget Function(int selectedIndex)? pointControls;

  /// Localized control labels.
  final CurveLabels labels;

  /// Creates a point curve editor.
  ///
  /// Callbacks may be invoked several times before the next rebuild, so
  /// [onAdd], [onMove] and [onRemove] should apply edits to the owner's latest
  /// model rather than to a value captured by an earlier build.
  const PointCurveEditor({
    super.key,
    required this.points,
    required this.evaluate,
    required this.onAdd,
    required this.onMove,
    required this.onRemove,
    this.onChangeEnd,
    this.minimumGap = 2e-4,
    this.canGrow = true,
    this.accentColor,
    this.maximumGraphSize = 360,
    this.showTonalAxes = true,
    this.showDiagonal = true,
    this.graphKey,
    this.pointControls,
    this.labels = const CurveLabels(),
  }) : assert(points.length >= 2, 'The curve requires two endpoints.');

  @override
  State<PointCurveEditor> createState() => _PointCurveEditorState();
}

/// Tracks the selected, hovered, and dragged points.
class _PointCurveEditorState extends State<PointCurveEditor> {
  /// How close a click must be to a point to grab it, in logical pixels.
  static const double _grabRadius = 12;

  /// Locates the graph independently from the fields below it.
  final GlobalKey _listenerKey = GlobalKey();

  /// Index of the point being dragged.
  int? _draggedIndex;

  /// Whether the current drag added or moved a point, so its end is an edit.
  bool _dragChanged = false;

  /// Index of the point under the pointer.
  int? _hoveredIndex;

  /// Point whose coordinates are exposed in the keyboard fields.
  int _selectedIndex = 0;

  @override
  void didUpdateWidget(PointCurveEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_draggedIndex != null && _draggedIndex! >= widget.points.length) {
      _draggedIndex = null;
    }
    if (_hoveredIndex != null && _hoveredIndex! >= widget.points.length) {
      _hoveredIndex = null;
    }
    if (_selectedIndex >= widget.points.length) {
      _selectedIndex = widget.points.length - 1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final CurveLabels labels = widget.labels;
    final List<PointCurveHandle> points = widget.points;
    final PointCurveHandle selected = points[_selectedIndex];
    final bool interior = _selectedIndex > 0 && _selectedIndex < points.length - 1;
    final Widget graph = MouseRegion(
      cursor: _hoveredIndex == null ? SystemMouseCursors.precise : SystemMouseCursors.grab,
      onHover: (event) => _updateHover(event.localPosition),
      onExit: (_) => setState(() => _hoveredIndex = null),
      child: Listener(
        key: _listenerKey,
        onPointerDown: _onPointerDown,
        onPointerMove: _onPointerMove,
        onPointerUp: (_) => _endDrag(),
        onPointerCancel: (_) => _endDrag(),
        child: CustomPaint(
          key: widget.graphKey,
          painter: _PointCurvePainter(
            points: points,
            evaluate: widget.evaluate,
            showDiagonal: widget.showDiagonal,
            grid: colors.outlineVariant,
            line: widget.accentColor ?? colors.primary,
            point: colors.surface,
            background: colors.surfaceContainerLow,
            selectedIndex: _selectedIndex,
            hoveredIndex: _draggedIndex ?? _hoveredIndex,
          ),
        ),
      ),
    );

    return Column(
      mainAxisSize: .min,
      crossAxisAlignment: .stretch,
      children: [
        Align(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: widget.maximumGraphSize),
            child: widget.showTonalAxes ? _TonalAxes(child: graph) : AspectRatio(aspectRatio: 1, child: graph),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: DropdownButton<int>(
                value: _selectedIndex,
                isExpanded: true,
                items: [
                  for (int index = 0; index < points.length; index++)
                    DropdownMenuItem(
                      value: index,
                      child: Text('${labels.point} ${index + 1}   ·   ${(points[index].x * 255).round()} → ${(points[index].y * 255).round()}', overflow: .ellipsis),
                    ),
                ],
                onChanged: (index) {
                  if (index != null) {
                    setState(() => _selectedIndex = index);
                  }
                },
              ),
            ),
            IconButton(tooltip: labels.add, onPressed: _canAddPoint ? _addPoint : null, icon: const Icon(Icons.add)),
            IconButton(tooltip: labels.remove, onPressed: interior ? () => _removePoint(_selectedIndex) : null, icon: const Icon(Icons.remove)),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _Coordinate(label: labels.input, value: selected.x, enabled: interior, onCommit: (value) => _commit(value, selected.y)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _Coordinate(label: labels.output, value: selected.y, onCommit: (value) => _commit(selected.x, value)),
            ),
          ],
        ),
        ?widget.pointControls?.call(_selectedIndex),
      ],
    );
  }

  /// Segment following the selected point, or preceding the last endpoint.
  int get _insertionIndex => _selectedIndex.clamp(0, widget.points.length - 2);

  /// Whether a distinct point fits between the selected point and the next one.
  bool get _canAddPoint => widget.canGrow && widget.points[_insertionIndex + 1].x - widget.points[_insertionIndex].x > widget.minimumGap;

  /// Size of the graph, once laid out.
  Size? get _size {
    final RenderObject? box = _listenerKey.currentContext?.findRenderObject();
    return box is RenderBox && box.hasSize ? box.size : null;
  }

  /// Applies exact coordinate edits without accumulating pointer deltas.
  ///
  /// Typing the current coordinates again reports nothing, so the owner does
  /// not record an empty undo step.
  void _commit(double x, double y) {
    final PointCurveHandle point = widget.points[_selectedIndex];
    if (point.x == x && point.y == y) {
      return;
    }
    widget.onMove(_selectedIndex, x, y, mergeable: false);
    widget.onChangeEnd?.call();
  }

  /// Selects or adds the point under the pointer, or removes it on a secondary click.
  void _onPointerDown(PointerDownEvent event) {
    final Size? size = _size;
    if (size == null) {
      return;
    }
    final int? index = _pointNear(event.localPosition, size);
    // Right-clicking a point removes it, the fastest way to undo a misplaced
    // click without leaving the graph.
    if (event.buttons & kSecondaryMouseButton != 0) {
      if (index != null) {
        _removePoint(index);
      }
      return;
    }
    if (event.buttons & kPrimaryMouseButton == 0) {
      return;
    }
    if (index != null) {
      _dragChanged = false;
      setState(() {
        _draggedIndex = index;
        _selectedIndex = index;
      });
      return;
    }
    // Placing a point is one gesture: it is added and immediately dragged.
    final ({double x, double y}) position = _toCurve(event.localPosition, size);
    final int? newIndex = widget.canGrow ? widget.onAdd(position.x, position.y) : null;
    _dragChanged = newIndex != null;
    setState(() {
      _draggedIndex = newIndex;
      if (newIndex != null) {
        _selectedIndex = newIndex;
      }
    });
  }

  /// Moves the dragged point.
  void _onPointerMove(PointerMoveEvent event) {
    final int? index = _draggedIndex;
    final Size? size = _size;
    if (index == null || size == null) {
      return;
    }
    final ({double x, double y}) position = _toCurve(event.localPosition, size);
    _dragChanged = true;
    widget.onMove(index, position.x, position.y, mergeable: true);
  }

  /// Ends the current drag and settles its history entry.
  ///
  /// A click that only selects a point reports no edit.
  void _endDrag() {
    if (_draggedIndex == null) {
      return;
    }
    setState(() => _draggedIndex = null);
    if (_dragChanged) {
      _dragChanged = false;
      widget.onChangeEnd?.call();
    }
  }

  /// Adds a point on the curve, midway through the selected segment.
  void _addPoint() {
    if (!_canAddPoint) {
      return;
    }
    final int index = _insertionIndex;
    final double x = (widget.points[index].x + widget.points[index + 1].x) / 2;
    final int? added = widget.onAdd(x, widget.evaluate(x));
    if (added == null) {
      return;
    }
    setState(() {
      _selectedIndex = added;
      _hoveredIndex = null;
      _draggedIndex = null;
    });
    widget.onChangeEnd?.call();
  }

  /// Removes an interior point while keeping both endpoints and a valid selection.
  void _removePoint(int index) {
    if (index <= 0 || index >= widget.points.length - 1) {
      return;
    }
    setState(() {
      if (_selectedIndex >= index) {
        _selectedIndex--;
      }
      _hoveredIndex = null;
      _draggedIndex = null;
    });
    widget.onRemove(index);
    widget.onChangeEnd?.call();
  }

  /// Updates the hovered point.
  void _updateHover(Offset localPosition) {
    final Size? size = _size;
    if (size == null || _draggedIndex != null) {
      return;
    }
    final int? index = _pointNear(localPosition, size);
    if (index != _hoveredIndex) {
      setState(() => _hoveredIndex = index);
    }
  }

  /// The index of the control point within [_grabRadius] of [localPosition].
  int? _pointNear(Offset localPosition, Size size) {
    for (int index = 0; index < widget.points.length; index++) {
      if ((_toWidget(widget.points[index], size) - localPosition).distance <= _grabRadius) {
        return index;
      }
    }
    return null;
  }

  /// Converts a widget position to normalized curve coordinates.
  static ({double x, double y}) _toCurve(Offset localPosition, Size size) => (x: (localPosition.dx / size.width).clamp(0.0, 1.0), y: (1 - localPosition.dy / size.height).clamp(0.0, 1.0));

  /// Converts a control point to widget coordinates.
  static Offset _toWidget(PointCurveHandle point, Size size) => Offset(point.x * size.width, (1 - point.y) * size.height);
}

/// Accepts coordinates in the familiar 0 to 255 range.
class _Coordinate extends StatefulWidget {
  /// Axis name.
  final String label;

  /// Normalized coordinate.
  final double value;

  /// Whether this point can move on this axis.
  final bool enabled;

  /// Receives the normalized value.
  final ValueChanged<double> onCommit;

  /// Builds a bounded coordinate field.
  const _Coordinate({
    required this.label,
    required this.value,
    required this.onCommit,
    this.enabled = true,
  });

  @override
  State<_Coordinate> createState() => _CoordinateState();
}

/// Commits a typed level on Enter or when the field loses focus.
class _CoordinateState extends State<_Coordinate> {
  /// Text being edited.
  late final TextEditingController _controller = TextEditingController(text: _format(widget.value));

  /// Detects focus loss to commit the typed level.
  final FocusNode _focusNode = FocusNode();

  /// Text already reported, so Enter followed by focus loss commits once.
  late String _committedText = _controller.text;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(_Coordinate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _controller.text = _committedText = _format(widget.value);
    }
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: _controller,
    focusNode: _focusNode,
    enabled: widget.enabled,
    keyboardType: TextInputType.number,
    decoration: InputDecoration(labelText: widget.label, border: const OutlineInputBorder(), isDense: true),
    onFieldSubmitted: (_) => _submit(),
    autovalidateMode: .onUserInteraction,
    validator: (text) {
      final double? number = _parse(text ?? '');
      return number == null || number < 0 || number > 255 ? '0 – 255' : null;
    },
  );

  /// Commits a pending edit when the field loses focus.
  void _onFocusChanged() {
    if (!_focusNode.hasFocus) {
      _submit();
    }
  }

  /// Reports the typed level once, or restores the displayed value.
  void _submit() {
    if (_controller.text == _committedText) {
      return;
    }
    final double? number = _parse(_controller.text);
    if (number == null) {
      _controller.text = _committedText;
      return;
    }
    final String text = _committedText = _controller.text;
    widget.onCommit(number.clamp(0, 255) / 255);
    // An unchanged or clamped value does not rebuild the field; show the
    // model's own text once the owner has had a frame to respond.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted && _controller.text == text) {
          _controller.text = _committedText = _format(widget.value);
        }
      })
      ..ensureVisualUpdate();
  }

  /// Formats a normalized coordinate as an integer level.
  static String _format(double value) => (value * 255).round().toString();

  /// Reads a finite level with either decimal separator.
  static double? _parse(String text) {
    final double? number = double.tryParse(text.trim().replaceAll(',', '.'));
    return number != null && number.isFinite ? number : null;
  }
}

/// Places tonal scales outside the graph so pointer coordinates stay unchanged.
final class _TonalAxes extends StatelessWidget {
  /// Interactive square graph, excluding its decorative scales.
  final Widget child;

  /// Creates scales around an existing graph.
  const _TonalAxes({required this.child});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final double axisWidth = MediaQuery.textScalerOf(context).scale(28) + 10;
      final double graphSize = (constraints.maxWidth - axisWidth).clamp(1, double.infinity);
      return Column(
        mainAxisSize: .min,
        children: [
          SizedBox(
            height: graphSize,
            child: Row(
              crossAxisAlignment: .stretch,
              children: [
                SizedBox(width: axisWidth, child: const _TonalAxis(vertical: true)),
                Expanded(child: child),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.only(left: axisWidth, top: 4),
            child: const _TonalAxis(vertical: false),
          ),
        ],
      );
    },
  );
}

/// Labels the dark, middle and light tones without competing with the curve.
final class _TonalAxis extends StatelessWidget {
  /// Whether values increase upwards rather than to the right.
  final bool vertical;

  /// Creates a decorative input or output scale.
  const _TonalAxis({required this.vertical});

  @override
  Widget build(BuildContext context) {
    final TextStyle style = TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant);
    final Widget ramp = DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        gradient: LinearGradient(
          begin: vertical ? Alignment.bottomCenter : Alignment.centerLeft,
          end: vertical ? Alignment.topCenter : Alignment.centerRight,
          colors: const [Color(0xFF000000), Color(0xFFFFFFFF)],
        ),
      ),
    );
    return ExcludeSemantics(
      child: vertical
          ? Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisAlignment: .spaceBetween,
                      crossAxisAlignment: .end,
                      children: [
                        for (final String label in ['255', '128', '0']) Text(label, style: style),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  SizedBox(width: 6, height: double.infinity, child: ramp),
                ],
              ),
            )
          : Column(
              children: [
                SizedBox(height: 6, width: double.infinity, child: ramp),
                const SizedBox(height: 2),
                Row(
                  mainAxisAlignment: .spaceBetween,
                  children: [
                    for (final String label in ['0', '128', '255']) Text(label, style: style),
                  ],
                ),
              ],
            ),
    );
  }
}

/// Paints the curve, its grid, and its control points.
class _PointCurvePainter extends CustomPainter {
  /// Number of segments used to draw the curve.
  static const int _samples = 128;

  /// Control points; corners are drawn as squares and smooth points as circles.
  final List<PointCurveHandle> points;

  /// Evaluates the curve at a normalized input.
  final double Function(double x) evaluate;

  /// Whether the identity diagonal is drawn.
  final bool showDiagonal;

  /// Colour of the grid lines.
  final Color grid;

  /// Colour of the curve.
  final Color line;

  /// Fill colour of unselected points.
  final Color point;

  /// Colour behind the grid.
  final Color background;

  /// Point edited by the coordinate fields, kept independently of hover.
  final int selectedIndex;

  /// Point under the pointer or being dragged.
  final int? hoveredIndex;

  /// Creates a curve painter.
  const _PointCurvePainter({
    required this.points,
    required this.evaluate,
    required this.showDiagonal,
    required this.grid,
    required this.line,
    required this.point,
    required this.background,
    required this.selectedIndex,
    this.hoveredIndex,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = background);
    final Paint gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (int step = 1; step < 4; step++) {
      final double x = size.width * step / 4;
      final double y = size.height * step / 4;
      canvas
        ..drawLine(Offset(x, 0), Offset(x, size.height), gridPaint)
        ..drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    if (showDiagonal) {
      // The diagonal is the identity, so any deviation is immediately readable.
      canvas.drawLine(Offset(0, size.height), Offset(size.width, 0), gridPaint);
    }
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = grid,
    );
    final Path path = Path();
    for (int sample = 0; sample <= _samples; sample++) {
      final double x = sample / _samples;
      final Offset offset = Offset(x * size.width, (1 - evaluate(x)) * size.height);
      if (sample == 0) {
        path.moveTo(offset.dx, offset.dy);
      } else {
        path.lineTo(offset.dx, offset.dy);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = line,
    );
    for (int index = 0; index < points.length; index++) {
      final Offset centre = _PointCurveEditorState._toWidget(points[index], size);
      final bool selected = index == selectedIndex;
      final double radius = selected
          ? 5
          : index == hoveredIndex
          ? 4.5
          : 3.5;
      final Paint fill = Paint()..color = selected ? line : point;
      final Paint outline = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = line;
      if (points[index].corner) {
        final Rect square = Rect.fromCircle(center: centre, radius: radius);
        canvas
          ..drawRect(square, fill)
          ..drawRect(square, outline);
      } else {
        canvas
          ..drawCircle(centre, radius, fill)
          ..drawCircle(centre, radius, outline);
      }
    }
  }

  @override
  bool shouldRepaint(_PointCurvePainter old) =>
      points != old.points ||
      evaluate != old.evaluate ||
      showDiagonal != old.showDiagonal ||
      grid != old.grid ||
      line != old.line ||
      point != old.point ||
      background != old.background ||
      selectedIndex != old.selectedIndex ||
      hoveredIndex != old.hoveredIndex;
}
