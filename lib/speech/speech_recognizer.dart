import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sherpa_onnx/sherpa_onnx.dart';

import '../command/vietnamese_text.dart';
import 'voice_ports.dart';

// Không thêm các từ chỉ số: khi thử, ưu tiên chúng làm model tự thêm số, ví dụ
// "một trăm" thành "một trăm mười".
const _commandWords = [
  'CỘNG',
  'TRỪ',
  'HOÀN TÁC',
  'TỔNG ĐIỂM',
  'VÁN MỚI',
  'BẢNG ĐIỂM ƠI',
];

const _commandScore = 1.0;
const _nameScore = 2.0;

/// Nhận dạng tiếng Việt ngay trên máy bằng Zipformer.
///
/// Danh sách từ ưu tiên được nạp cùng model, nên đổi người chơi thì phải tạo
/// lại đối tượng này.
class SpeechRecognizer implements Transcriber {
  SpeechRecognizer._(this._recognizer, this._nativeLibraryPath);

  final OfflineRecognizer _recognizer;
  final String? _nativeLibraryPath;

  /// [modelDir] chứa các file của `assets/speech`. File từ ưu tiên được ghi vào
  /// [workDir]. [nativeLibraryPath] chỉ dùng khi chạy ngoài app.
  static Future<SpeechRecognizer> load({
    required String modelDir,
    required String workDir,
    required Iterable<String> playerNames,
    String? nativeLibraryPath,
  }) async {
    final hotwords = File(p.join(workDir, 'hotwords.txt'));
    final alphabet = await _alphabet(File(p.join(modelDir, 'tokens.txt')));
    await hotwords.writeAsString(
      [
        for (final word in _commandWords) '$word :$_commandScore\n',
        for (final name in _hotwordNames(playerNames, alphabet))
          '$name :$_nameScore\n',
      ].join(),
      flush: true,
    );
    final config = OfflineRecognizerConfig(
      model: OfflineModelConfig(
        transducer: OfflineTransducerModelConfig(
          encoder: p.join(modelDir, 'encoder.int8.onnx'),
          decoder: p.join(modelDir, 'decoder.onnx'),
          joiner: p.join(modelDir, 'joiner.int8.onnx'),
        ),
        tokens: p.join(modelDir, 'tokens.txt'),
        modelingUnit: 'bpe',
        bpeVocab: p.join(modelDir, 'bpe.vocab'),
        numThreads: 2,
        debug: false,
      ),
      decodingMethod: 'modified_beam_search',
      hotwordsFile: hotwords.path,
      hotwordsScore: _commandScore,
    );
    final address = await Isolate.run(() {
      initBindings(nativeLibraryPath);
      return OfflineRecognizer(config).ptr.address;
    });
    initBindings(nativeLibraryPath);
    return SpeechRecognizer._(
      OfflineRecognizer.fromPtr(
        ptr: Pointer.fromAddress(address),
        config: config,
      ),
      nativeLibraryPath,
    );
  }

  /// Các chữ cái model biết.
  static Future<Set<String>> _alphabet(File tokens) async => {
    for (final line in await tokens.readAsLines())
      if (line.split(' ').first case final token when token.length == 1) token,
  };

  /// Chỉ giữ tên viết được bằng [alphabet]: một tên lạ làm sherpa-onnx bỏ toàn
  /// bộ danh sách ưu tiên.
  static Set<String> _hotwordNames(
    Iterable<String> names,
    Set<String> alphabet,
  ) => {
    for (final name in names.map((n) => normalize(n).toUpperCase()))
      if (name.isNotEmpty &&
          name.split('').every((c) => c == ' ' || alphabet.contains(c)))
        name,
  };

  /// Chép lại [samples] (mono, 16 kHz, từ -1 đến 1) thành các từ chữ thường.
  @override
  Future<Transcript> transcribe(Float32List samples) {
    final address = _recognizer.ptr.address;
    final config = _recognizer.config;
    final libraryPath = _nativeLibraryPath;
    // Con trỏ dùng chung được giữa các isolate, còn bindings thì không.
    return Isolate.run(() {
      initBindings(libraryPath);
      final recognizer = OfflineRecognizer.fromPtr(
        ptr: Pointer.fromAddress(address),
        config: config,
      );
      final stream = recognizer.createStream();
      try {
        stream.acceptWaveform(
          samples: padWithSilence(samples),
          sampleRate: speechSampleRate,
        );
        recognizer.decode(stream);
        final result = recognizer.getResult(stream);
        return joinTokens(result.tokens, result.timestamps);
      } finally {
        stream.free();
      }
    });
  }

  @override
  void dispose() => _recognizer.free();
}

const _padding = speechSampleRate ~/ 2;

/// Ghép các mảnh từ của model thành từ. Mảnh mở đầu một từ có dấu cách hoặc
/// "▁" ở trước. [timestamps] tính bằng giây trên âm thanh đã thêm im lặng.
Transcript joinTokens(List<String> tokens, List<double> timestamps) {
  final words = <SpokenWord>[];
  for (var i = 0; i < tokens.length; i++) {
    final startsWord = tokens[i].startsWith(RegExp('[ ▁]'));
    final piece = tokens[i].replaceAll(RegExp('[ ▁]'), '');
    if (startsWord || words.isEmpty) {
      final start = (timestamps[i] * speechSampleRate).round() - _padding;
      words.add(SpokenWord(piece, start < 0 ? 0 : start));
    } else {
      final last = words.removeLast();
      words.add(SpokenWord(last.text + piece, last.start));
    }
  }
  return Transcript([
    for (final word in words)
      if (word.text.isNotEmpty) SpokenWord(normalize(word.text), word.start),
  ]);
}

/// Thêm 0,5 giây im lặng ở hai đầu; thiếu nó model hay mất chữ đầu, tức là mất
/// tên người chơi.
Float32List padWithSilence(Float32List samples) {
  const padding = _padding;
  return Float32List(samples.length + 2 * padding)..setAll(padding, samples);
}
