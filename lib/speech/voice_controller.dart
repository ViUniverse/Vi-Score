import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../game_controller.dart';
import 'voice_ports.dart';

enum VoiceStatus { idle, listening, recognizing }

/// Một lượt nghe: ghi âm tối đa [window], chép thành chữ, chạy lệnh rồi đọc lại
/// kết quả.
class VoiceController extends ChangeNotifier {
  VoiceController({
    required this.game,
    required this.microphone,
    required this.loadTranscriber,
    required this.speaker,
    this.window = const Duration(seconds: 5),
  });

  final GameController game;
  final Microphone microphone;
  final TranscriberLoader loadTranscriber;
  final Speaker speaker;
  final Duration window;

  VoiceStatus _status = VoiceStatus.idle;
  VoiceStatus get status => _status;

  /// Câu nghe được gần nhất, hoặc lỗi khiến không nghe được.
  String? _note;
  String? get note => _note;

  Transcriber? _transcriber;
  List<String> _loadedNames = const [];
  Future<void> _loading = Future.value();

  Completer<void>? _finish;
  bool _cancelled = false;
  bool _disposed = false;

  /// Nạp sẵn model để lần bấm đầu không phải chờ.
  Future<void> warmUp() async {
    try {
      await _prepareTranscriber();
    } catch (e) {
      debugPrint('Chưa nạp được model giọng nói: $e');
    }
  }

  /// Bấm lần đầu để nghe, bấm lại để kết thúc sớm.
  Future<void> toggle() async {
    switch (_status) {
      case VoiceStatus.idle:
        await _listenOnce();
      case VoiceStatus.listening:
        _endWindow();
      case VoiceStatus.recognizing:
        break;
    }
  }

  /// Bỏ lượt nghe đang dở, ví dụ khi app bị ẩn.
  void cancel() {
    if (_status != VoiceStatus.listening) return;
    _cancelled = true;
    _endWindow();
  }

  void _endWindow() {
    final finish = _finish;
    if (finish != null && !finish.isCompleted) finish.complete();
  }

  Future<void> _listenOnce() async {
    _cancelled = false;
    _finish = Completer();
    _set(VoiceStatus.listening, null);
    try {
      await speaker.stop();
      if (!await microphone.requestPermission()) {
        _set(VoiceStatus.idle, 'App chưa được phép dùng micro.');
        return;
      }
      final audio = await _record();
      if (_cancelled) {
        _set(VoiceStatus.idle, null);
        return;
      }
      _set(VoiceStatus.recognizing, null);
      final transcriber = await _prepareTranscriber();
      final text = audio.isEmpty
          ? ''
          : await transcriber.transcribe(pcm16ToFloat(audio));
      await game.runCommand(text);
      _set(VoiceStatus.idle, text.isEmpty ? null : 'Nghe được: "$text"');
      final message = game.message;
      if (message != null) unawaited(speaker.speak(message));
    } catch (e, stack) {
      debugPrint('Lỗi khi nghe lệnh: $e\n$stack');
      _set(VoiceStatus.idle, 'Không nghe được, thử lại hoặc gõ lệnh.');
    }
  }

  Future<Uint8List> _record() async {
    final bytes = BytesBuilder(copy: false);
    final stream = await microphone.start();
    final closed = Completer<void>();
    final subscription = stream.listen(
      bytes.add,
      onError: (Object e, StackTrace s) {
        if (!closed.isCompleted) closed.completeError(e, s);
      },
      onDone: () {
        if (!closed.isCompleted) closed.complete();
      },
    );
    final timer = Timer(window, _endWindow);
    // Người chơi có thể vừa thay đổi; nạp lại trong lúc đang ghi âm.
    unawaited(warmUp());
    try {
      await Future.any([_finish!.future, closed.future]);
    } finally {
      timer.cancel();
      await microphone.stop();
      await subscription.cancel();
    }
    return bytes.takeBytes();
  }

  Future<Transcriber> _prepareTranscriber() async {
    final previous = _loading;
    final done = Completer<void>();
    _loading = done.future;
    await previous;
    try {
      final names = [for (final p in game.state.players) p.name];
      final current = _transcriber;
      if (current != null && listEquals(names, _loadedNames)) return current;
      final next = await loadTranscriber(names);
      current?.dispose();
      if (_disposed) {
        next.dispose();
        throw StateError('VoiceController đã đóng');
      }
      _loadedNames = names;
      return _transcriber = next;
    } finally {
      done.complete();
    }
  }

  void _set(VoiceStatus status, String? note) {
    if (_disposed) return;
    _status = status;
    _note = note;
    notifyListeners();
  }

  @override
  void dispose() {
    cancel();
    _disposed = true;
    _loading.then((_) => _transcriber?.dispose());
    unawaited(microphone.dispose());
    super.dispose();
  }
}

/// PCM 16 bit little-endian thành mẫu từ -1 đến 1.
Float32List pcm16ToFloat(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  final samples = Float32List(bytes.length ~/ 2);
  for (var i = 0; i < samples.length; i++) {
    samples[i] = data.getInt16(i * 2, Endian.little) / 32768;
  }
  return samples;
}
