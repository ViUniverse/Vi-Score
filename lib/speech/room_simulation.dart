import 'dart:math';
import 'dart:typed_data';

import 'voice_ports.dart';

/// Câu mẫu thường đọc sát máy, còn lúc chơi thì máy nằm trên bàn, giữa phòng
/// vang và ồn. Dấu giọng ở hai cảnh đó khác nhau nhiều, nên mỗi câu mẫu được
/// biến thành thêm vài bản nghe như từ xa.
List<Float32List> simulateRooms(Float32List speech) => [
  _echo(speech, seed: 101, ratio: 1),
  _addNoise(_echo(speech, seed: 102, ratio: 0.7), seed: 103, snr: 12),
];

/// Thêm tiếng vang tắt dần trong 0,4 giây. [ratio] là độ mạnh của tiếng vang so
/// với tiếng nói trực tiếp.
Float32List _echo(
  Float32List speech, {
  required int seed,
  required double ratio,
}) {
  const count = 400;
  const first = speechSampleRate ~/ 200;
  const last = speechSampleRate * 3 ~/ 10;
  final random = Random(seed);
  final delays = [
    for (var i = 0; i < count; i++) first + random.nextInt(last - first),
  ];
  final gains = [
    for (final delay in delays)
      (random.nextBool() ? 1 : -1) *
          exp(-6.9 * delay / (speechSampleRate * 0.4)),
  ];
  final energy = sqrt(gains.fold(0.0, (sum, g) => sum + g * g));

  final out = Float32List.fromList(speech);
  for (var i = 0; i < count; i++) {
    final delay = delays[i], gain = gains[i] / energy * ratio;
    for (var t = delay; t < speech.length; t++) {
      out[t] += speech[t - delay] * gain;
    }
  }
  for (var t = 0; t < out.length; t++) {
    out[t] *= 0.5;
  }
  return out;
}

/// [snr]: tiếng nói to hơn tiếng ồn bao nhiêu dB.
Float32List _addNoise(
  Float32List speech, {
  required int seed,
  required double snr,
}) {
  final random = Random(seed);
  final power = speech.fold(0.0, (sum, x) => sum + x * x) / speech.length;
  final level = sqrt(power / pow(10, snr / 10));
  double gaussian() =>
      sqrt(-2 * log(1 - random.nextDouble())) *
      cos(2 * pi * random.nextDouble());
  return Float32List.fromList([for (final x in speech) x + level * gaussian()]);
}
