import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:vi_score/data/score_store.dart';
import 'package:vi_score/game_controller.dart';
import 'package:vi_score/speech/device_audio.dart';
import 'package:vi_score/speech/owner_voice.dart';
import 'package:vi_score/speech/speech_recognizer.dart';
import 'package:vi_score/speech/voice_controller.dart';
import 'package:vi_score/speech/voice_ports.dart';
import 'package:vi_score/speech/wake_phrase.dart';

// Âm thanh giả: mẫu đầu là số thứ tự câu trong [_said], mẫu thứ hai là người
// nói (1 là chủ, 2 là người khác), rồi đủ mẫu để dài hơn một giây.
final _said = <String>[];

Uint8List _utterance(String text, {bool owner = true}) {
  _said.add(text);
  final pcm = Int16List(speechSampleRate * 3 ~/ 2)
    ..[0] = _said.length - 1
    ..[1] = owner ? 1 : 2;
  return pcm.buffer.asUint8List();
}

int _pcm(double sample) => (sample * 32768).round();

class _FakeMicrophone implements Microphone {
  bool allowed = true;
  bool recording = false;
  Uint8List? next;
  late StreamController<Uint8List> audio;

  @override
  Future<bool> requestPermission() async => allowed;

  @override
  Future<Stream<Uint8List>> start() async {
    recording = true;
    // Micro thật không tự đóng stream.
    audio = StreamController<Uint8List>();
    if (next case final bytes?) audio.add(bytes);
    return audio.stream;
  }

  @override
  Future<void> stop() async => recording = false;

  @override
  Future<void> dispose() async {}
}

class _FakeTranscriber implements Transcriber {
  _FakeTranscriber(this.names);

  final List<String> names;
  bool disposed = false;

  @override
  Future<Transcript> transcribe(Float32List samples) async {
    expect(disposed, isFalse);
    final text = _said[_pcm(samples[0])];
    return Transcript([
      for (final word in text.split(' '))
        if (word.isNotEmpty) SpokenWord(word, 0),
    ]);
  }

  @override
  void dispose() => disposed = true;
}

/// Câu đang nói dở mà bộ cắt câu giả trả về.
Float32List? _speaking;

class _FakeSplitter implements SpeechSplitter {
  @override
  List<Float32List> add(Float32List samples) => [samples];
  @override
  Float32List? get current => _speaking;
  @override
  List<Float32List> flush() => [];
  @override
  void reset() {}
  @override
  void dispose() {}
}

class _FakeTools implements VoiceTools {
  @override
  Future<Float32List> embed(Float32List speech) async =>
      Float32List.fromList(_pcm(speech[1]) == 1 ? [1, 0] : [0, 1]);

  @override
  SpeechSplitter createSplitter() => _FakeSplitter();
}

class _FakeSpeaker implements Speaker {
  final spoken = <String>[];
  Completer<void>? hold;

  @override
  Future<void> speak(String text) async {
    spoken.add(text);
    await hold?.future;
  }

  @override
  Future<void> stop() async {}
}

class _FakeBackground implements BackgroundListening {
  bool running = false;
  bool fails = false;

  @override
  bool isSupported = true;

  @override
  Future<void> start() async {
    if (fails) throw Exception('không cho chạy nền');
    running = true;
  }

  @override
  Future<void> stop() async => running = false;
}

class _MemorySettings implements VoiceSettingsStore {
  VoiceSettings value = const VoiceSettings();

  @override
  Future<VoiceSettings> load() async => value;

  @override
  Future<void> save(VoiceSettings settings) async => value = settings;
}

