import 'dart:typed_data';

import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:vi_score/data/score_store.dart';
import 'package:vi_score/game_controller.dart';
import 'package:vi_score/main.dart';
import 'package:vi_score/speech/owner_voice.dart';
import 'package:vi_score/speech/voice_controller.dart';
import 'package:vi_score/speech/voice_ports.dart';

class _SilentDevice
    implements Microphone, Speaker, BackgroundListening, VoiceSettingsStore {
  @override
  bool get isSupported => true;
  @override
  Future<bool> requestPermission() async => false;
  @override
  Future<Stream<Uint8List>> start() async => const Stream.empty();
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
  @override
  Future<void> speak(String text) async {}
  @override
  Future<VoiceSettings> load() async => const VoiceSettings();
  @override
  Future<void> save(VoiceSettings settings) async {}
}

void main() {
  sqfliteFfiInit();
  late ScoreStore store;
  late GameController game;

  Future<void> open(WidgetTester tester, List<String> players) async {
    tester.view
      ..physicalSize = const Size(1080, 2400)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      store = await ScoreStore.open(
        factory: databaseFactoryFfiNoIsolate,
        path: inMemoryDatabasePath,
      );
      game = GameController(store);
      for (final name in players) {
        await game.addPlayer(name);
      }
    });
    addTearDown(() => tester.runAsync(store.close));
    final device = _SilentDevice();
    final voice = VoiceController(
      game: game,
      microphone: device,
      speaker: device,
      background: device,
      settingsStore: device,
      loadTools: () => Future.error('không dùng'),
      loadTranscriber: (_) => Future.error('không dùng'),
    );
    await tester.pumpWidget(ViScoreApp(controller: game, voice: voice));
    await tester.pumpAndSettle();
  }

  /// Chờ kho lưu ghi xong rồi chạy hết chuyển động.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  int score(int index) => game.state.scoreOf(game.state.players[index]);
  Finder button(String label) => find.bySemanticsLabel(label);

  testWidgets('chạm nút cộng đổi một điểm', (tester) async {
    await open(tester, ['Linh', 'Nam']);
    await tester.tap(button('Cộng 1 cho Linh'));
    await settle(tester);
    expect(score(0), 1);
    expect(find.text('Linh\u00A0+1\u00A0(tổng 1)'), findsOneWidget);
  });

  testWidgets('giữ nút đếm nhanh nhưng chỉ ghi một lần', (tester) async {
    await open(tester, ['Linh', 'Nam']);
    final finger = await tester.startGesture(
      tester.getCenter(button('Trừ 1 cho Nam')),
    );
    await tester.pump(const Duration(milliseconds: 600));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(score(1), 0, reason: 'chưa thả tay thì chưa ghi');
    await finger.up();
    await settle(tester);
    expect(score(1), lessThan(-5));

    await tester.tap(button('Hoàn tác'));
    await settle(tester);
    expect(score(1), 0);
    expect(game.state.canUndo, isFalse);
  });

  testWidgets('gõ lệnh phải đoán thì hỏi lại rồi mới ghi', (tester) async {
    await open(tester, ['Linh', 'Nam']);
    await tester.tap(button('Gõ lệnh'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(CupertinoTextField), 'Lin cộng năm');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await settle(tester);
    expect(score(0), 0);
    await tester.tap(button('Đúng rồi'));
    await settle(tester);
    expect(score(0), 5);
  });

  testWidgets('hỏi "tôi" là ai, đổi lại được trong Người chơi', (tester) async {
    await open(tester, ['Linh', 'Nam']);
    await tester.tap(button('Gõ lệnh'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(CupertinoTextField), 'tôi cộng năm');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await settle(tester);
    expect(find.textContaining('là ai?', findRichText: true), findsWidgets);
    await tester.tap(button('Nam').last);
    await settle(tester);
    expect(score(1), 5);

    await tester.tap(button('Người chơi'));
    await tester.pumpAndSettle();
    expect(find.text('Tôi'), findsOneWidget);
    await tester.tap(button('Đổi tên Linh'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CupertinoSwitch));
    await settle(tester);
    expect(game.state.me?.name, 'Linh');
  });

  testWidgets('mới cài thì qua phần chào rồi tới bảng điểm', (tester) async {
    await open(tester, []);
    await tester.tap(button('Bắt đầu'));
    await tester.pumpAndSettle();
    await tester.tap(button('Tiếp tục'));
    await tester.pumpAndSettle();
    expect(find.text('Ai đang chơi?'), findsOneWidget, reason: 'cần có người');

    await tester.enterText(find.byType(CupertinoTextField), 'Linh');
    await tester.tap(button('Thêm'));
    await settle(tester);
    await tester.tap(button('Tiếp tục'));
    await tester.pumpAndSettle();
    expect(find.text('Cho app nghe bạn'), findsOneWidget);

    // Micro giả từ chối quyền: bỏ qua bước học giọng, vẫn dùng được app.
    await tester.tap(button('Tiếp tục'));
    await settle(tester);
    expect(button('Cộng 1 cho Linh'), findsOneWidget);
  });

  testWidgets('trùng tên thì báo lỗi, xoá được người chơi', (tester) async {
    await open(tester, ['Linh', 'Nam']);
    await tester.tap(button('Người chơi'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(CupertinoTextField), 'linh');
    await tester.tap(button('Thêm'));
    await settle(tester);
    expect(find.text('Đã có người chơi tên linh.'), findsOneWidget);

    await tester.tap(button('Xoá Linh'));
    await settle(tester);
    expect(game.state.players.single.name, 'Nam');
    await tester.tap(button('Xong'));
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoTextField), findsNothing);
  });

  testWidgets('màn hình nhỏ, chữ to vẫn không tràn', (tester) async {
    await open(tester, ['Nguyễn Hoàng Bảo Trân', 'Nam']);
    tester.view
      ..physicalSize = const Size(960, 1704)
      ..devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(button('Giọng của tôi'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('sáu người chơi vẫn vừa hai cột', (tester) async {
    await open(tester, ['Linh', 'Nam', 'Trang', 'Hùng', 'Mai', 'Tuấn']);
    expect(tester.takeException(), isNull);
    await tester.tap(button('Cộng 1 cho Nam'));
    await settle(tester);
    expect(score(1), 1);
  });

  test('độ to tăng theo tiếng nói, phòng yên là 0', () {
    Uint8List tone(int amplitude) => Int16List.fromList([
      for (var i = 0; i < 400; i++) i.isEven ? amplitude : -amplitude,
    ]).buffer.asUint8List();
    expect(loudness(Uint8List(0)), 0);
    expect(loudness(tone(0)), 0);
    expect(loudness(tone(60)), 0);
    expect(loudness(tone(2000)), inInclusiveRange(0.3, 0.8));
    expect(loudness(tone(20000)), 1);
  });
}
