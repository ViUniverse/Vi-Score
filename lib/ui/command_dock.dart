import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../game_controller.dart';
import '../speech/voice_controller.dart';
import '../speech/wake_phrase.dart';
import 'style.dart';
import 'widgets/glass.dart';
import 'widgets/pressable.dart';
import 'widgets/shake.dart';
import 'widgets/voice_capsule.dart';

/// Các miếng kính nổi ở đáy màn hình: phản hồi của lệnh gần nhất, nút nói, chế
/// độ nghe suốt ván và ô gõ lệnh.
class CommandDock extends StatefulWidget {
  const CommandDock({super.key, required this.controller, required this.voice});

  final GameController controller;
  final VoiceController voice;

  @override
  State<CommandDock> createState() => _CommandDockState();
}

class _CommandDockState extends State<CommandDock> {
  final _input = TextEditingController();
  final _focus = FocusNode();
  late final AppLifecycleListener _lifecycle;
  late int _seenMessage;
  bool _typing = false;

  /// Câu nghe được của lệnh trước, không còn khớp với phản hồi đang hiện vì
  /// sau đó đã gõ lệnh hoặc bấm nút.
  String? _staleNote;

  /// Phản hồi đã cũ khi vừa bật nghe suốt ván, nhường chỗ cho câu gợi ý.
  int? _hiddenMessage;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: widget.voice.onAppHidden);
    _seenMessage = widget.controller.messageCount;
    widget.controller.addListener(_onGame);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onGame);
    _lifecycle.dispose();
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Mỗi loại phản hồi có một kiểu rung, để không cần nhìn cũng biết.
  void _onGame() {
    final controller = widget.controller;
    // Sửa người chơi thì phản hồi cũ bị bỏ, câu nghe được cũng hết nghĩa.
    if (controller.message == null && widget.voice.status == VoiceStatus.idle) {
      _staleNote = widget.voice.note;
    }
    if (controller.messageCount == _seenMessage) return;
    _seenMessage = controller.messageCount;
    if (widget.voice.status == VoiceStatus.idle) _staleNote = widget.voice.note;
    switch (controller.tone) {
      case MessageTone.problem:
        HapticFeedback.errorNotification();
      case MessageTone.question:
        HapticFeedback.warningNotification();
      // Bấm nút thì nút đã tự rung rồi.
      case MessageTone.done when widget.voice.status != VoiceStatus.idle:
        HapticFeedback.successNotification();
      case MessageTone.done:
    }
  }

  void _startHandsFree() {
    setState(() {
      _staleNote = widget.voice.note;
      if (!_asking) {
        _hiddenMessage = widget.controller.messageCount;
      }
    });
    widget.voice.startHandsFree();
  }

  void _setTyping(bool typing) {
    setState(() => _typing = typing);
    typing ? _focus.requestFocus() : _focus.unfocus();
  }

  void _submit() {
    final text = _input.text;
    if (text.trim().isEmpty) return;
    _input.clear();
    _focus.requestFocus();
    widget.controller.runCommand(text);
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final voice = widget.voice;
    if (voice.status != VoiceStatus.idle) _staleNote = null;
    final scored =
        controller.message != null && controller.tone == MessageTone.done;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              Glass.text(
                child: AnimatedSize(
                  duration: motion(context, const Duration(milliseconds: 320)),
                  curve: Curves.easeOutCubic,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 4,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 12,
                      children: [
                        Row(
                          // Đang nghe thì trải hết hàng, để chữ hiện thêm mà
                          // khung không phải giãn theo.
                          mainAxisSize: voice.status == VoiceStatus.idle
                              ? MainAxisSize.min
                              : MainAxisSize.max,
                          mainAxisAlignment: MainAxisAlignment.center,
                          spacing: 14,
                          children: [
                            Flexible(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 44,
                                ),
                                child: Center(
                                  widthFactor: 1,
                                  heightFactor: 1,
                                  child: _Reply(
                                    controller: controller,
                                    voice: voice,
                                    // Ghi xong rồi thì khỏi nhắc lại câu vừa hiện lúc nói.
                                    note: voice.note == _staleNote || scored
                                        ? null
                                        : voice.note,
                                    message:
                                        controller.messageCount ==
                                            _hiddenMessage
                                        ? null
                                        : controller.message,
                                  ),
                                ),
                              ),
                            ),
                            if (_canUndo)
                              _UndoButton(onPressed: controller.undo),
                          ],
                        ),
                        if (controller.pending != null)
                          _Confirm(controller: controller)
                        else if (controller.isAskingMe)
                          _WhoAmI(controller: controller),
                      ],
                    ),
                  ),
                ),
              ),
              AnimatedSwitcher(
                duration: motion(context, quick),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(
                    scale: Tween(begin: 0.92, end: 1.0).animate(animation),
                    child: child,
                  ),
                ),
                child: _typing ? _typeRow(context) : _voiceRow(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool get _asking =>
      widget.controller.pending != null || widget.controller.isAskingMe;

  bool get _canUndo =>
      widget.controller.state.canUndo &&
      !_asking &&
      widget.voice.status == VoiceStatus.idle;

  Widget _voiceRow(BuildContext context) {
    final voice = widget.voice;
    final (text, label) = switch (voice.status) {
      VoiceStatus.idle when voice.handsFree => (
        'Nói luôn',
        'Nói không cần gọi',
      ),
      VoiceStatus.idle => ('Nói', 'Bấm để nói'),
      VoiceStatus.listening when voice.handsFree => ('', 'Đang chờ lệnh'),
      VoiceStatus.listening => ('', 'Đang nghe, bấm khi nói xong'),
      VoiceStatus.recognizing => ('', 'Đang xử lý'),
    };
    // Bấm nói thì hai nút bên thu lại, nhường cả hàng cho sóng âm.
    final alone = voice.status == VoiceStatus.listening && !voice.handsFree;
    return Row(
      key: const ValueKey('voice'),
      children: [
        _Collapsible(
          collapsed: alone,
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Glass(
              radius: VoiceCapsule.height / 2,
              child: CircleButton(
                label: 'Gõ lệnh',
                icon: CupertinoIcons.keyboard,
                size: VoiceCapsule.height,
                iconSize: 25,
                onPressed: () => _setTyping(true),
              ),
            ),
          ),
        ),
        Expanded(
          child: VoiceCapsule(
            voice: voice,
            text: text,
            label: label,
            onPressed: voice.status == VoiceStatus.recognizing
                ? null
                : voice.toggle,
          ),
        ),
        _Collapsible(
          collapsed: alone,
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(left: 8),
            child: _HandsFreeButton(voice: voice, onStart: _startHandsFree),
          ),
        ),
      ],
    );
  }

  Widget _typeRow(BuildContext context) => Row(
    key: const ValueKey('type'),
    spacing: 8,
    children: [
      Expanded(
        child: Glass(
          radius: 27,
          child: CupertinoTextField(
            controller: _input,
            focusNode: _focus,
            placeholder: 'Linh cộng năm, Nam trừ hai',
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _submit(),
            style: context.body,
            placeholderStyle: context.body.copyWith(
              color: context.resolve(CupertinoColors.secondaryLabel),
            ),
            padding: const EdgeInsets.fromLTRB(20, 16, 4, 16),
            decoration: null,
            suffix: ValueListenableBuilder(
              valueListenable: _input,
              builder: (context, value, _) {
                final ready = value.text.trim().isNotEmpty;
                return AnimatedScale(
                  scale: ready ? 1 : 0,
                  duration: motion(context, ready ? springy : quick),
                  curve: ready ? spring : Curves.easeIn,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 5),
                    child: CircleButton(
                      label: 'Gửi lệnh',
                      icon: CupertinoIcons.arrow_up,
                      size: 40,
                      background: accent,
                      foreground: CupertinoColors.systemBackground,
                      onPressed: ready ? _submit : null,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
      Glass(
        radius: 27,
        child: CircleButton(
          label: 'Quay lại nút nói',
          icon: CupertinoIcons.mic_fill,
          size: 54,
          onPressed: () => _setTyping(false),
        ),
      ),
    ],
  );
}

/// Hoàn tác nằm ngay cạnh kết quả vừa ghi, trong tầm ngón cái.
class _UndoButton extends StatelessWidget {
  const _UndoButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final color = context.resolve(accent);
    return Pressable(
      label: 'Hoàn tác',
      onPressed: onPressed,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 5,
          children: [
            Icon(CupertinoIcons.arrow_uturn_left, size: 18, color: color),
            Text('Hoàn tác', style: context.headline.copyWith(color: color)),
          ],
        ),
      ),
    );
  }
}

class _HandsFreeButton extends StatelessWidget {
  const _HandsFreeButton({required this.voice, required this.onStart});

  final VoiceController voice;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final on = voice.handsFree;
    final color = on
        ? CupertinoColors.white
        : context.resolve(CupertinoColors.label);
    final roomy = MediaQuery.textScalerOf(context).scale(1) <= 1.2;
    return Pressable(
      label: 'Nghe suốt ván',
      toggled: on,
      pressedScale: 1.06,
      onPressed: on
          ? voice.stopHandsFree
          : voice.status == VoiceStatus.idle
          ? onStart
          : null,
      child: Glass(
        radius: VoiceCapsule.height / 2,
        color: on ? accentGlass : null,
        child: Container(
          height: VoiceCapsule.height,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              Icon(CupertinoIcons.ear, size: 24, color: color),
              if (roomy)
                Text(
                  'Suốt ván',
                  style: context.headline.copyWith(color: color),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Thu bề ngang về 0 và mờ đi, rồi nở lại.
class _Collapsible extends StatelessWidget {
  const _Collapsible({
    required this.collapsed,
    required this.alignment,
    required this.child,
  });

  final bool collapsed;
  final Alignment alignment;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween<double>(end: collapsed ? 0 : 1),
    duration: motion(context, const Duration(milliseconds: 380)),
    curve: Curves.easeOutCubic,
    builder: (context, t, child) => t == 0
        ? const SizedBox.shrink()
        : Align(
            alignment: alignment,
            widthFactor: t,
            heightFactor: 1,
            child: Transform.scale(
              scale: 0.5 + 0.5 * t,
              alignment: alignment,
              child: child,
            ),
          ),
    child: child,
  );
}

/// Dòng trạng thái: đang nghe, kết quả vừa ghi, câu hỏi lại hoặc gợi ý.
class _Reply extends StatelessWidget {
  const _Reply({
    required this.controller,
    required this.voice,
    required this.note,
    required this.message,
  });

  final GameController controller;
  final VoiceController voice;
  final String? note;
  final String? message;

  (IconData?, Color, String) _content() {
    // Đang nghe thì chỉ giữ lại câu hỏi đang chờ trả lời.
    if (controller.pending == null && !controller.isAskingMe) {
      switch (voice.status) {
        case VoiceStatus.listening:
          final heard = voice.heard;
          return (
            null,
            CupertinoColors.label,
            heard.isEmpty ? 'Đang nghe…' : heard,
          );
        case VoiceStatus.recognizing when voice.heard.isNotEmpty:
          return (null, CupertinoColors.secondaryLabel, voice.heard);
        case VoiceStatus.recognizing:
          return (null, CupertinoColors.secondaryLabel, 'Đang xử lý…');
        case VoiceStatus.idle:
      }
    }
    final message = this.message;
    if (message == null) {
      final name = controller.state.players.first.name;
      return (
        null,
        CupertinoColors.label,
        voice.handsFree ? 'Gọi “$wakePhrase”' : 'Thử nói “$name cộng năm”',
      );
    }
    return switch (controller.tone) {
      MessageTone.done => (CupertinoIcons.checkmark_circle_fill, gain, message),
      MessageTone.question => (
        CupertinoIcons.question_circle_fill,
        CupertinoColors.systemOrange,
        message,
      ),
      MessageTone.problem => (
        CupertinoIcons.exclamationmark_circle_fill,
        loss,
        message,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final (icon, color, text) = _content();
    final note = this.note;
    final plain = icon == null;
    final live = plain && voice.heard.isNotEmpty;
    return Shake(
      trigger: controller.tone == MessageTone.problem
          ? controller.messageCount
          : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 2,
        children: [
          if (note != null)
            Text(
              note,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: context.footnote,
            ),
          AnimatedSwitcher(
            duration: motion(context, const Duration(milliseconds: 320)),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: const Interval(0.6, 1),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0, 0.5),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            ),
            child: Row(
              // Chữ đang nghe hiện dần tại chỗ, không trượt vào từng lần.
              key: ValueKey(
                live ? 'live' : (text, plain ? 0 : controller.messageCount),
              ),
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                if (icon != null)
                  Icon(icon, size: 20, color: context.resolve(color)),
                Flexible(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      // Không để "Nam" và "-2" rơi vào hai dòng.
                      text.replaceAll(RegExp(r' (?=[-+]\d|\()'), '\u00A0'),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: plain
                          ? (live ? context.headline : context.body).copyWith(
                              color: context.resolve(color),
                            )
                          : context.headline,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Confirm extends StatelessWidget {
  const _Confirm({required this.controller});

  final GameController controller;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 10,
    children: [
      Expanded(
        child: PillButton(
          text: 'Không phải',
          filled: false,
          onPressed: controller.rejectPending,
        ),
      ),
      Expanded(
        child: PillButton(
          text: 'Đúng rồi',
          onPressed: controller.confirmPending,
        ),
      ),
    ],
  );
}

/// Chọn "tôi" là người chơi nào; lần sau app tự nhớ.
class _WhoAmI extends StatelessWidget {
  const _WhoAmI({required this.controller});

  final GameController controller;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final player in controller.state.players)
          PillButton(
            text: player.name,
            onPressed: () => controller.chooseMe(player),
          ),
        PillButton(
          text: 'Bỏ qua',
          filled: false,
          onPressed: controller.dismissQuestion,
        ),
      ],
    ),
  );
}
