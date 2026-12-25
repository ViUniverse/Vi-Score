import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../command/command_parser.dart';
import '../game_controller.dart';
import 'owner_voice.dart';
import 'room_simulation.dart';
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
  const SampleResult.ok(Float32List this.embedding, {required this.rooms})
    : error = null;
  const SampleResult.failed(String this.error)
    : embedding = null,
      rooms = const [];

  final Float32List? embedding;

  /// Dấu giọng của câu này khi nghe từ xa, mỗi kiểu phòng một cái.
  final List<Float32List> rooms;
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
    this.liveInterval = const Duration(milliseconds: 250),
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

  /// Nghỉ giữa hai lần chép chữ trong lúc người chơi còn đang nói.
  final Duration liveInterval;

  static const _minSampleSpeech = speechSampleRate;

  /// Câu mẫu dài hơn câu lệnh nên được đọc lâu hơn.
  static const _sampleWindow = Duration(seconds: 8);

  /// Bấm để nói: đã nghe đủ một lệnh mà im thêm chừng này thì tự kết thúc.
  static const _settled = speechSampleRate * 6 ~/ 5;

  /// Nghe suốt ván: quá chừng này mà chưa thấy lời gọi thì thôi chép trực tiếp
  /// cho đỡ tốn pin. Cả câu vẫn được xét khi nói xong.
  static const _liveSearch = speechSampleRate * 4;
  static const _speakTimeout = Duration(seconds: 20);

  VoiceStatus _status = VoiceStatus.idle;
  VoiceStatus get status => _status;

  bool _handsFree = false;
  bool get handsFree => _handsFree;

  /// Độ to của tiếng đang nghe, từ 0 đến 1, để màn hình phản ứng theo giọng.
  ValueListenable<double> get level => _level;
  final _level = ValueNotifier<double>(0);

  /// Chữ nghe được tới lúc này của lệnh đang nói. Có thể còn đổi.
  String _heard = '';
  String get heard => _heard;

  /// Đã nhận ra lời gọi khi câu còn chưa nói xong.
  bool _called = false;

  /// Số câu đã cắt xong đang chờ xử lý.
  int _queued = 0;

  /// Câu nghe được gần nhất, hoặc lý do không ghi.
  String? _note;
  String? get note => _note;

  VoiceSettings _settings = const VoiceSettings();
  VoiceSettings get settings => _settings;

  Transcriber? _transcriber;
  List<String> _loadedNames = const [];
  Future<void> _busy = Future.value();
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

  Future<bool> requestMicrophone() => microphone.requestPermission();

  // ---- Cài đặt giọng ----

  Future<void> saveOwner(OwnerVoice owner) => _saveSettings(
    VoiceSettings(
      owner: owner,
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

  /// Ghi một câu mẫu. Kết thúc khi hết [_sampleWindow] hoặc khi gọi [toggle].
  Future<SampleResult> captureSample() async {
    if (_status != VoiceStatus.idle || _handsFree) {
      return const SampleResult.failed('Đang bận nghe lệnh, thử lại sau.');
    }
    try {
      final audio = await _recordWindow(limit: _sampleWindow);
      if (audio == null) return SampleResult.failed(_note ?? 'Đã dừng ghi.');
      final tools = await _prepareTools();
      final speech = _speechIn(tools, audio);
      if (speech.length < _minSampleSpeech) {
        return const SampleResult.failed(
          'Câu ngắn hoặc nhỏ quá, đọc lại cả câu nhé.',
        );
      }
      return SampleResult.ok(
        await tools.embed(speech),
        rooms: [
          for (final heard in simulateRooms(speech)) await tools.embed(heard),
        ],
      );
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
      final audio = await _recordWindow(live: true);
      if (audio == null) return;
      final text = audio.isEmpty ? '' : (await _transcribe(audio)).text;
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
      await game.runCommand(text, ownVoice: _settings.filtersVoice);
      _set(VoiceStatus.idle, text.isEmpty ? null : 'Nghe được: "$text"');
      final message = game.message;
      if (message != null) unawaited(speaker.speak(message));
    } catch (e, stack) {
      debugPrint('Lỗi khi nghe lệnh: $e\n$stack');
      _set(VoiceStatus.idle, 'Không nghe được, thử lại hoặc gõ lệnh.');
    }
  }

  /// Trả về null nếu không được phép dùng micro hoặc bị huỷ.
  Future<Float32List?> _recordWindow({
    bool live = false,
    Duration? limit,
  }) async {
    _cancelled = false;
    _finish = Completer();
    _set(VoiceStatus.listening, null);
    await speaker.stop();
    if (!await microphone.requestPermission()) {
      _set(VoiceStatus.idle, 'App chưa được phép dùng micro.');
      return null;
    }
    final audio = await _record(live: live, limit: limit ?? window);
    if (_cancelled) {
      _set(VoiceStatus.idle, null);
      return null;
    }
    _set(VoiceStatus.recognizing, null);
    return pcm16ToFloat(audio);
  }

  Future<Uint8List> _record({
    required bool live,
    required Duration limit,
  }) async {
    final bytes = BytesBuilder(copy: false);
    final stream = await microphone.start();
    final closed = Completer<void>();
    final subscription = stream.listen(
      (chunk) {
        bytes.add(chunk);
        _setLevel(loudness(chunk));
      },
      onError: (Object e, StackTrace s) {
        if (!closed.isCompleted) closed.completeError(e, s);
      },
      onDone: () {
        if (!closed.isCompleted) closed.complete();
      },
    );
    final timer = Timer(limit, _endRecording);
    // Người chơi có thể vừa thay đổi; nạp lại trong lúc đang ghi âm.
    unawaited(_prepareTranscriber().onError((_, _) {}));
    var recording = true;
    if (live) {
      unawaited(
        _transcribeLive(
          isActive: () => recording,
          audio: () => pcm16ToFloat(bytes.toBytes()),
          onText: _endWhenSettled(),
        ),
      );
    }
    try {
      await Future.any([_finish!.future, closed.future]);
    } finally {
      recording = false;
      timer.cancel();
      await microphone.stop();
      await subscription.cancel();
    }
    return bytes.takeBytes();
  }

  /// Hiện chữ đang nghe, và kết thúc sớm khi lệnh đã đủ mà không ai nói thêm.
  void Function(Transcript, int) _endWhenSettled() {
    var since = 0;
    return (transcript, length) {
      if (transcript.text != _heard) {
        since = length;
        _setHeard(isHesitation(transcript.text) ? '' : transcript.text);
      } else if (length - since >= _settled && game.understands(_heard)) {
        _endRecording();
      }
    };
  }

  /// Model chỉ nhận cả đoạn, nên trong lúc nói thì chép lại từ đầu câu liên
  /// tục, lần sau bắt đầu khi lần trước xong. [audio] trả về null nếu chưa có
  /// gì để chép.
  Future<void> _transcribeLive({
    required bool Function() isActive,
    required Float32List? Function() audio,
    required void Function(Transcript transcript, int length) onText,
  }) async {
    var done = 0;
    while (true) {
      await Future<void>.delayed(liveInterval);
      if (!isActive()) return;
      final samples = audio();
      if (samples == null) {
        done = 0;
        continue;
      }
      if (samples.length < done) done = 0;
      if (samples.length - done < speechSampleRate ~/ 5) continue;
      done = samples.length;
      try {
        final transcript = await _transcribe(samples);
        if (isActive()) onText(transcript, samples.length);
      } catch (e) {
        // Chữ tạm chỉ để xem, câu đầy đủ vẫn được chép khi nói xong.
        debugPrint('Không chép trực tiếp được: $e');
      }
    }
  }

  void _setHeard(String text) {
    if (text == _heard) return;
    _heard = text;
    _notify();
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
      final session = _stream;
      unawaited(
        _transcribeLive(
          isActive: () => _handsFree && identical(_stream, session),
          audio: _currentSpeech,
          onText: (transcript, _) => _onLiveText(transcript),
        ),
      );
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
    _called = false;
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

  /// Câu đang nói dở, nếu đáng chép trực tiếp.
  Float32List? _currentSpeech() {
    if (_muted || _queued > 0) return null;
    final speech = _splitter!.current;
    if (speech == null) {
      // Tiếng động ngắn quá nên không thành câu.
      _endCall();
      return null;
    }
    final waiting = _called || _windowEnd != null;
    return waiting || speech.length <= _liveSearch ? speech : null;
  }

  void _onLiveText(Transcript transcript) {
    if (_muted || _queued > 0) return;
    final wake = findWakePhrase(transcript);
    if (wake != null && wake.certain) {
      if (!_called && _windowEnd == null) {
        _called = true;
        _set(VoiceStatus.listening, null);
        onCalled?.call();
      }
      _setHeard(wake.command);
    } else if (_windowEnd != null && !isHesitation(transcript.text)) {
      _setHeard(transcript.text);
    }
  }

  /// Câu có lời gọi đã xong hoặc hoá ra không phải lời gọi.
  void _endCall() {
    if (!_called) return;
    _called = false;
    if (_windowEnd == null && _status == VoiceStatus.listening) {
      _set(VoiceStatus.idle, _note);
    }
  }

  void _onAudio(Uint8List bytes) {
    if (_muted || !_handsFree) return;
    _setLevel(loudness(bytes));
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
      _queued++;
      _work = _work.then((_) async {
        await _onSpeech(speech, expected: expected);
        _queued--;
        _endCall();
      });
    }
  }

  /// [expected]: câu bắt đầu trong lúc app đang chờ lệnh, nên không cần lời
  /// gọi.
  Future<void> _onSpeech(Float32List speech, {required bool expected}) async {
    if (!_handsFree) return;
    try {
      final transcript = await _transcribe(speech);
      final wake = findWakePhrase(transcript);
      if (wake == null && !expected) return;
      if (wake != null &&
          !wake.certain &&
          !game.understandsClearly(wake.command)) {
        return;
      }

      final command = wake?.command ?? transcript.text;
      if (isHesitation(command)) {
        // Chỉ gọi mà chưa ra lệnh thì ngắn quá, so giọng hay sai. Cứ chờ lệnh,
        // giọng sẽ được so ở câu lệnh đó.
        if (wake == null) return;
        final alreadyTold = _called;
        _openWindow();
        if (!alreadyTold) onCalled?.call();
        return;
      }
      // Chỉ so giọng từ lời gọi trở đi, vì trước đó có thể là người khác.
      final own = wake == null
          ? speech
          : Float32List.sublistView(speech, wake.start);
      if (_settings.filtersVoice && !await _acceptVoice(own)) {
        _notify();
        return;
      }
      if (!_handsFree) return;

      _closeWindow();
      _set(VoiceStatus.recognizing, null);
      await game.runCommand(command, ownVoice: _settings.filtersVoice);
      _set(VoiceStatus.idle, 'Nghe được: "$command"');
      await _speakMuted(game.message);
      if (_handsFree && game.awaitsReply) _openWindow();
    } catch (e, stack) {
      debugPrint('Lỗi khi nghe suốt ván: $e\n$stack');
      _set(VoiceStatus.idle, 'Không nghe được câu vừa rồi, nói lại nhé.');
    }
  }

  /// Tắt tai trong lúc app nói, nếu không nó sẽ nghe thấy chính mình.
  Future<void> _speakMuted(String? message) async {
    if (message == null) return;
    _muted = true;
    _setLevel(0);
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

  Future<Transcript> _transcribe(Float32List audio) =>
      _withTranscriber((transcriber) => transcriber.transcribe(audio));

  Future<void> _prepareTranscriber() => _withTranscriber((_) async {});

  /// Từng việc một: đổi người chơi thì model cũ bị huỷ, nên không được huỷ khi
  /// còn đang chép.
  Future<T> _withTranscriber<T>(
    Future<T> Function(Transcriber transcriber) use,
  ) async {
    final previous = _busy;
    final done = Completer<void>();
    _busy = done.future;
    await previous;
    try {
      return await use(await _currentTranscriber());
    } finally {
      done.complete();
    }
  }

  /// Model nạp cùng tên những người chơi hiện tại.
  Future<Transcriber> _currentTranscriber() async {
    final names = [for (final p in game.state.players) p.name];
    final current = _transcriber;
    if (current != null && listEquals(names, _loadedNames)) return current;
    final next = await loadTranscriber(names);
    current?.dispose();
    _transcriber = null;
    if (_disposed) {
      next.dispose();
      throw StateError('VoiceController đã đóng');
    }
    _loadedNames = names;
    return _transcriber = next;
  }

  void _set(VoiceStatus status, String? note) {
    // Bắt đầu nghe thì bỏ chữ cũ; đang xử lý thì giữ lại câu vừa nghe.
    if (status != VoiceStatus.recognizing) _heard = '';
    _status = status;
    _note = note;
    if (!_handsFree && status != VoiceStatus.listening) _setLevel(0);
    _notify();
  }

  void _setLevel(double level) {
    if (!_disposed) _level.value = level;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    cancel();
    _disposed = true;
    unawaited(
      _releaseHandsFree().then((_) => _work).then((_) => _busy).then((_) {
        _transcriber?.dispose();
        _splitter?.dispose();
        _level.dispose();
        return microphone.dispose();
      }),
    );
    super.dispose();
  }
}

/// Độ to của một đoạn PCM 16 bit: 0 là phòng yên, 1 là nói to sát máy.
///
/// Làm tròn theo bậc 0,05 để tiếng ồn đều không làm màn hình vẽ lại liên tục.
double loudness(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  final count = bytes.length ~/ 2;
  if (count == 0) return 0;
  var sum = 0.0;
  for (var i = 0; i < count; i++) {
    final sample = data.getInt16(i * 2, Endian.little) / 32768;
    sum += sample * sample;
  }
  if (sum == 0) return 0;
  const quiet = -45.0, loud = -12.0;
  final decibels = 10 * math.log(sum / count) / math.ln10;
  final level = ((decibels - quiet) / (loud - quiet)).clamp(0.0, 1.0);
  return (level * 20).round() / 20;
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
