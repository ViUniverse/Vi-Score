import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'voice_ports.dart';

/// Dấu giọng của các model khác nhau không so được với nhau, nên đổi model thì
/// phải đọc lại câu mẫu.
const speakerModelId = 'campplus-zh-en-common-advanced';

/// Giọng của chủ app, học từ các câu mẫu.
class OwnerVoice {
  OwnerVoice(this.samples)
    : assert(samples.isNotEmpty),
      _center = _average(samples);

  final List<Float32List> samples;
  final Float32List _center;

  /// Độ giống từ -1 đến 1.
  double similarity(Float32List embedding) {
    final unit = _normalize(embedding);
    var sum = 0.0;
    for (var i = 0; i < unit.length; i++) {
      sum += unit[i] * _center[i];
    }
    return sum;
  }

  static Float32List _average(List<Float32List> samples) {
    final sum = Float32List(samples.first.length);
    for (final sample in samples) {
      final unit = _normalize(sample);
      for (var i = 0; i < sum.length; i++) {
        sum[i] += unit[i];
      }
    }
    return _normalize(sum);
  }

  static Float32List _normalize(Float32List v) {
    final length = sqrt(v.fold(0.0, (sum, x) => sum + x * x));
    if (length == 0) return Float32List(v.length);
    return Float32List.fromList([for (final x in v) x / length]);
  }
}

enum Strictness {
  easy('Dễ', -0.08),
  normal('Vừa', 0),
  strict('Chặt', 0.06);

  const Strictness(this.label, this.offset);

  final String label;
  final double offset;
}

/// Độ giống tối thiểu để coi là đúng giọng.
///
/// Câu càng ngắn thì dấu giọng càng thiếu ổn định nên phải nới ra. Hai mốc lấy
/// từ phép thử với 65 giọng máy, cần chỉnh lại khi có giọng thật.
double requiredSimilarity(int sampleCount, Strictness strictness) {
  const shortSeconds = 0.6, shortThreshold = 0.53;
  const longSeconds = 1.6, longThreshold = 0.67;
  final seconds = sampleCount / speechSampleRate;
  final t = ((seconds - shortSeconds) / (longSeconds - shortSeconds)).clamp(
    0.0,
    1.0,
  );
  return shortThreshold +
      t * (longThreshold - shortThreshold) +
      strictness.offset;
}

class VoiceSettings {
  const VoiceSettings({
    this.owner,
    this.ownerOnly = false,
    this.strictness = Strictness.normal,
  });

  final OwnerVoice? owner;
  final bool ownerOnly;
  final Strictness strictness;

  /// Có đang chặn giọng người khác không.
  bool get filtersVoice => ownerOnly && owner != null;

  VoiceSettings copyWith({bool? ownerOnly, Strictness? strictness}) =>
      VoiceSettings(
        owner: owner,
        ownerOnly: ownerOnly ?? this.ownerOnly,
        strictness: strictness ?? this.strictness,
      );
}

abstract interface class VoiceSettingsStore {
  Future<VoiceSettings> load();
  Future<void> save(VoiceSettings settings);
}

/// Lưu vào một file trong vùng riêng của app. Dấu giọng không rời khỏi máy.
class FileVoiceSettingsStore implements VoiceSettingsStore {
  FileVoiceSettingsStore(this._file);

  final Future<File> Function() _file;

  @override
  Future<VoiceSettings> load() async {
    final file = await _file();
    if (!await file.exists()) return const VoiceSettings();
    try {
      final json = jsonDecode(await file.readAsString()) as Map;
      final samples = [
        if (json['model'] == speakerModelId)
          for (final sample in json['samples'] as List)
            Float32List.fromList([
              for (final x in sample as List) (x as num).toDouble(),
            ]),
      ];
      return VoiceSettings(
        owner: samples.isEmpty ? null : OwnerVoice(samples),
        ownerOnly: json['ownerOnly'] as bool,
        strictness: Strictness.values.byName(json['strictness'] as String),
      );
    } catch (e) {
      debugPrint('Không đọc được cài đặt giọng nói: $e');
      return const VoiceSettings();
    }
  }

  @override
  Future<void> save(VoiceSettings settings) async {
    final file = await _file();
    final partial = File('${file.path}.partial');
    await partial.writeAsString(
      jsonEncode({
        'model': speakerModelId,
        'samples': settings.owner?.samples ?? const [],
        'ownerOnly': settings.ownerOnly,
        'strictness': settings.strictness.name,
      }),
      flush: true,
    );
    await partial.rename(file.path);
  }
}
