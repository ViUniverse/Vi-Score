import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../command/command_parser.dart';
import '../game_controller.dart';
import 'owner_voice.dart';
import 'voice_ports.dart';
import 'wake_phrase.dart';

enum VoiceStatus {
  idle,

  /// Đang chờ một lệnh, không cần lời gọi.
  listening,
  recognizing,
}

/// Kết quả đọc một câu mẫu: [embedding] nếu dùng được, nếu không thì [error].
class SampleResult {
  const SampleResult.ok(Float32List this.embedding) : error = null;
  const SampleResult.failed(String this.error) : embedding = null;

  final Float32List? embedding;
  final String? error;
}

/// Hai cách nói lệnh:
/// - bấm nút: ghi âm tối đa [window] rồi hiểu cả đoạn;
/// - nghe suốt ván ([handsFree]): cắt từng câu, chỉ chạy câu có [wakePhrase]
///   hoặc câu nói trong lúc app đang chờ lệnh.
///
/// Cả hai đều bỏ qua giọng lạ khi [VoiceSettings.filtersVoice].
class VoiceController extends ChangeNotifier {
  VoiceController({
    required this.game,
    required this.microphone,
    required this.loadTranscriber,
    required this.loadTools,
    required this.speaker,
    required this.background,
    required this.settingsStore,
    this.onCalled,
    this.window = const Duration(seconds: 5),
    this.echoTail = const Duration(milliseconds: 300),
  });

  final GameController game;
  final Microphone microphone;
  final TranscriberLoader loadTranscriber;
  final VoiceToolsLoader loadTools;
  final Speaker speaker;
  final BackgroundListening background;
  final VoiceSettingsStore settingsStore;

  /// Báo cho người chơi biết app đã nghe lời gọi và đang chờ lệnh.
  final VoidCallback? onCalled;
  final Duration window;

  /// Khoảng bỏ qua sau khi app đọc xong, để không nghe lại tiếng của mình.
  final Duration echoTail;

  static const _minSampleSpeech = speechSampleRate;
  static const _speakTimeout = Duration(seconds: 20);

  VoiceStatus _status = VoiceStatus.idle;
  VoiceStatus get status => _status;

  bool _handsFree = false;
  bool get handsFree => _handsFree;

  /// Câu nghe được gần nhất, hoặc lý do không ghi.
  String? _note;
  String? get note => _note;

  VoiceSettings _settings = const VoiceSettings();
  VoiceSettings get settings => _settings;

  Transcriber? _transcriber;
  List<String> _loadedNames = const [];
  Future<void> _loading = Future.value();
  Future<VoiceTools>? _tools;

  Completer<void>? _finish;
  bool _cancelled = false;
  bool _disposed = false;

  StreamSubscription<Uint8List>? _stream;
  SpeechSplitter? _splitter;
  Future<void> _work = Future.value();
  bool _muted = false;
  DateTime? _windowEnd;
  Timer? _windowTimer;

  /// Đọc cài đặt và nạp sẵn model để lần nói đầu không phải chờ.
  Future<void> warmUp() async {
    _settings = await settingsStore.load();
    _notify();
    try {
      await _prepareTranscriber();
      await _prepareTools();
    } catch (e) {
      debugPrint('Chưa nạp được model giọng nói: $e');
    }
  }

  // ---- Cài đặt giọng ----

  Future<void> saveOwner(List<Float32List> samples) => _saveSettings(
    VoiceSettings(
      owner: OwnerVoice(samples),
      ownerOnly: true,
      strictness: _settings.strictness,
    ),
  );

  Future<void> deleteOwner() =>
      _saveSettings(VoiceSettings(strictness: _settings.strictness));

  Future<void> setOwnerOnly(bool value) =>
      _saveSettings(_settings.copyWith(ownerOnly: value));

  Future<void> setStrictness(Strictness value) =>
      _saveSettings(_settings.copyWith(strictness: value));

  Future<void> _saveSettings(VoiceSettings settings) async {
    _settings = settings;
    _notify();
    await settingsStore.save(settings);
  }

  /// Ghi một câu mẫu. Kết thúc khi hết [window] hoặc khi gọi [toggle].
  Future<SampleResult> captureSample() async {
    if (_status != VoiceStatus.idle || _handsFree) {
      return const SampleResult.failed('Đang bận nghe lệnh, thử lại sau.');
    }
    try {
      final audio = await _recordWindow();
      if (audio == null) return SampleResult.failed(_note ?? 'Đã dừng ghi.');
      final tools = await _prepareTools();
      final speech = _speechIn(tools, audio);
      if (speech.length < _minSampleSpeech) {
        return const SampleResult.failed(
          'Câu ngắn hoặc nhỏ quá, đọc lại cả câu nhé.',
        );
      }
      return SampleResult.ok(await tools.embed(speech));
    } catch (e, stack) {
      debugPrint('Lỗi khi ghi câu mẫu: $e\n$stack');
      return const SampleResult.failed('Không ghi được, thử lại nhé.');
    } finally {
      _set(VoiceStatus.idle, null);
    }
  }

