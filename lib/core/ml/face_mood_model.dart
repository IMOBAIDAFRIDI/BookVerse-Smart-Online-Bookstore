import 'dart:convert';
import 'dart:math' as math;

/// On-device reading-mood classifier: 52 MediaPipe blendshape scores -> one of 6 moods.
/// Weights come from ml/face/train.py (assets/ml/face_mood_model.json). Pure Dart, no network.
class FaceMoodModel {
  FaceMoodModel._(this.names, this.mean, this.scale, this.layers, this.labels, this.threshold, this.accepted);
  final List<String> names, labels;
  final List<double> mean, scale;
  final List<({List<List<double>> w, List<double> b, String act})> layers;
  final double threshold;
  final bool accepted;

  factory FaceMoodModel.fromJson(String src) {
    final j = jsonDecode(src) as Map<String, dynamic>;
    List<double> v(dynamic x) => [for (final e in x as List) (e as num).toDouble()];
    return FaceMoodModel._(
      List<String>.from(j['feature_names'] as List),
      v(j['mean']),
      v(j['scale']),
      [for (final l in j['layers'] as List) (w: [for (final r in l['w'] as List) v(r)], b: v(l['b']), act: l['act'] as String)],
      List<String>.from(j['labels'] as List),
      (j['unsure_threshold'] as num).toDouble(),
      j['accepted'] == true,
    );
  }

  /// Probabilities per label, in [labels] order.
  List<double> probabilities(Map<String, double> blendshapes) {
    var h = [for (var i = 0; i < names.length; i++) ((blendshapes[names[i]] ?? 0) - mean[i]) / (scale[i] == 0 ? 1 : scale[i])];
    for (final l in layers) {
      final out = List<double>.from(l.b);
      for (var i = 0; i < h.length; i++) {
        final hi = h[i];
        if (hi == 0) continue;
        final row = l.w[i];
        for (var j = 0; j < out.length; j++) {
          out[j] += hi * row[j];
        }
      }
      if (l.act == 'relu') {
        h = [for (final o in out) o > 0 ? o : 0];
      } else {
        final m = out.reduce(math.max);
        final e = [for (final o in out) math.exp(o - m)];
        final s = e.fold<double>(0, (a, b) => a + b);
        h = [for (final x in e) x / s];
      }
    }
    return h;
  }

  /// Most likely mood, or null when the model is unsure.
  String? predict(Map<String, double> blendshapes) {
    final p = probabilities(blendshapes);
    var k = 0;
    for (var i = 1; i < p.length; i++) {
      if (p[i] > p[k]) k = i;
    }
    return p[k] >= threshold ? labels[k] : null;
  }
}
