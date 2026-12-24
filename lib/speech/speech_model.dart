import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'sherpa_voice_tools.dart';
import 'speech_recognizer.dart';
import 'voice_ports.dart';

/// Đổi khi thay file model, để máy đã cài chép lại bản mới.
const _modelVersion = 'speech-model-2';
const _oldVersions = ['zipformer-vi-int8-2025-04-20'];

const _files = [
  'encoder.int8.onnx',
  'decoder.onnx',
  'joiner.int8.onnx',
  'tokens.txt',
  'bpe.vocab',
  'speaker.onnx',
  'vad.onnx',
];

Future<Transcriber> loadBundledRecognizer(List<String> names) async =>
    SpeechRecognizer.load(
      modelDir: (await _installModel()).path,
      workDir: (await getApplicationSupportDirectory()).path,
      playerNames: names,
    );

Future<VoiceTools> loadBundledVoiceTools() async =>
    SherpaVoiceTools.load(modelDir: (await _installModel()).path);

Future<File> voiceSettingsFile() async => File(
  p.join((await getApplicationSupportDirectory()).path, 'voice_settings.json'),
);

Future<Directory>? _installing;

/// Các lần gọi cùng lúc dùng chung một lượt chép; lỗi thì lần sau thử lại.
Future<Directory> _installModel() =>
    _installing ??= _copyModel().onError((Object e, StackTrace s) {
      _installing = null;
      return Future.error(e, s);
    });

/// sherpa-onnx cần đường dẫn file thật nên phải chép model ra khỏi gói app.
/// Chép vào thư mục tạm rồi đổi tên, để app bị tắt giữa chừng không để lại
/// model thiếu file.
Future<Directory> _copyModel() async {
  final support = await getApplicationSupportDirectory();
  for (final version in _oldVersions) {
    final old = Directory(p.join(support.path, version));
    if (await old.exists()) await old.delete(recursive: true);
  }
  final target = Directory(p.join(support.path, _modelVersion));
  if (await target.exists()) return target;

  final partial = Directory('${target.path}.partial');
  if (await partial.exists()) await partial.delete(recursive: true);
  await partial.create(recursive: true);
  for (final name in _files) {
    final key = 'assets/speech/$name';
    final data = await rootBundle.load(key);
    await File(
      p.join(partial.path, name),
    ).writeAsBytes(Uint8List.sublistView(data), flush: true);
    rootBundle.evict(key);
  }
  return partial.rename(target.path);
}