  // ---- Bấm để nói ----

  /// Bấm lần đầu để nghe, bấm lại để kết thúc sớm. Khi đang nghe suốt ván thì
  /// bấm để nói một lệnh mà không cần lời gọi.
  Future<void> toggle() async {
    if (_handsFree) {
      if (_status == VoiceStatus.idle && !_muted) _openWindow();
      return;
    }
    switch (_status) {
      case VoiceStatus.idle:
        await _listenOnce();
      case VoiceStatus.listening:
        _endRecording();
      case VoiceStatus.recognizing:
        break;
    }
  }

  /// Bỏ lượt ghi âm đang dở.
  void cancel() {
    if (_handsFree || _status != VoiceStatus.listening) return;
    _cancelled = true;
    _endRecording();
  }

  /// App bị che: chỉ nghe tiếp nếu đang nghe suốt ván và máy cho phép.
  void onAppHidden() {
    if (!_handsFree) {
      cancel();
    } else if (!background.isSupported) {
      unawaited(stopHandsFree());
    }
  }

  void _endRecording() {
    final finish = _finish;
    if (finish != null && !finish.isCompleted) finish.complete();
  }

  Future<void> _listenOnce() async {
    try {
      final audio = await _recordWindow();
      if (audio == null) return;
      final text = audio.isEmpty
          ? ''
          : (await (await _prepareTranscriber()).transcribe(audio)).text;
      // Không có tiếng nói thì cũng không có giọng để so.
      if (!isHesitation(text) && _settings.filtersVoice) {
        final tools = await _prepareTools();
        final speech = _speechIn(tools, audio);
        if (!await _acceptVoice(speech.isEmpty ? audio : speech)) {
          _set(VoiceStatus.idle, _note);
          unawaited(speaker.speak('Không phải giọng bạn, chưa ghi gì.'));
          return;
        }
      }
      await game.runCommand(text);
      _set(VoiceStatus.idle, text.isEmpty ? null : 'Nghe được: "$text"');
      final message = game.message;
      if (message != null) unawaited(speaker.speak(message));
    } catch (e, stack) {
      debugPrint('Lỗi khi nghe lệnh: $e\n$stack');
      _set(VoiceStatus.idle, 'Không nghe được, thử lại hoặc gõ lệnh.');
    }
  }

  /// Trả về null nếu không được phép dùng micro hoặc bị huỷ.
  Future<Float32List?> _recordWindow() async {
    _cancelled = false;
    _finish = Completer();
    _set(VoiceStatus.listening, null);
    await speaker.stop();
    if (!await microphone.requestPermission()) {
      _set(VoiceStatus.idle, 'App chưa được phép dùng micro.');
      return null;
    }
    final audio = await _record();
    if (_cancelled) {
      _set(VoiceStatus.idle, null);
      return null;
    }
    _set(VoiceStatus.recognizing, null);
    return pcm16ToFloat(audio);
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
    final timer = Timer(window, _endRecording);
    // Người chơi có thể vừa thay đổi; nạp lại trong lúc đang ghi âm.
    unawaited(_prepareTranscriber().then((_) {}, onError: (_) {}));
    try {
      await Future.any([_finish!.future, closed.future]);
    } finally {
      timer.cancel();
      await microphone.stop();
      await subscription.cancel();
    }
    return bytes.takeBytes();
  }

  // ---- Nghe suốt ván ----

  Future<void> startHandsFree() async {
    if (_handsFree || _status != VoiceStatus.idle) return;
    _set(VoiceStatus.recognizing, null);
    try {
      await speaker.stop();
      if (!await microphone.requestPermission()) {
        _set(VoiceStatus.idle, 'App chưa được phép dùng micro.');
        return;
      }
      await _prepareTranscriber();
      final tools = await _prepareTools();
      _splitter ??= tools.createSplitter();
      _splitter!.reset();
      await background.start();
      final stream = await microphone.start();
      _handsFree = true;
      _muted = false;
      _stream = stream.listen(
        _onAudio,
        onError: (Object e) => _stopWithNote('Micro bị ngắt: $e'),
        onDone: () => _stopWithNote('Micro đã dừng.'),
      );
      _set(VoiceStatus.idle, null);
    } catch (e, stack) {
      debugPrint('Không bật được chế độ nghe suốt ván: $e\n$stack');
      await _releaseHandsFree();
      _set(VoiceStatus.idle, 'Không bật được chế độ nghe suốt ván.');
    }
  }

  Future<void> stopHandsFree() => _stopWithNote(null);

  Future<void> _stopWithNote(String? note) async {
    if (!_handsFree) return;
    await _releaseHandsFree();
    _set(VoiceStatus.idle, note);
  }

