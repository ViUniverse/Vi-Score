import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../speech/owner_voice.dart';
import '../speech/voice_controller.dart';

const enrollmentPrompts = [
  'Bảng điểm ơi, Linh cộng năm',
  'Bảng điểm ơi, Nam trừ hai',
  'Bảng điểm ơi, Hùng cộng mười lăm',
  'Bảng điểm ơi, Trang trừ ba',
  'Bảng điểm ơi, Mai cộng hai mươi mốt',
  'Bảng điểm ơi, Tuấn trừ bảy',
  'Bảng điểm ơi, đọc tổng điểm',
  'Bảng điểm ơi, chơi ván mới',
];

/// Từ câu này trở đi thì nhờ đọc to, giống lúc đang chơi.
const _loudFrom = 5;

/// Câu mẫu khác hẳn các câu trước thường là do người khác nói hoặc quá ồn.
const _minConsistency = 0.4;

class EnrollmentScreen extends StatefulWidget {
  const EnrollmentScreen({super.key, required this.voice});

  final VoiceController voice;

  @override
  State<EnrollmentScreen> createState() => _EnrollmentScreenState();
}

class _EnrollmentScreenState extends State<EnrollmentScreen> {
  final _samples = <Float32List>[];
  late final AppLifecycleListener _lifecycle;
  String? _error;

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
      setState(() => _error = result.error);
      return;
    }
    if (_samples.isNotEmpty &&
        OwnerVoice(_samples).similarity(embedding) < _minConsistency) {
      setState(
        () => _error = 'Câu này nghe khác hẳn các câu trước, đọc lại nhé.',
      );
      return;
    }
    setState(() => _samples.add(embedding));
    if (_samples.length == enrollmentPrompts.length) {
      await voice.saveOwner(_samples);
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final index = _samples.length.clamp(0, enrollmentPrompts.length - 1);
    return Scaffold(
      appBar: AppBar(
        title: Text('Câu ${index + 1}/${enrollmentPrompts.length}'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ListenableBuilder(
            listenable: widget.voice,
            builder: (context, _) {
              final (label, enabled) = switch (widget.voice.status) {
                VoiceStatus.idle => ('Bấm rồi đọc', true),
                VoiceStatus.listening => ('Đang ghi, bấm khi đọc xong', true),
                VoiceStatus.recognizing => ('Đang xử lý', false),
              };
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LinearProgressIndicator(
                    value: _samples.length / enrollmentPrompts.length,
                  ),
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        child: Column(
                          spacing: 16,
                          children: [
                            Text(
                              enrollmentPrompts[index],
                              textAlign: TextAlign.center,
                              style: theme.textTheme.headlineMedium,
                            ),
                            Text(
                              index < _loudFrom
                                  ? 'Đọc tự nhiên, chỉ một mình bạn nói.'
                                  : 'Đọc to hơn, như lúc đang chơi.',
                              textAlign: TextAlign.center,
                            ),
                            if (_error case final error?)
                              Text(
                                error,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: theme.colorScheme.error,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(64),
                    ),
                    icon: const Icon(Icons.mic),
                    label: Text(label),
                    onPressed: enabled ? _record : null,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
