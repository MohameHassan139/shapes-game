import 'dart:math' as math;
import 'dart:typed_data';

enum SfxType {
  select,
  place,
  opponentPlace,
  illegal,
  win,
  lose,
  draw,
  tap,
}

/// Generates crisp synthesized WAV audio buffers for game sound effects.
Uint8List generateSfxWav(SfxType type) {
  final List<double> samples;
  const sampleRate = 44100;

  switch (type) {
    case SfxType.select:
      samples = _generateSweep(
        startFreq: 440,
        endFreq: 660,
        durationSeconds: 0.08,
        decayExp: 8.0,
      );
    case SfxType.place:
      samples = _generatePlacementSound(
        durationSeconds: 0.12,
      );
    case SfxType.opponentPlace:
      samples = _generateSweep(
        startFreq: 320,
        endFreq: 200,
        durationSeconds: 0.07,
        decayExp: 12.0,
        volume: 0.6,
      );
    case SfxType.illegal:
      samples = _generateBuzz(
        freq: 140,
        durationSeconds: 0.18,
      );
    case SfxType.win:
      samples = _generateArpeggio(
        freqs: [523.25, 659.25, 784.00, 1046.50],
        noteDuration: 0.10,
        sustainDuration: 0.22,
      );
    case SfxType.lose:
      samples = _generateArpeggio(
        freqs: [392.00, 311.13, 261.63],
        noteDuration: 0.15,
        sustainDuration: 0.15,
      );
    case SfxType.draw:
      samples = _generateArpeggio(
        freqs: [440.00, 659.25],
        noteDuration: 0.18,
        sustainDuration: 0.18,
      );
    case SfxType.tap:
      samples = _generateSweep(
        startFreq: 800,
        endFreq: 400,
        durationSeconds: 0.025,
        decayExp: 25.0,
        volume: 0.5,
      );
  }

  return encodeWav(samples, sampleRate: sampleRate);
}

Uint8List encodeWav(List<double> samples, {int sampleRate = 44100}) {
  final numSamples = samples.length;
  final dataSize = numSamples * 2;
  final fileSize = 36 + dataSize;

  final bd = ByteData(44 + dataSize);

  // RIFF header
  bd.setUint8(0, 0x52); // 'R'
  bd.setUint8(1, 0x49); // 'I'
  bd.setUint8(2, 0x46); // 'F'
  bd.setUint8(3, 0x46); // 'F'
  bd.setUint32(4, fileSize, Endian.little);
  bd.setUint8(8, 0x57); // 'W'
  bd.setUint8(9, 0x41); // 'A'
  bd.setUint8(10, 0x56); // 'V'
  bd.setUint8(11, 0x45); // 'E'

  // fmt subchunk
  bd.setUint8(12, 0x66); // 'f'
  bd.setUint8(13, 0x6d); // 'm'
  bd.setUint8(14, 0x74); // 't'
  bd.setUint8(15, 0x20); // ' '
  bd.setUint32(16, 16, Endian.little); // Subchunk1Size (16 for PCM)
  bd.setUint16(20, 1, Endian.little); // AudioFormat (1 for PCM)
  bd.setUint16(22, 1, Endian.little); // NumChannels (1 mono)
  bd.setUint32(24, sampleRate, Endian.little); // SampleRate
  bd.setUint32(28, sampleRate * 2, Endian.little); // ByteRate
  bd.setUint16(32, 2, Endian.little); // BlockAlign
  bd.setUint16(34, 16, Endian.little); // BitsPerSample

  // data subchunk
  bd.setUint8(36, 0x64); // 'd'
  bd.setUint8(37, 0x61); // 'a'
  bd.setUint8(38, 0x74); // 't'
  bd.setUint8(39, 0x61); // 'a'
  bd.setUint32(40, dataSize, Endian.little);

  // PCM samples
  for (var i = 0; i < numSamples; i++) {
    final sample = samples[i].clamp(-1.0, 1.0);
    final intVal = (sample * 32767).round();
    bd.setInt16(44 + i * 2, intVal, Endian.little);
  }

  return bd.buffer.asUint8List();
}

