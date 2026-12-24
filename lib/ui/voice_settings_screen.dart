import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../speech/owner_voice.dart';
import '../speech/voice_controller.dart';
import 'enrollment_screen.dart';
import 'style.dart';
import 'widgets/app_page.dart';
import 'widgets/pressable.dart';

class VoiceSettingsScreen extends StatelessWidget {
  const VoiceSettingsScreen({super.key, required this.voice});

  final VoiceController voice;

  Future<void> _delete(BuildContext context) async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('Xoá giọng đã học?'),
        content: const Text('App sẽ nghe lệnh của mọi người.'),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Giữ lại'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xoá'),
          ),
        ],
      ),
    );
    if (confirmed ?? false) {
      await voice.deleteOwner();
      await HapticFeedback.successNotification();
    }
  }

  @override
  Widget build(BuildContext context) => AppPage(
    title: 'Giọng của tôi',
    child: ListenableBuilder(
      listenable: voice,
      builder: (context, _) {
        final settings = voice.settings;
        final enrolled = settings.owner != null;
        return ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            20,
            16,
            24 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            _VoiceBadge(enrolled: enrolled),
            const SizedBox(height: 22),
            Text(
              enrolled ? 'App đã nhớ giọng bạn' : 'Dạy app nhận ra giọng bạn',
              textAlign: TextAlign.center,
              style: context.title.copyWith(fontSize: 28),
            ),
            const SizedBox(height: 8),
            Text(
              enrolled
                  ? 'Dấu giọng chỉ lưu trên máy này.'
                  : 'Đọc ${enrollmentPrompts.length} câu mẫu. Dấu giọng chỉ '
                        'lưu trên máy này.',
              textAlign: TextAlign.center,
              style: context.body.copyWith(
                color: context.resolve(CupertinoColors.secondaryLabel),
              ),
            ),
            const SizedBox(height: 24),
            PillButton(
              icon: CupertinoIcons.mic_fill,
              text: enrolled ? 'Đọc lại câu mẫu' : 'Đọc câu mẫu',
              filled: !enrolled,
              onPressed: () => openEnrollment(context, voice),
            ),
            const SizedBox(height: 16),
            _Card(
              child: MergeSemantics(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          Text('Chỉ nghe giọng tôi', style: context.headline),
                          Text(
                            'Tắt để mọi người đều ghi điểm được.',
                            style: context.footnote,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    CupertinoSwitch(
                      value: settings.filtersVoice,
                      activeTrackColor: context.resolve(accent),
                      onChanged: enrolled ? voice.setOwnerOnly : null,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            _StrictnessPicker(voice: voice),
            if (enrolled) ...[
              const SizedBox(height: 10),
              Pressable(
                label: 'Xoá giọng đã học',
                pressedScale: 0.97,
                onPressed: () => _delete(context),
                child: _Card(
                  child: Text(
                    'Xoá giọng đã học',
                    textAlign: TextAlign.center,
                    style: context.headline.copyWith(
                      color: context.resolve(loss),
                    ),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: ShapeDecoration(
      shape: rounded(28),
      color: context.resolve(cardFill),
    ),
    child: child,
  );
}

class _VoiceBadge extends StatelessWidget {
  const _VoiceBadge({required this.enrolled});

  final bool enrolled;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Center(
      child: AnimatedContainer(
        duration: motion(context, quick),
        width: 104,
        height: 104,
        decoration: ShapeDecoration(
          shape: rounded(34),
          gradient: accentGradient,
        ),
        child: AnimatedSwitcher(
          duration: motion(context, springy),
          switchInCurve: spring,
          transitionBuilder: (child, animation) =>
              ScaleTransition(scale: animation, child: child),
          child: Icon(
            enrolled ? CupertinoIcons.checkmark_alt : CupertinoIcons.waveform,
            key: ValueKey(enrolled),
            size: 52,
            color: CupertinoColors.white,
          ),
        ),
      ),
    ),
  );
}

class _StrictnessPicker extends StatelessWidget {
  const _StrictnessPicker({required this.voice});

  final VoiceController voice;

  @override
  Widget build(BuildContext context) {
    final enabled = voice.settings.filtersVoice;
    return AnimatedOpacity(
      opacity: enabled ? 1 : 0.4,
      duration: motion(context, quick),
      child: IgnorePointer(
        ignoring: !enabled,
        child: _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Text('Độ chặt', style: context.headline),
              CupertinoSlidingSegmentedControl<Strictness>(
                groupValue: voice.settings.strictness,
                disabledChildren: enabled ? const {} : {...Strictness.values},
                onValueChanged: (value) {
                  if (value == null) return;
                  HapticFeedback.selectionClick();
                  voice.setStrictness(value);
                },
                children: {
                  for (final s in Strictness.values)
                    s: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Text(s.label),
                    ),
                },
              ),
              Text(
                'Hay bị từ chối thì chọn Dễ, hay lọt giọng người khác thì '
                'chọn Chặt.',
                style: context.footnote,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
