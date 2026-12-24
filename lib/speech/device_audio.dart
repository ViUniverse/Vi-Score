import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:record/record.dart';

import 'voice_ports.dart';

class DeviceMicrophone implements Microphone {
  final _recorder = AudioRecorder();

  @override
  Future<bool> requestPermission() => _recorder.hasPermission();

  @override
  Future<Stream<Uint8List>> start() => _recorder.startStream(
    const RecordConfig(
      encoder: AudioEncoder.pcm16bits,
      sampleRate: speechSampleRate,
      numChannels: 1,
      noiseSuppress: true,
      echoCancel: true,
      androidConfig: AndroidRecordConfig(
        audioSource: AndroidAudioSource.voiceRecognition,
      ),
    ),
  );

  @override
  Future<void> stop() => _recorder.stop();

  @override
  Future<void> dispose() => _recorder.dispose();
}

/// Đọc bằng giọng có sẵn của điện thoại. Máy không có giọng Việt thì im lặng,
/// vì phản hồi vẫn hiện trên màn hình.
class DeviceSpeaker implements Speaker {
  final _tts = FlutterTts();
  Future<bool>? _ready;

  Future<bool> _prepare() async {
    if (await _tts.isLanguageAvailable('vi-VN') != true) return false;
    await _tts.setLanguage('vi-VN');
    return true;
  }

  @override
  Future<void> speak(String text) async {
    try {
      if (await (_ready ??= _prepare())) await _tts.speak(speakable(text));
    } on Exception catch (e) {
      debugPrint('Không đọc được phản hồi: $e');
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _tts.stop();
    } on Exception catch (e) {
      debugPrint('Không dừng được giọng đọc: $e');
    }
  }
}

/// Đổi ký hiệu thành lời: "Nam: -2" -> "Nam âm 2", "Linh +5" -> "Linh cộng 5".
String speakable(String text) => text
    .replaceAllMapped(RegExp(r': -(\d)'), (m) => ' âm ${m[1]}')
    .replaceAllMapped(RegExp(r': (\d)'), (m) => ' ${m[1]}')
    .replaceAllMapped(RegExp(r' \+(\d)'), (m) => ' cộng ${m[1]}')
    .replaceAllMapped(RegExp(r' -(\d)'), (m) => ' trừ ${m[1]}');
