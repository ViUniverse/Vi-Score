import 'package:flutter/material.dart';

import '../speech/owner_voice.dart';
import '../speech/voice_controller.dart';
import 'enrollment_screen.dart';

class VoiceSettingsScreen extends StatelessWidget {
  const VoiceSettingsScreen({super.key, required this.voice});

  final VoiceController voice;

  Future<void> _enroll(BuildContext context) async {
    await voice.stopHandsFree();
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => EnrollmentScreen(voice: voice)),
    );
  }

  Future<void> _delete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xoá giọng đã học?'),
        content: const Text('App sẽ nghe lệnh của mọi người.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Giữ lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Xoá'),
          ),
        ],
      ),
    );
    if (confirmed ?? false) await voice.deleteOwner();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Giọng của tôi')),
    body: ListenableBuilder(
      listenable: voice,
      builder: (context, _) {
        final settings = voice.settings;
        final enrolled = settings.owner != null;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              enrolled
                  ? 'App đã học giọng bạn. Dấu giọng chỉ lưu trên máy này.'
                  : 'Đọc ${enrollmentPrompts.length} câu mẫu để app nhận ra '
                        'giọng bạn. Dấu giọng chỉ lưu trên máy này.',
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              icon: const Icon(Icons.mic),
              label: Text(enrolled ? 'Đọc lại câu mẫu' : 'Đọc câu mẫu'),
              onPressed: () => _enroll(context),
            ),
            const SizedBox(height: 16),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Chỉ nghe giọng tôi'),
              subtitle: const Text('Tắt để mọi người đều ghi điểm được'),
              value: settings.filtersVoice,
              onChanged: enrolled ? voice.setOwnerOnly : null,
            ),
            const SizedBox(height: 8),
            const Text('Độ chặt'),
            const SizedBox(height: 8),
            SegmentedButton<Strictness>(
              segments: [
                for (final s in Strictness.values)
                  ButtonSegment(value: s, label: Text(s.label)),
              ],
              selected: {settings.strictness},
              onSelectionChanged: settings.filtersVoice
                  ? (selected) => voice.setStrictness(selected.single)
                  : null,
            ),
            const SizedBox(height: 8),
            const Text(
              'Hay bị từ chối thì chọn Dễ, hay lọt giọng người khác thì chọn '
              'Chặt.',
            ),
            if (enrolled) ...[
              const SizedBox(height: 24),
              TextButton.icon(
                icon: const Icon(Icons.delete_outline),
                label: const Text('Xoá giọng đã học'),
                onPressed: () => _delete(context),
              ),
            ],
          ],
        );
      },
    ),
  );
}
