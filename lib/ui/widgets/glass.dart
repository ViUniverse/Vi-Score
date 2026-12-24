import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../style.dart';

ui.FragmentProgram? _program;

/// iOS 26 trở lên có sẵn Liquid Glass, nên dùng luôn của hệ thống.
final bool _hasSystemGlass = () {
  if (kIsWeb || !Platform.isIOS) return false;
  final version = RegExp(r'\d+').firstMatch(Platform.operatingSystemVersion);
  return int.parse(version?[0] ?? '0') >= 26;
}();

/// Nạp shader kính cho máy không có Liquid Glass của hệ thống. Máy không chạy
/// được shader thì kính chỉ làm mờ nền.
Future<void> loadGlass() async {
  if (_hasSystemGlass || !ui.ImageFilter.isShaderFilterSupported) return;
  try {
    _program = await ui.FragmentProgram.fromAsset('shaders/glass.frag');
  } on Exception catch (e) {
    debugPrint('Không nạp được shader kính: $e');
  }
}

/// Miếng Liquid Glass nổi trên nội dung. Chỉ dùng cho nút và thanh công cụ, và
/// không đặt kính trên kính. Nội dung dùng [cardFill].
class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.radius = 24, this.color})
    : _fill = _regularFill;

  /// Cho dòng chữ nổi ngay trên các con số to.
  const Glass.text({super.key, required this.child, this.radius = 26})
    : color = null,
      _fill = _textFill;

  /// Cho tấm trượt có nhiều chữ.
  const Glass.thick({super.key, required this.child, this.radius = 36})
    : color = null,
      _fill = _thickFill;

  // Kính của hệ thống tự chỉnh độ đục theo nền, các màu này chỉ cho kính tự vẽ.
  static const _regularFill = CupertinoDynamicColor.withBrightness(
    color: Color(0x99FFFFFF),
    darkColor: Color(0x66121214),
  );
  static const _textFill = CupertinoDynamicColor.withBrightness(
    color: Color(0xBFFFFFFF),
    darkColor: Color(0x99121214),
  );
  static const _thickFill = CupertinoDynamicColor.withBrightness(
    color: Color(0xD1F7F7FA),
    darkColor: Color(0xD11C1C1F),
  );

  final Widget child;
  final double radius;

  /// Nhuộm kính cho nút chính hoặc trạng thái đang bật.
  final Color? color;
  final Color _fill;

  @override
  Widget build(BuildContext context) {
    final tint = color == null ? null : context.resolve(color!);
    if (_hasSystemGlass) {
      return Stack(
        children: [
          Positioned.fill(
            child: _SystemGlass(
              radius: radius,
              color: tint,
              dark: CupertinoTheme.brightnessOf(context) == Brightness.dark,
            ),
          ),
          child,
        ],
      );
    }
    final route = ModalRoute.of(context);
    return CustomPaint(
      painter: _ShadowPainter(radius),
      foregroundPainter: _RimPainter(radius),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: _GlassFilter(
          radius: radius,
          view: View.of(context),
          backdrop: BackdropGroup.of(context)?.backdropKey,
          // Trang trượt đi thì kính đổi chỗ mà không tự vẽ lại.
          moves: Listenable.merge([
            route?.animation,
            route?.secondaryAnimation,
          ]),
          child: AnimatedContainer(
            duration: motion(context, const Duration(milliseconds: 320)),
            color: tint?.withValues(alpha: 0.88) ?? context.resolve(_fill),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _SystemGlass extends StatefulWidget {
  const _SystemGlass({
    required this.radius,
    required this.color,
    required this.dark,
  });

  final double radius;
  final Color? color;
  final bool dark;

  Map<String, Object?> get _values => {
    'radius': radius,
    'color': color?.toARGB32(),
    'dark': dark,
  };

  @override
  State<_SystemGlass> createState() => _SystemGlassState();
}

class _SystemGlassState extends State<_SystemGlass> {
  static const _type = 'vi_score/glass';

  MethodChannel? _channel;

  @override
  void didUpdateWidget(_SystemGlass old) {
    super.didUpdateWidget(old);
    if (mapEquals(old._values, widget._values)) return;
    unawaited(_channel?.invokeMethod<void>('update', widget._values));
  }

  @override
  Widget build(BuildContext context) => UiKitView(
    viewType: _type,
    creationParams: widget._values,
    creationParamsCodec: const StandardMessageCodec(),
    hitTestBehavior: PlatformViewHitTestBehavior.transparent,
    onPlatformViewCreated: (id) {
      final channel = _channel = MethodChannel('$_type/$id');
      unawaited(channel.invokeMethod<void>('update', widget._values));
    },
  );
}

class _GlassFilter extends SingleChildRenderObjectWidget {
  const _GlassFilter({
    required this.radius,
    required this.view,
    required this.moves,
    required this.backdrop,
    required super.child,
  });

  final double radius;
  final ui.FlutterView view;
  final Listenable moves;

  /// Các miếng kính trong cùng một [BackdropGroup] dùng chung một ảnh nền.
  final BackdropKey? backdrop;

  @override
  _RenderGlass createRenderObject(BuildContext context) =>
      _RenderGlass(radius, view, moves, backdrop);

  @override
  void updateRenderObject(BuildContext context, _RenderGlass object) => object
    ..radius = radius
    ..view = view
    ..moves = moves
    ..backdrop = backdrop;
}

class _RenderGlass extends RenderProxyBox {
  _RenderGlass(this._radius, this._view, this._moves, this._backdrop);

  /// Bề rộng phần mép cong, và khoảng hình bị kéo lệch ở sát mép.
  static const _edge = 14.0, _pull = 26.0;

  double _radius;
  set radius(double value) {
    if (value == _radius) return;
    _radius = value;
    markNeedsPaint();
  }

  ui.FlutterView _view;
  set view(ui.FlutterView value) {
    if (value == _view) return;
    _view = value;
    markNeedsPaint();
  }

  Listenable _moves;
  set moves(Listenable value) {
    if (attached) {
      _moves.removeListener(markNeedsPaint);
      value.addListener(markNeedsPaint);
    }
    _moves = value;
  }

  BackdropKey? _backdrop;
  set backdrop(BackdropKey? value) {
    if (value == _backdrop) return;
    _backdrop = value;
    markNeedsPaint();
  }

  final ui.FragmentShader? _shader = _program?.fragmentShader();

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _moves.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _moves.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  bool get alwaysNeedsCompositing => child != null;

  ui.ImageFilter _filter() {
    final shader = _shader;
    if (shader == null) return ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20);
    final ratio = _view.devicePixelRatio;
    final screen = _view.physicalSize;
    final toScreen = getTransformTo(null);
    final rect = MatrixUtils.transformRect(toScreen, Offset.zero & size);
    final scale = size.width == 0 ? 1.0 : rect.width / size.width;
    final values = [
      screen.width,
      screen.height,
      rect.left * ratio,
      rect.top * ratio,
      rect.width * ratio,
      rect.height * ratio,
      _radius.clamp(0, size.shortestSide / 2) * scale * ratio,
      _edge * scale * ratio,
      _pull * scale * ratio,
    ];
    // Hai số đầu là uSize do Flutter tự điền.
    for (final (i, value) in values.indexed) {
      shader.setFloat(i + 2, value);
    }
    return ui.ImageFilter.compose(
      outer: ui.ImageFilter.shader(shader),
      inner: ui.ImageFilter.blur(sigmaX: 4, sigmaY: 4),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    final layer = (this.layer as BackdropFilterLayer?) ?? BackdropFilterLayer();
    layer
      ..filter = _filter()
      ..backdropKey = _backdrop;
    this.layer = layer;
    context.pushLayer(layer, super.paint, offset);
  }
}

/// Bóng mềm chỉ nằm ngoài miếng kính, nếu không sẽ thấy nó xuyên qua kính.
class _ShadowPainter extends CustomPainter {
  const _ShadowPainter(this.radius);

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    canvas
      ..save()
      ..clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(shape.outerRect.inflate(60))
          ..addRRect(shape),
      )
      ..drawRRect(
        shape.shift(const Offset(0, 5)),
        Paint()
          ..color = const Color(0x24000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_ShadowPainter old) => old.radius != radius;
}

/// Ánh đèn mảnh trên mép kính, rõ nhất ở góc trên trái và dưới phải.
class _RimPainter extends CustomPainter {
  const _RimPainter(this.radius);

  static const _width = 0.8;

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(_width / 2);
    // Góc sáng theo hướng 45 độ thật, không kéo dài theo nút rộng.
    final reach = Offset(rect.shortestSide, rect.shortestSide) * 0.7;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius - _width / 2)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _width
        ..shader = ui.Gradient.linear(
          rect.center - reach,
          rect.center + reach,
          const [
            Color(0xE6FFFFFF),
            Color(0x26FFFFFF),
            Color(0x26FFFFFF),
            Color(0xB3FFFFFF),
          ],
          const [0, 0.4, 0.6, 1],
        ),
    );
  }

  @override
  bool shouldRepaint(_RimPainter old) => old.radius != radius;
}
