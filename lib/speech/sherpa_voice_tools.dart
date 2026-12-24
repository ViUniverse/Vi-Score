import 'dart:collection';
import 'dart:ffi';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sherpa_onnx/sherpa_onnx.dart';

import 'voice_ports.dart';

/// So giọng bằng CAM++ và phát hiện tiếng người bằng Silero VAD.
class SherpaVoiceTools implements VoiceTools {
  SherpaVoiceTools._(this._extractor, this._modelDir, this._nativeLibraryPath);

  final SpeakerEmbeddingExtractor _extractor;
  final String _modelDir;
  final String? _nativeLibraryPath;

  static Future<SherpaVoiceTools> load({
    required String modelDir,
    String? nativeLibraryPath,
  }) async {
    final config = SpeakerEmbeddingExtractorConfig(
      model: p.join(modelDir, 'speaker.onnx'),
      numThreads: 2,
      debug: false,
    );
    final (address, dim) = await Isolate.run(() {
      initBindings(nativeLibraryPath);
      final extractor = SpeakerEmbeddingExtractor(config: config);
      return (extractor.ptr.address, extractor.dim);
    });
    initBindings(nativeLibraryPath);
    return SherpaVoiceTools._(
      SpeakerEmbeddingExtractor.fromPtr(
        ptr: Pointer.fromAddress(address),
        dim: dim,
      ),
      modelDir,
      nativeLibraryPath,
    );
  }

  @override
  Future<Float32List> embed(Float32List speech) {
    final address = _extractor.ptr.address;
    final dim = _extractor.dim;
    final libraryPath = _nativeLibraryPath;
    return Isolate.run(() {
      initBindings(libraryPath);
      final extractor = SpeakerEmbeddingExtractor.fromPtr(
        ptr: Pointer.fromAddress(address),
        dim: dim,
      );
      final stream = extractor.createStream();
      try {
        stream.acceptWaveform(samples: speech, sampleRate: speechSampleRate);
        stream.inputFinished();
        final embedding = extractor.compute(stream);
        if (embedding.isEmpty) throw StateError('Không tính được dấu giọng');
        return embedding;
      } finally {
        stream.free();
      }
    });
  }

  @override
  SpeechSplitter createSplitter() => _SileroSplitter(
    VoiceActivityDetector(
      config: VadModelConfig(
        sileroVad: SileroVadModelConfig(
          model: p.join(_modelDir, 'vad.onnx'),
          // Đủ dài để không cắt đôi "mười … lăm".
          minSilenceDuration: 0.6,
          minSpeechDuration: 0.2,
          maxSpeechDuration: 15,
          windowSize: _frame,
        ),
        sampleRate: speechSampleRate,
        numThreads: 1,
        debug: false,
      ),
      bufferSizeInSeconds: 30,
    ),
  );
}

/// Khung 32 ms của Silero ở 16 kHz.
const _frame = 512;

class _SileroSplitter implements SpeechSplitter {
  _SileroSplitter(this._detector);

  /// Bộ phát hiện báo có tiếng nói hơi trễ, nên giữ thêm một đoạn trước đó.
  static const _preRoll = speechSampleRate ~/ 2;

  final VoiceActivityDetector _detector;
  final _recent = Queue<Float32List>();
  int _recentLength = 0;

  @override
  Float32List? get current {
    if (!_detector.isDetected()) return null;
    final speech = Float32List(_recentLength);
    var offset = 0;
    for (final part in _recent) {
      speech.setAll(offset, part);
      offset += part.length;
    }
    return speech;
  }

  void _remember(Float32List samples) {
    _recent.add(samples);
    _recentLength += samples.length;
    if (_detector.isDetected()) return;
    while (_recentLength - _recent.first.length >= _preRoll) {
      _recentLength -= _recent.removeFirst().length;
    }
  }

  void _forget() {
    _recent.clear();
    _recentLength = 0;
  }

  @override
  List<Float32List> add(Float32List samples) {
    // Bộ phát hiện chỉ xét một lần cho mỗi lần nạp, nên phải nạp từng khung.
    for (var start = 0; start < samples.length; start += _frame) {
      final end = min(start + _frame, samples.length);
      _detector.acceptWaveform(Float32List.sublistView(samples, start, end));
    }
    _remember(samples);
    return _take();
  }

  @override
  List<Float32List> flush() {
    _detector.flush();
    final speech = _take();
    _detector.reset();
    _forget();
    return speech;
  }

  List<Float32List> _take() {
    final speech = <Float32List>[];
    while (!_detector.isEmpty()) {
      speech.add(_detector.front().samples);
      _detector.pop();
    }
    return speech;
  }

  @override
  void reset() {
    _detector.reset();
    _detector.clear();
    _forget();
  }

  @override
  void dispose() => _detector.free();
}
