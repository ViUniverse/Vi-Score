import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'speech_recognizer.dart';
import 'voice_ports.dart';

/// Đổi khi thay file model, để máy đã cài chép lại bản mới.
const _modelVersion = 'zipformer-vi-int8-2025-04-20';

const _files = [
  'encoder.int8.onnx',
  'decoder.onnx',
  'joiner.int8.onnx',
  'tokens.txt',
  'bpe.vocab',
];

Future<Transcriber> loadBundledRecognizer(List<String> names) async {
  final support = await getApplicationSupportDirectory();
  final modelDir = await _installModel(support);
  return SpeechRecognizer.load(
    modelDir: modelDir.path,
    workDir: support.path,
    playerNames: names,
  );
}

/// sherpa-onnx cần đường dẫn file thật nên phải chép model ra khỏi gói app.
/// Chép vào thư mục tạm rồi đổi tên, để app bị tắt giữa chừng không để lại
/// model thiếu file.
Future<Directory> _installModel(Directory support) async {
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
