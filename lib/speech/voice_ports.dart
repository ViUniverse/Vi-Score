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

class SpokenWord {
  const SpokenWord(this.text, this.start);

  final String text;

  /// Vị trí mẫu âm thanh nơi từ bắt đầu.
  final int start;
}

class Transcript {
  const Transcript(this.words);

  final List<SpokenWord> words;

  String get text => words.map((w) => w.text).join(' ');
}

abstract interface class Transcriber {
  Future<Transcript> transcribe(Float32List samples);
  void dispose();
}

/// Cắt dòng âm thanh thành từng câu nói, bỏ các đoạn im lặng.
abstract interface class SpeechSplitter {
  /// Nạp thêm âm thanh, trả về các câu vừa nói xong.
  List<Float32List> add(Float32List samples);

  /// Phần đã nghe của câu đang nói dở, null nếu không ai đang nói.
  Float32List? get current;

  /// Trả về cả câu đang nói dở rồi bắt đầu lại từ đầu.
  List<Float32List> flush();
  void reset();
  void dispose();
}

abstract interface class VoiceTools {
  /// Dấu giọng của một đoạn nói.
  Future<Float32List> embed(Float32List speech);
  SpeechSplitter createSplitter();
}

abstract interface class Speaker {
  /// Hoàn thành khi đã đọc xong.
  Future<void> speak(String text);
  Future<void> stop();
}

/// Giữ micro hoạt động khi màn hình tắt hoặc app bị che.
abstract interface class BackgroundListening {
  bool get isSupported;
  Future<void> start();
  Future<void> stop();
}

typedef TranscriberLoader = Future<Transcriber> Function(List<String> names);
typedef VoiceToolsLoader = Future<VoiceTools> Function();
