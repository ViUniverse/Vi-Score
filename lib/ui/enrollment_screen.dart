import 'dart:typed_data';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../speech/owner_voice.dart';
import '../speech/voice_controller.dart';
import 'style.dart';
import 'widgets/app_page.dart';
import 'widgets/shake.dart';
import 'widgets/voice_capsule.dart';

/// Ít câu nên mỗi câu phải dài: câu càng dài thì dấu giọng càng ổn định.
const enrollmentPrompts = [
  'Ghi điểm, Linh cộng năm, Nam trừ hai',
  'Ghi điểm, Hùng cộng mười lăm, Trang trừ ba',
  'Ghi điểm, Mai cộng hai mươi mốt, Tuấn trừ bảy',
  'Ghi điểm, cả bàn trừ hai, đọc tổng điểm',
];

/// Từ câu này trở đi thì nhờ đặt máy ra xa và đọc to, giống lúc đang chơi.
const _farFrom = 2;

/// Câu mẫu khác hẳn các câu trước thường là do người khác nói hoặc quá ồn.
const _minConsistency = 0.4;

Future<void> openEnrollment(BuildContext context, VoiceController voice) async {
  await voice.stopHandsFree();
  if (!context.mounted) return;
  await Navigator.of(context).push(
    CupertinoPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => EnrollmentScreen(voice: voice),
    ),
  );
}

class EnrollmentScreen extends StatefulWidget {
  const EnrollmentScreen({super.key, required this.voice});

  final VoiceController voice;

  @override
  State<EnrollmentScreen> createState() => _EnrollmentScreenState();
}

class _EnrollmentScreenState extends State<EnrollmentScreen> {
  final _samples = <Float32List>[];
  final _rooms = <List<Float32List>>[];
  late final AppLifecycleListener _lifecycle;
  String? _error;
  int _errorCount = 0;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: widget.voice.onAppHidden);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    widget.voice.cancel();
    super.dispose();
  }

  Future<void> _record() async {
    final voice = widget.voice;
    if (voice.status == VoiceStatus.listening) {
      await voice.toggle();
      return;
    }
    setState(() => _error = null);
    final result = await voice.captureSample();
    if (!mounted) return;
    final embedding = result.embedding;
    if (embedding == null) {
      _fail(result.error);
      return;
    }
    if (_samples.isNotEmpty &&
        OwnerVoice(_samples).similarity(embedding) < _minConsistency) {
      _fail('Câu này nghe khác hẳn các câu trước, đọc lại nhé.');
      return;
    }
    setState(() {
      _samples.add(embedding);
      _rooms.add(result.rooms);
    });
    await HapticFeedback.successNotification();
    if (_samples.length == enrollmentPrompts.length) {
      await voice.saveOwner(
        OwnerVoice(
          _samples,
          rooms: [
            for (var i = 0; i < _rooms.first.length; i++)
              [for (final sample in _rooms) sample[i]],
          ],
        ),
      );
      // Để người đọc kịp thấy dấu hoàn tất.
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      if (mounted) Navigator.of(context).pop();
    }
  }

  void _fail(String? error) {
    HapticFeedback.errorNotification();
    setState(() {
      _error = error;
      _errorCount++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final count = enrollmentPrompts.length;
    final done = _samples.length == count;
    // Lúc hiện dấu hoàn tất thì trang tự đóng, bấm lui nữa sẽ đóng hai trang.
    return PopScope(
      canPop: !done,
      child: AppPage(
        title: done ? 'Đã xong' : 'Câu ${_samples.length + 1}/$count',
        step: _samples.length,
        closes: true,
        canLeave: !done,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              children: [
                _Progress(done: _samples.length, total: count),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      clipBehavior: Clip.none,
                      child: Shake(
                        trigger: _errorCount == 0 ? null : _errorCount,
                        child: AnimatedSwitcher(
                          duration: motion(
                            context,
                            const Duration(milliseconds: 420),
                          ),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          // Hàm mới mỗi lần dựng để câu cũ cũng được tính lại hướng đi.
                          transitionBuilder: (child, animation) =>
                              _slide(child, animation),
                          child: done
                              ? const _Done(key: ValueKey('done'))
                              : _Prompt(
                                  key: ValueKey(_samples.length),
                                  index: _samples.length,
                                  error: _error,
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (!done) _recordButton(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Câu mới vào từ bên phải, câu cũ ra bên trái.
  Widget _slide(Widget child, Animation<double> animation) {
    final key = child.key! as ValueKey;
    final entering = key.value == _samples.length || key.value == 'done';
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween(
          begin: Offset(entering ? 0.35 : -0.35, 0),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
    );
  }

  Widget _recordButton() => ListenableBuilder(
    listenable: widget.voice,
    builder: (context, _) {
      final (label, enabled) = switch (widget.voice.status) {
        VoiceStatus.idle => ('Bấm rồi đọc', true),
        VoiceStatus.listening => ('Đang ghi, bấm khi đọc xong', true),
        VoiceStatus.recognizing => ('Đang xử lý', false),
      };
      return VoiceCapsule(
        voice: widget.voice,
        text: label,
        label: label,
        onPressed: enabled ? _record : null,
      );
    },
  );
}

class _Progress extends StatelessWidget {
  const _Progress({required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Đã đọc $done trên $total câu',
    child: Row(
      spacing: 6,
      children: [
        for (var i = 0; i < total; i++)
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: Container(
                height: 6,
                color: context.resolve(CupertinoColors.systemFill),
                alignment: Alignment.centerLeft,
                child: AnimatedFractionallySizedBox(
                  duration: motion(context, const Duration(milliseconds: 420)),
                  curve: Curves.easeOutCubic,
                  widthFactor: i < done ? 1 : 0,
                  heightFactor: 1,
                  child: ColoredBox(color: context.resolve(accent)),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _Prompt extends StatelessWidget {
  const _Prompt({super.key, required this.index, required this.error});

  final int index;
  final String? error;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 16,
    children: [
      Text(
        // Ngắt ở dấu phẩy để lời gọi và lệnh nằm trên hai dòng.
        enrollmentPrompts[index].replaceFirst(', ', ',\n'),
        textAlign: TextAlign.center,
        style: context.title.copyWith(fontSize: 38),
      ),
      Text(
        index < _farFrom
            ? 'Đọc tự nhiên, chỉ một mình bạn nói.'
            : 'Đặt máy lên bàn rồi đọc to, như lúc đang chơi.',
        textAlign: TextAlign.center,
        style: context.body.copyWith(
          color: context.resolve(CupertinoColors.secondaryLabel),
        ),
      ),
      if (error case final error?)
        Semantics(
          liveRegion: true,
          child: Text(
            error,
            textAlign: TextAlign.center,
            style: context.body.copyWith(color: context.resolve(loss)),
          ),
        ),
    ],
  );
}

class _Done extends StatelessWidget {
  const _Done({super.key});

  @override
  Widget build(BuildContext context) => Column(
    spacing: 16,
    children: [
      TweenAnimationBuilder(
        tween: Tween<double>(begin: 0, end: 1),
        duration: motion(context, const Duration(milliseconds: 700)),
        curve: spring,
        builder: (context, scale, child) =>
            Transform.scale(scale: scale, child: child),
        child: Icon(
          CupertinoIcons.checkmark_circle_fill,
          size: 96,
          color: context.resolve(accent),
        ),
      ),
      Text(
        'App đã nhớ giọng bạn',
        textAlign: TextAlign.center,
        style: context.title.copyWith(fontSize: 28),
      ),
    ],
  );
}
