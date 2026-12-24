import 'dart:math' as math;

import 'package:flutter/cupertino.dart';

/// Màu của nút chính. Biểu tượng trên kính dùng màu chữ, không dùng màu này.
const accent = CupertinoDynamicColor.withBrightness(
  color: Color(0xFF0071D6),
  darkColor: Color(0xFF4DB2FF),
);
const accentGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF2B95F5), Color(0xFF005FD0)],
);

/// Màu nhuộm kính của nút chính và lúc đang nghe. Chữ trên đó luôn trắng.
const accentGlass = Color(0xFF0071E3);
const listeningGlass = Color(0xFFE0245E);

const gain = CupertinoDynamicColor.withBrightness(
  color: Color(0xFF1A7F37),
  darkColor: Color(0xFF30D158),
);
const loss = CupertinoDynamicColor.withBrightness(
  color: Color(0xFFD70015),
  darkColor: Color(0xFFFF6961),
);

/// Màu riêng của một người chơi. Chữ trắng luôn nằm phía [deep].
class PlayerColor {
  const PlayerColor(this.deep, this.bright);

  final Color deep;
  final Color bright;

  LinearGradient get gradient => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [deep, bright],
  );
}

const _playerColors = [
  PlayerColor(Color(0xFF0B4FD8), Color(0xFF29A3FF)),
  PlayerColor(Color(0xFFC93A0A), Color(0xFFFF9838)),
  PlayerColor(Color(0xFF6A25D9), Color(0xFFC06BFF)),
  PlayerColor(Color(0xFF08753B), Color(0xFF35C978)),
  PlayerColor(Color(0xFFC01757), Color(0xFFFF6FA8)),
  PlayerColor(Color(0xFF096A80), Color(0xFF2CC5DB)),
  PlayerColor(Color(0xFF985400), Color(0xFFF2B01E)),
  PlayerColor(Color(0xFF3A3DC4), Color(0xFF868CFF)),
];

PlayerColor playerColor(int index) =>
    _playerColors[index % _playerColors.length];

/// Nảy nhẹ quá đích rồi về, như lò xo tắt dần nhanh.
const Curve spring = _SpringCurve();

class _SpringCurve extends Curve {
  const _SpringCurve();

  static const _decay = 6.5, _frequency = 8.0;

  @override
  double transformInternal(double t) =>
      1 -
      math.exp(-_decay * t) *
          (math.cos(_frequency * t) +
              _decay / _frequency * math.sin(_frequency * t));
}

const quick = Duration(milliseconds: 220);
const springy = Duration(milliseconds: 520);

/// Thời lượng chuyển động, bằng 0 nếu người dùng tắt hiệu ứng trong máy.
Duration motion(BuildContext context, Duration duration) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;

extension AppStyle on BuildContext {
  Color resolve(Color color) => CupertinoDynamicColor.resolve(color, this);

  TextStyle get body => CupertinoTheme.of(
    this,
  ).textTheme.textStyle.copyWith(fontSize: 17, letterSpacing: -0.2);

  TextStyle get headline => body.copyWith(fontWeight: FontWeight.w600);

  TextStyle get title => body.copyWith(
    fontSize: 34,
    height: 1.12,
    letterSpacing: -1,
    fontWeight: FontWeight.w800,
  );

  TextStyle get footnote => body.copyWith(
    fontSize: 13,
    letterSpacing: 0,
    color: resolve(CupertinoColors.secondaryLabel),
  );
}

/// Nền của thẻ và ô nhập trong lớp nội dung. Kính chỉ dành cho nút nổi.
const cardFill = CupertinoDynamicColor.withBrightness(
  color: Color(0xB3FFFFFF),
  darkColor: Color(0x1FFFFFFF),
);

ShapeBorder rounded(double radius) =>
    RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(radius));
