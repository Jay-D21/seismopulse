import 'dart:math' as math;

class SyntheticAccelSample {
  const SyntheticAccelSample({
    required this.x,
    required this.y,
    required this.z,
    required this.timestampUs,
  });

  final double x;
  final double y;
  final double z;
  final int timestampUs;
}

class SyntheticRgbSample {
  const SyntheticRgbSample({
    required this.red,
    required this.green,
    required this.blue,
    required this.timestampUs,
  });

  final double red;
  final double green;
  final double blue;
  final int timestampUs;
}

/// Generates physically realistic synthetic SCG (100 Hz) and Optical PPG (30 Hz)
/// waveforms with Respiratory Sinus Arrhythmia (RSA) modulation for DSP unit tests
/// and in-app Calibration Simulation mode.
class SyntheticSignalGenerator {
  const SyntheticSignalGenerator._();

  static List<SyntheticAccelSample> generateScg({
    required double durationSeconds,
    double sampleRate = 100.0,
    double heartRateBpm = 68.0,
    double respRateBrpm = 14.0,
    double rsaAmplitudeBpm = 4.0,
    double noiseStd = 0.004,
    int seed = 42,
  }) {
    final rng = math.Random(seed);
    final total = (durationSeconds * sampleRate).round();
    final samples = <SyntheticAccelSample>[];

    var phaseBeats = 0.0;
    final dt = 1.0 / sampleRate;
    final respHz = respRateBrpm / 60.0;

    // Track beat onset times to render damped S1/AO + S2/AC valve bursts
    final beatTimes = <double>[];
    for (var i = 0; i < total; i++) {
      final t = i * dt;
      final instantBpm = heartRateBpm + rsaAmplitudeBpm * math.sin(2.0 * math.pi * respHz * t);
      final prevPhase = phaseBeats;
      phaseBeats += (instantBpm / 60.0) * dt;
      if (phaseBeats.floor() > prevPhase.floor()) {
        beatTimes.add(t);
      }
    }

    for (var i = 0; i < total; i++) {
      final t = i * dt;
      // Thoracic respiratory chest-wall tilt & heave
      final respComponent = 0.12 * math.sin(2.0 * math.pi * respHz * t);

      var scgCardiac = 0.0;
      for (final bt in beatTimes) {
        final tau = t - bt;
        if (tau >= 0 && tau < 0.45) {
          // Primary AO/S1 mechanical impulse (~12 Hz damped wave)
          scgCardiac += 0.14 * math.exp(-tau * 22.0) * math.sin(2.0 * math.pi * 11.5 * tau);
          // Secondary smaller AC/S2 closure impulse at +290 ms
          final tau2 = tau - 0.29;
          if (tau2 >= 0 && tau2 < 0.16) {
            scgCardiac += 0.045 * math.exp(-tau2 * 30.0) * math.sin(2.0 * math.pi * 14.0 * tau2);
          }
        }
      }

      final nx = (rng.nextDouble() - 0.5) * noiseStd;
      final ny = (rng.nextDouble() - 0.5) * noiseStd;
      final nz = (rng.nextDouble() - 0.5) * noiseStd;

      samples.add(
        SyntheticAccelSample(
          x: 0.04 + nx,
          y: -0.02 + ny,
          z: 9.80665 + respComponent + scgCardiac + nz,
          timestampUs: (t * 1e6).round(),
        ),
      );
    }
    return samples;
  }

  static List<SyntheticRgbSample> generatePpg({
    required double durationSeconds,
    double sampleRate = 30.0,
    double heartRateBpm = 66.0,
    double respRateBrpm = 12.0,
    double rsaAmplitudeBpm = 5.0,
    int seed = 99,
  }) {
    final rng = math.Random(seed);
    final total = (durationSeconds * sampleRate).round();
    final samples = <SyntheticRgbSample>[];

    var phaseBeats = 0.0;
    final dt = 1.0 / sampleRate;
    final respHz = respRateBrpm / 60.0;
    final beatTimes = <double>[];

    for (var i = 0; i < total; i++) {
      final t = i * dt;
      final instantBpm = heartRateBpm + rsaAmplitudeBpm * math.sin(2.0 * math.pi * respHz * t);
      final prevPhase = phaseBeats;
      phaseBeats += (instantBpm / 60.0) * dt;
      if (phaseBeats.floor() > prevPhase.floor()) {
        beatTimes.add(t);
      }
    }

    for (var i = 0; i < total; i++) {
      final t = i * dt;
      var pulseAbsorption = 0.0;
      for (final bt in beatTimes) {
        final tau = t - bt;
        if (tau >= 0 && tau < 0.85) {
          // Systolic absorption drop (more blood = less reflected light) + dicrotic notch
          final systolic = math.exp(-math.pow((tau - 0.14) / 0.065, 2));
          final dicrotic = 0.42 * math.exp(-math.pow((tau - 0.34) / 0.09, 2));
          pulseAbsorption += systolic + dicrotic;
        }
      }

      final respMod = 0.65 * math.sin(2.0 * math.pi * respHz * t);
      final noise = (rng.nextDouble() - 0.5) * 0.15;

      // Realistic torch-illuminated fingertip RGB intensities
      final green = 112.0 - 4.2 * pulseAbsorption - respMod + noise;
      final red = 212.0 - 2.4 * pulseAbsorption - respMod * 0.5 + noise;
      const blue = 26.0;

      samples.add(
        SyntheticRgbSample(
          red: red,
          green: green,
          blue: blue,
          timestampUs: (t * 1e6).round(),
        ),
      );
    }

    return samples;
  }
}