List<double> _generateSweep({
  required double startFreq,
  required double endFreq,
  required double durationSeconds,
  double decayExp = 10.0,
  double volume = 0.8,
  int sampleRate = 44100,
}) {
  final numSamples = (durationSeconds * sampleRate).round();
  final result = List<double>.filled(numSamples, 0.0);
  double phase = 0.0;

  for (var i = 0; i < numSamples; i++) {
    final progress = i / numSamples;
    final freq = startFreq + (endFreq - startFreq) * progress;
    phase += 2 * math.pi * freq / sampleRate;

    final attack = (i / (0.005 * sampleRate)).clamp(0.0, 1.0);
    final decay = math.exp(-decayExp * progress);
    final env = attack * decay;

    result[i] = math.sin(phase) * env * volume;
  }
  return result;
}

List<double> _generatePlacementSound({
  required double durationSeconds,
  int sampleRate = 44100,
}) {
  final numSamples = (durationSeconds * sampleRate).round();
  final result = List<double>.filled(numSamples, 0.0);
  double phase = 0.0;
  final rng = math.Random(42);

  for (var i = 0; i < numSamples; i++) {
    final progress = i / numSamples;
    final freq = 200.0 * math.exp(-6.0 * progress) + 70.0;
    phase += 2 * math.pi * freq / sampleRate;

    final attack = (i / (0.003 * sampleRate)).clamp(0.0, 1.0);
    final decay = math.exp(-8.0 * progress);
    final env = attack * decay;

    final noise = (rng.nextDouble() * 2 - 1) * math.exp(-25.0 * progress) * 0.3;
    final tone = math.sin(phase);

    result[i] = ((tone * 0.8 + noise) * env * 0.85).clamp(-1.0, 1.0);
  }
  return result;
}

List<double> _generateBuzz({
  required double freq,
  required double durationSeconds,
  int sampleRate = 44100,
}) {
  final numSamples = (durationSeconds * sampleRate).round();
  final result = List<double>.filled(numSamples, 0.0);

  for (var i = 0; i < numSamples; i++) {
    final t = i / sampleRate;
    final inPulse1 = t >= 0.0 && t <= 0.07;
    final inPulse2 = t >= 0.10 && t <= 0.17;
    if (inPulse1 || inPulse2) {
      final pulseT = inPulse1 ? t / 0.07 : (t - 0.10) / 0.07;
      final env = math.sin(pulseT * math.pi);
      final val = math.sin(2 * math.pi * freq * t) > 0 ? 0.6 : -0.6;
      result[i] = val * env * 0.7;
    }
  }
  return result;
}

List<double> _generateArpeggio({
  required List<double> freqs,
  required double noteDuration,
  required double sustainDuration,
  int sampleRate = 44100,
}) {
  final totalDuration = noteDuration * (freqs.length - 1) + sustainDuration;
  final numSamples = (totalDuration * sampleRate).round();
  final result = List<double>.filled(numSamples, 0.0);

  for (var i = 0; i < numSamples; i++) {
    final t = i / sampleRate;
    double sampleVal = 0.0;

    for (var n = 0; n < freqs.length; n++) {
      final noteStart = n * noteDuration;
      if (t >= noteStart) {
        final noteAge = t - noteStart;
        final freq = freqs[n];

        final attack = (noteAge / 0.008).clamp(0.0, 1.0);
        final decay = math.exp(-3.5 * noteAge);
        final env = attack * decay;

        final sig = math.sin(2 * math.pi * freq * noteAge) +
            0.3 * math.sin(4 * math.pi * freq * noteAge);
        sampleVal += sig * env * 0.4;
      }
    }
    result[i] = sampleVal.clamp(-1.0, 1.0);
  }
  return result;
}
