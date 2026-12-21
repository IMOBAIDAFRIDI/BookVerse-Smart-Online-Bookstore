import 'dart:math' as math;

/// On-device inference for the BookVerse command intent model trained in ml/intent/train.py
/// (char 2–4-gram TF-IDF + multinomial logistic regression, exported as JSON). Pure Dart.
/// The app only switches to a model whose metrics passed the release gate; otherwise the
/// deterministic keyword rules stay in charge. "Stop" is always handled before any model.
class IntentModel {
  IntentModel(Map<String, dynamic> j)
      : classes = (j['classes'] as List).cast<String>(),
        threshold = (j['threshold'] as num).toDouble(),
        _vocab = (j['vocab'] as Map).map((k, v) => MapEntry(k as String, (v as num).toInt())),
        _idf = (j['idf'] as List).map((e) => (e as num).toDouble()).toList(),
        _coef = (j['coef'] as List).map((r) => (r as List).map((e) => (e as num).toDouble()).toList()).toList(),
        _b = (j['intercept'] as List).map((e) => (e as num).toDouble()).toList(),
        _n = (j['ngram'] as List).cast<num>().map((e) => e.toInt()).toList();

  final List<String> classes;
  final double threshold;
  final Map<String, int> _vocab;
  final List<double> _idf, _b;
  final List<List<double>> _coef;
  final List<int> _n;

  static String normalise(String t) {
    final s = t.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}_\s]', unicode: true), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    return ' $s ';
  }

  /// Class probabilities (same maths as scikit-learn: sublinear tf, idf, l2 norm, softmax).
  Map<String, double> probabilities(String text) {
    final s = normalise(text);
    final counts = <int, int>{};
    for (var n = _n[0]; n <= _n[1]; n++) {
      for (var i = 0; i + n <= s.length; i++) {
        final id = _vocab[s.substring(i, i + n)];
        if (id != null) counts[id] = (counts[id] ?? 0) + 1;
      }
    }
    final x = <int, double>{for (final e in counts.entries) e.key: (1 + math.log(e.value)) * _idf[e.key]};
    final norm = math.sqrt(x.values.fold(0.0, (a, v) => a + v * v));
    if (norm > 0) x.updateAll((_, v) => v / norm);
    final z = [for (var c = 0; c < classes.length; c++) _b[c] + x.entries.fold(0.0, (a, e) => a + e.value * _coef[c][e.key])];
    final m = z.reduce(math.max);
    final ex = z.map((v) => math.exp(v - m)).toList();
    final sum = ex.reduce((a, b) => a + b);
    return {for (var c = 0; c < classes.length; c++) classes[c]: ex[c] / sum};
  }

  /// Best intent, or 'unknown' below the validated confidence threshold.
  String predict(String text) {
    final p = probabilities(text);
    final best = p.entries.reduce((a, b) => a.value >= b.value ? a : b);
    return best.value >= threshold ? best.key : 'unknown';
  }
}
