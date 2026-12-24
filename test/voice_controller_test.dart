import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:vi_score/data/score_store.dart';
import 'package:vi_score/game_controller.dart';
import 'package:vi_score/speech/device_audio.dart';
import 'package:vi_score/speech/voice_controller.dart';
import 'package:vi_score/speech/voice_ports.dart';

class _FakeMicrophone implements Microphone {
  bool allowed = true;
  bool recording = false;

  @override
  Future<bool> requestPermission() async => allowed;

  @override
  Future<Stream<Uint8List>> start() async {
    recording = true;
    // Micro thật không tự đóng stream.
    final controller = StreamController<Uint8List>()
      ..add(Uint8List.fromList([0, 64, 0, 192]));
    return controller.stream;
  }

  @override
  Future<void> stop() async => recording = false;

  @override
  Future<void> dispose() async {}
}

class _FakeTranscriber implements Transcriber {
  _FakeTranscriber(this.names, this.text);

  final List<String> names;
  final String Function() text;
  bool disposed = false;
  Float32List? heard;

  @override
  Future<String> transcribe(Float32List samples) async {
    expect(disposed, isFalse);
    heard = samples;
    return text();
  }

  @override
  void dispose() => disposed = true;
}

class _FakeSpeaker implements Speaker {
  final spoken = <String>[];

  @override
  Future<void> speak(String text) async => spoken.add(text);

  @override
  Future<void> stop() async {}
}

void main() {
  sqfliteFfiInit();
  late ScoreStore store;
  late GameController game;
  late _FakeMicrophone microphone;
  late _FakeSpeaker speaker;
  late VoiceController voice;
  late List<_FakeTranscriber> loaded;
  var said = '';
  Object? loadError;

  setUp(() async {
    store = await ScoreStore.open(
      factory: databaseFactoryFfiNoIsolate,
      path: inMemoryDatabasePath,
    );
    game = GameController(store);
    await game.addPlayer('Linh');
    microphone = _FakeMicrophone();
    speaker = _FakeSpeaker();
    loaded = [];
    loadError = null;
    voice = VoiceController(
      game: game,
      microphone: microphone,
      speaker: speaker,
      window: const Duration(milliseconds: 30),
      loadTranscriber: (names) async {
        if (loadError case final error?) throw error;
        loaded.add(_FakeTranscriber(names, () => said));
        return loaded.last;
      },
    );
  });

  tearDown(() => store.close());

  int score() => game.state.scoreOf(game.state.players.first);

  test('nghe hết cửa sổ rồi ghi và đọc lại điểm', () async {
    said = 'linh cộng năm';
    await voice.toggle();
    expect(score(), 5);
    expect(speaker.spoken, ['Linh: 5']);
    expect(voice.note, 'Nghe được: "linh cộng năm"');
    expect(loaded.single.heard, [0.5, -0.5]);
    expect(microphone.recording, isFalse);
    expect(voice.status, VoiceStatus.idle);
  });

  test('bấm lại thì kết thúc sớm và chỉ ghi một lần', () async {
    said = 'linh cộng năm';
    final turn = voice.toggle();
    await voice.toggle();
    await turn;
    expect(score(), 5);
  });

  test('huỷ thì không ghi gì', () async {
    said = 'linh cộng năm';
    final turn = voice.toggle();
    voice.cancel();
    await turn;
    expect(score(), 0);
    expect(microphone.recording, isFalse);
    expect(voice.status, VoiceStatus.idle);
  });

  test('đổi người chơi thì nạp lại danh sách tên', () async {
    said = 'linh cộng năm';
    await voice.toggle();
    await voice.toggle();
    expect(loaded, hasLength(1));
    await game.addPlayer('Nam');
    await voice.toggle();
    expect(loaded, hasLength(2));
    expect(loaded.first.disposed, isTrue);
    expect(loaded.last.names, ['Linh', 'Nam']);
  });

  test('không có quyền micro hoặc không nạp được model', () async {
    microphone.allowed = false;
    await voice.toggle();
    expect(voice.note, 'App chưa được phép dùng micro.');

    microphone.allowed = true;
    loadError = Exception('thiếu model');
    await voice.toggle();
    expect(voice.note, 'Không nghe được, thử lại hoặc gõ lệnh.');
    expect(microphone.recording, isFalse);

    loadError = null;
    said = 'linh cộng năm';
    await voice.toggle();
    expect(score(), 5);
  });

  test('đổi ký hiệu thành lời', () {
    expect(speakable('Linh: 10, Nam: -2'), 'Linh 10, Nam âm 2');
    expect(
      speakable('Ý bạn là Linh +5, Nam -2?'),
      'Ý bạn là Linh cộng 5, Nam trừ 2?',
    );
  });
}
