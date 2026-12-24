import 'package:flutter/cupertino.dart';

import '../style.dart';
import 'ambient.dart';
import 'glass.dart';
import 'pressable.dart';

/// Trang phụ: nền loang màu, nút kính ở góc trái và tiêu đề ở giữa.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    required this.title,
    required this.child,
    this.step = 0,
    this.closes = false,
    this.canLeave = true,
  });

  static const barHeight = 60.0;

  final String title;
  final Widget child;
  final int step;

  /// Trang mở đè lên thì có dấu đóng thay cho mũi tên quay lại.
  final bool closes;
  final bool canLeave;

  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
    child: Ambient(
      step: step,
      colors: accentGradient.colors,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            SizedBox(
              height: barHeight,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    SizedBox(
                      width: 48,
                      child: canLeave
                          ? Glass(
                              child: CircleButton(
                                label: closes ? 'Đóng' : 'Quay lại',
                                icon: closes
                                    ? CupertinoIcons.xmark
                                    : CupertinoIcons.chevron_back,
                                onPressed: () => Navigator.of(context).pop(),
                              ),
                            )
                          : null,
                    ),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: context.headline,
                        ),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    ),
  );
}