void main() {
  sqfliteFfiInit();
  late ScoreStore store;
  late GameController game;
  late _FakeMicrophone microphone;
  late _FakeSpeaker speaker;
  late _FakeBackground background;
  late _MemorySettings settings;
  late VoiceController voice;
  late List<_FakeTranscriber> loaded;
  late int called;
  Object? loadError;

  setUp(() async {
    _said.clear();
    _speaking = null;
    store = await ScoreStore.open(
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
    game = GameController(store);
    await game.addPlayer('Linh');
    microphone = _FakeMicrophone();
    speaker = _FakeSpeaker();
    background = _FakeBackground();
    settings = _MemorySettings();
    loaded = [];
    called = 0;
    loadError = null;
    voice = VoiceController(
      game: game,
      microphone: microphone,
      speaker: speaker,
      background: background,
      settingsStore: settings,
      onCalled: () => called++,
      window: const Duration(milliseconds: 80),
      echoTail: Duration.zero,
      liveInterval: const Duration(milliseconds: 5),
      loadTools: () async => _FakeTools(),
      loadTranscriber: (names) async {
        if (loadError case final error?) throw error;
        loaded.add(_FakeTranscriber(names));
        return loaded.last;
      },
    );
  });

  tearDown(() => store.close());

  int score() => game.state.scoreOf(game.state.players.first);
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 30));
  Future<void> learnOwner() => voice.saveOwner(
    OwnerVoice([
      Float32List.fromList([1, 0]),
    ]),
  );

  Future<void> press(String text, {bool owner = true}) {
    microphone.next = _utterance(text, owner: owner);
    return voice.toggle();
  }

  Future<void> say(String text, {bool owner = true}) async {
    microphone.audio.add(_utterance(text, owner: owner));
    await settle();
  }

  group('bấm để nói', () {
    test('nghe hết cửa sổ rồi ghi và đọc lại điểm', () async {
      await press('linh cộng năm');
      expect(score(), 5);
      expect(speaker.spoken, ['Linh +5 (tổng 5)']);
      expect(voice.note, 'Nghe được: "linh cộng năm"');
      expect(microphone.recording, isFalse);
      expect(voice.status, VoiceStatus.idle);
    });

    test('bấm lại thì kết thúc sớm và chỉ ghi một lần', () async {
      final turn = press('linh cộng năm');
      await voice.toggle();
      await turn;
      expect(score(), 5);
    });

    test('hiện chữ trong lúc nói, đủ lệnh thì tự kết thúc', () async {
      final turn = press('linh cộng năm');
      await settle();
      expect(voice.status, VoiceStatus.listening);
      expect(voice.heard, 'linh cộng năm');
      expect(score(), 0, reason: 'chữ tạm thì chưa ghi');

      microphone.audio.add(Uint8List(speechSampleRate * 3));
      await settle();
      expect(voice.status, VoiceStatus.idle);
      await turn;
      expect(score(), 5);
      expect(voice.heard, isEmpty);
    });

    test('huỷ thì không ghi gì', () async {
      final turn = press('linh cộng năm');
      voice.onAppHidden();
      await turn;
      expect(score(), 0);
      expect(microphone.recording, isFalse);
      expect(voice.status, VoiceStatus.idle);
    });

    test('đổi người chơi thì nạp lại danh sách tên', () async {
      await press('linh cộng năm');
      await press('linh cộng năm');
      expect(loaded, hasLength(1));
      await game.addPlayer('Nam');
      await press('linh cộng năm');
      expect(loaded, hasLength(2));
      expect(loaded.first.disposed, isTrue);
      expect(loaded.last.names, ['Linh', 'Nam']);
    });

    test('không có quyền micro hoặc không nạp được model', () async {
      microphone.allowed = false;
      await press('linh cộng năm');
      expect(voice.note, 'App chưa được phép dùng micro.');

      microphone.allowed = true;
      loadError = Exception('thiếu model');
      await press('linh cộng năm');
      expect(voice.note, 'Không nghe được, thử lại hoặc gõ lệnh.');
      expect(microphone.recording, isFalse);

      loadError = null;
      await press('linh cộng năm');
      expect(score(), 5);
    });

    test('chỉ nghe giọng chủ khi đã bật', () async {
      await learnOwner();
      await press('linh cộng năm', owner: false);
      expect(score(), 0);
      expect(voice.note, startsWith('Bỏ qua giọng lạ'));
      await press('linh cộng năm');
      expect(score(), 5);
      await voice.setOwnerOnly(false);
      await press('linh cộng năm', owner: false);
      expect(score(), 10);
    });
  });

  test('ghi câu mẫu', () async {
    microphone.next = _utterance('ghi điểm');
    final capture = voice.captureSample();
    await settle();
    await voice.toggle();
    final sample = await capture;
    expect(sample.embedding, [1, 0]);
    expect(sample.rooms, hasLength(2));
    microphone.next = Uint8List(100);
    final short = voice.captureSample();
    await settle();
    await voice.toggle();
    expect((await short).error, startsWith('Câu ngắn'));
    microphone.allowed = false;
    expect(
      (await voice.captureSample()).error,
      'App chưa được phép dùng micro.',
    );
    expect(voice.status, VoiceStatus.idle);
  });

  group('nghe suốt ván', () {
    setUp(() => voice.startHandsFree());
    tearDown(() => voice.stopHandsFree());

    test('chỉ ghi câu có lời gọi', () async {
      expect(background.running, isTrue);
      await say('linh cộng năm');
      expect(score(), 0);
      await say('đánh đi ghi điểm linh cộng năm');
      expect(score(), 5);
      expect(speaker.spoken, ['Linh +5 (tổng 5)']);
    });

    Float32List speaking(String text) => pcm16ToFloat(_utterance(text));

    test('nhận ra lời gọi khi câu chưa nói xong', () async {
      _speaking = speaking('hôm nay ăn gì');
      await settle();
      expect(voice.status, VoiceStatus.idle);
      expect(voice.heard, isEmpty, reason: 'không hiện chuyện riêng');

      _speaking = null;
      await settle();
      _speaking = speaking('ghi điểm linh cộng');
      await settle();
      expect(called, 1);
      expect(voice.status, VoiceStatus.listening);
      expect(voice.heard, 'linh cộng');

      _speaking = null;
      await say('ghi điểm linh cộng năm');
      expect(called, 1);
      expect(score(), 5);
      expect(voice.status, VoiceStatus.idle);
    });

    test('câu đầy đủ hoá ra không có lời gọi thì không ghi', () async {
      _speaking = speaking('ghi điểm');
      await settle();
      expect(voice.status, VoiceStatus.listening);
      _speaking = null;
      await say('linh cộng năm');
      expect(score(), 0);
      expect(voice.status, VoiceStatus.idle);
    });

    test('gọi trước, nói lệnh sau, hết hạn thì thôi', () async {
      await say('ghi điểm');
      expect(called, 1);
      expect(voice.status, VoiceStatus.listening);
      await say('linh cộng năm');
      expect(score(), 5);
      await say('linh cộng năm');
      expect(score(), 5);

      await say('ghi điểm');
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(voice.status, VoiceStatus.idle);
    });

    test('hỏi lại thì trả lời không cần gọi', () async {
      await say('ghi điểm lin cộng năm');
      expect(game.pending, isNotNull);
      await say('đúng rồi');
      expect(score(), 5);
    });

    test('thiếu số thì chờ nói nốt, không cần gọi lại', () async {
      await say('ghi điểm linh cộng');
      expect(voice.status, VoiceStatus.listening);
      await say('bảy');
      expect(score(), 7);
    });

    test('"tôi" chắc chắn là chủ máy khi app chỉ nghe giọng chủ', () async {
      await game.chooseMe(game.state.players.first);
      await say('ghi điểm cộng cho tôi năm điểm');
      expect(score(), 0);
      expect(game.pending, isNotNull);
      await say('không phải');
      await learnOwner();
      await say('ghi điểm cộng cho tôi năm điểm');
      expect(score(), 5);
    });

    test('bỏ qua giọng lạ, kể cả lúc đang chờ lệnh', () async {
      await learnOwner();
      await say('ghi điểm linh cộng năm', owner: false);
      expect(score(), 0);
      expect(speaker.spoken, isEmpty);
      await say('ghi điểm');
      await say('linh cộng chín', owner: false);
      await say('linh cộng năm');
      expect(score(), 5);
    });

    test('câu thường nghe giống lời gọi thì im lặng', () async {
      await say('ai ghi điểm đấy');
      expect(called, 0);
      expect(speaker.spoken, isEmpty);
      await say('đánh dv điểm linh cộng năm');
      expect(score(), 5);
      await say('ghi điểm cho linh năm điểm');
      expect(score(), 10);
    });

    test('không nghe chính tiếng mình', () async {
      speaker.hold = Completer();
      await say('ghi điểm linh cộng năm');
      await say('ghi điểm linh cộng năm');
      expect(score(), 5);
      speaker.hold!.complete();
      speaker.hold = null;
      await settle();
      await say('ghi điểm linh cộng năm');
      expect(score(), 10);
    });

    test('bấm nút thì nói luôn không cần gọi', () async {
      await voice.toggle();
      await say('linh cộng năm');
      expect(score(), 5);
    });

    test('app bị che thì nghe tiếp chỉ khi máy hỗ trợ', () async {
      voice.onAppHidden();
      await settle();
      expect(voice.handsFree, isTrue);
      background.isSupported = false;
      voice.onAppHidden();
      await settle();
      expect(voice.handsFree, isFalse);
      expect(microphone.recording, isFalse);
      expect(background.running, isFalse);
    });

    test('micro bị ngắt thì tắt hẳn và báo', () async {
      unawaited(microphone.audio.close());
      await settle();
      expect(voice.handsFree, isFalse);
      expect(voice.note, 'Micro đã dừng.');
      expect(background.running, isFalse);
    });
  });

  test('không bật được dịch vụ nền thì trả lại micro', () async {
    background.fails = true;
    await voice.startHandsFree();
    expect(voice.handsFree, isFalse);
    expect(voice.status, VoiceStatus.idle);
    expect(microphone.recording, isFalse);
  });

  group('lời gọi', () {
    WakeMatch? find(String text) => findWakePhrase(
      Transcript([for (final w in text.split(' ')) SpokenWord(w, 0)]),
    );
    String? command(String text) => find(text)?.command;
    bool certain(String text) => find(text)!.certain;

    test('nhận và không nhận', () {
      expect(command('ghi điểm linh cộng năm'), 'linh cộng năm');
      expect(command('ghi điểm'), '');
      expect(command('đánh dv điểm linh cộng năm'), 'linh cộng năm');
      expect(command('tổng điểm'), isNull);
      expect(command('ghi cho nam năm điểm'), isNull);
      expect(certain('ờ ghi điểm'), isTrue);
      expect(certain('ai ghi điểm đấy'), isFalse);
      expect(certain('di điểm đi'), isFalse);
    });
  });

  test('ghép mảnh từ và lấy vị trí', () {
    final words = joinTokens(
      [' BẢNG', ' ', 'Đ', 'IỂM'],
      [0.5, 1, 1, 1.1],
    ).words;
    expect(words.map((w) => w.text), ['bảng', 'điểm']);
    expect(words.map((w) => w.start), [0, 8000]);
  });

  test('câu ngắn đòi độ giống thấp hơn', () {
    double at(double seconds, [Strictness s = Strictness.normal]) =>
        requiredSimilarity((seconds * speechSampleRate).round(), s);
    expect(at(0.3), at(1));
    expect(at(1), lessThan(at(1.5)));
    expect(at(1.5), lessThan(at(2)));
    expect(at(2), at(5));
    expect(at(2, Strictness.easy), lessThan(at(2)));
    expect(at(2, Strictness.strict), greaterThan(at(2)));
  });

  test('lưu và đọc lại cài đặt giọng, file hỏng thì về mặc định', () async {
    final dir = await Directory.systemTemp.createTemp('vi_score');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/voice.json');
    final store = FileVoiceSettingsStore(() async => file);
    expect((await store.load()).owner, isNull);
    await store.save(
      VoiceSettings(
        owner: OwnerVoice(
          [
            Float32List.fromList([3, 4]),
          ],
          rooms: [
            [
              Float32List.fromList([4, -3]),
            ],
          ],
        ),
        ownerOnly: true,
        strictness: Strictness.strict,
      ),
    );
    final loaded = await store.load();
    expect(loaded.filtersVoice, isTrue);
    expect(loaded.strictness, Strictness.strict);
    expect(
      loaded.owner!.similarity(Float32List.fromList([6, 8])),
      closeTo(1, 1e-6),
    );
    // Khớp với cảnh nghe từ xa cũng được tính.
    expect(
      loaded.owner!.similarity(Float32List.fromList([8, -6])),
      closeTo(1, 1e-6),
    );
    // File của bản cũ chưa có phần nghe từ xa.
    await file.writeAsString(
      '{"model":"$speakerModelId","samples":[[3,4]],'
      '"ownerOnly":true,"strictness":"normal"}',
    );
    final old = await store.load();
    expect(old.filtersVoice, isTrue);
    expect(old.owner!.rooms, isEmpty);
    await file.writeAsString('{hỏng');
    expect((await store.load()).filtersVoice, isFalse);
  });

  test('đổi ký hiệu thành lời', () {
    expect(speakable('Linh: 10, Nam: -2'), 'Linh 10, Nam âm 2');
    expect(
      speakable('Linh +5 (tổng 5), Nam -2 (tổng -2)'),
      'Linh cộng 5, tổng 5, Nam trừ 2, tổng âm 2',
    );
    expect(
      speakable('Ý bạn là Linh +5, Nam -2?'),
      'Ý bạn là Linh cộng 5, Nam trừ 2?',
    );
  });
}
