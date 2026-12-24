import 'dart:typed_data';

const speechSampleRate = 16000;

/// Micro trả về PCM 16 bit, mono, [speechSampleRate].
abstract interface class Microphone {
  /// Xin quyền nếu cần. Trả về false nếu bị từ chối.
  Future<bool> requestPermission();
  Future<Stream<Uint8List>> start();
  Future<void> stop();
  Future<void> dispose();
}

abstract interface class Transcriber {
  Future<String> transcribe(Float32List samples);
  void dispose();
}

abstract interface class Speaker {
  Future<void> speak(String text);
  Future<void> stop();
}

typedef TranscriberLoader = Future<Transcriber> Function(List<String> names);