  Future<void> _releaseHandsFree() async {
    _handsFree = false;
    _closeWindow();
    final stream = _stream;
    _stream = null;
    for (final release in [
      microphone.stop,
      () async => stream?.cancel(),
      background.stop,
    ]) {
      try {
        await release();
      } catch (e) {
        debugPrint('Lỗi khi tắt chế độ nghe suốt ván: $e');
      }
    }
  }

  void _onAudio(Uint8List bytes) {
    if (_muted || !_handsFree) return;
    for (final speech in _splitter!.add(pcm16ToFloat(bytes))) {
      final startedAt = DateTime.now().subtract(
        Duration(
          microseconds:
              speech.length *
              Duration.microsecondsPerSecond ~/
              speechSampleRate,
        ),
      );
      final windowEnd = _windowEnd;
      final expected = windowEnd != null && startedAt.isBefore(windowEnd);
      _work = _work.then((_) => _onSpeech(speech, expected: expected));
    }
  }

  /// [expected]: câu bắt đầu trong lúc app đang chờ lệnh, nên không cần lời
  /// gọi.
  Future<void> _onSpeech(Float32List speech, {required bool expected}) async {
    if (!_handsFree) return;
    try {
      final transcriber = await _prepareTranscriber();
      final transcript = await transcriber.transcribe(speech);
      final wake = findWakePhrase(transcript);
      if (wake == null && !expected) return;
      if (wake != null && !wake.certain && !_isUnderstood(wake.command)) return;

      final command = wake?.command ?? transcript.text;
      if (wake == null && isHesitation(command)) return;
      // Chỉ so giọng từ lời gọi trở đi, vì trước đó có thể là người khác.
      final own = wake == null
          ? speech
          : Float32List.sublistView(speech, wake.start);
      if (_settings.filtersVoice && !await _acceptVoice(own)) {
        _notify();
        return;
      }
      if (!_handsFree) return;

      if (isHesitation(command)) {
        _openWindow();
        onCalled?.call();
        return;
      }
      _closeWindow();
      _set(VoiceStatus.recognizing, null);
      await game.runCommand(command);
      _set(VoiceStatus.idle, 'Nghe được: "$command"');
      await _speakMuted(game.message);
      if (_handsFree && game.pending != null) _openWindow();
    } catch (e, stack) {
      debugPrint('Lỗi khi nghe suốt ván: $e\n$stack');
      _set(VoiceStatus.idle, 'Không nghe được câu vừa rồi, nói lại nhé.');
    }
  }

  bool _isUnderstood(String command) =>
      parseCommand(command, game.state.players) is! UnclearCommand;

  /// Tắt tai trong lúc app nói, nếu không nó sẽ nghe thấy chính mình.
  Future<void> _speakMuted(String? message) async {
    if (message == null) return;
    _muted = true;
    try {
      await speaker.speak(message).timeout(_speakTimeout, onTimeout: () {});
      await Future<void>.delayed(echoTail);
    } finally {
      _splitter?.reset();
      _muted = false;
    }
  }

  void _openWindow() {
    _windowTimer?.cancel();
    _windowEnd = DateTime.now().add(window);
    _windowTimer = Timer(window, () {
      _closeWindow();
      if (_status == VoiceStatus.listening) _set(VoiceStatus.idle, _note);
    });
    _set(VoiceStatus.listening, null);
  }

  void _closeWindow() {
    _windowTimer?.cancel();
    _windowTimer = null;
    _windowEnd = null;
  }

  // ---- Dùng chung ----

  Future<bool> _acceptVoice(Float32List speech) async {
    final owner = _settings.owner!;
    final tools = await _prepareTools();
    final similarity = owner.similarity(await tools.embed(speech));
    final required = requiredSimilarity(speech.length, _settings.strictness);
    if (similarity >= required) return true;
    _note =
        'Bỏ qua giọng lạ (khớp ${_percent(similarity)}, '
        'cần ${_percent(required)}).';
    return false;
  }

  static String _percent(double x) => '${(x * 100).round().clamp(0, 100)}%';

  static Float32List _speechIn(VoiceTools tools, Float32List audio) {
    final splitter = tools.createSplitter();
    try {
      final parts = [...splitter.add(audio), ...splitter.flush()];
      final speech = Float32List(parts.fold(0, (n, part) => n + part.length));
      var offset = 0;
      for (final part in parts) {
        speech.setAll(offset, part);
        offset += part.length;
      }
      return speech;
    } finally {
      splitter.dispose();
    }
  }

  Future<VoiceTools> _prepareTools() =>
      _tools ??= loadTools().onError((Object e, StackTrace s) {
        _tools = null;
        return Future.error(e, s);
      });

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
    _status = status;
    _note = note;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    cancel();
    _disposed = true;
    unawaited(
      _releaseHandsFree().then((_) => _work).then((_) => _loading).then((_) {
        _transcriber?.dispose();
        _splitter?.dispose();
        return microphone.dispose();
      }),
    );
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
