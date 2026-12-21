import 'dart:convert';
import 'dart:io';

import 'package:bookverse/core/ml/face_mood_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final model = FaceMoodModel.fromJson(File('assets/ml/face_mood_model.json').readAsStringSync());

  test('Dart inference matches the Python export (parity vectors)', () {
    final rows = jsonDecode(File('ml/face/artifacts/parity.json').readAsStringSync()) as List;
    for (final r in rows) {
      final x = [for (final v in r['x'] as List) (v as num).toDouble()];
      final p = model.probabilities({for (var i = 0; i < model.names.length; i++) model.names[i]: x[i]});
      final want = [for (final v in r['p'] as List) (v as num).toDouble()];
      for (var k = 0; k < want.length; k++) {
        expect(p[k], closeTo(want[k], 1e-6));
      }
    }
  });

  test('six moods, probabilities sum to 1, missing scores are tolerated', () {
    expect(model.labels, ['happy', 'focused', 'sad', 'tired', 'surprised', 'tense']);
    final p = model.probabilities({'mouthSmileLeft': 0.9, 'mouthSmileRight': 0.9});
    expect(p.fold<double>(0, (a, b) => a + b), closeTo(1, 1e-9));
    // a stronger smile must raise the "happy" probability
    final flat = model.probabilities({});
    expect(p[0], greaterThan(flat[0]));
  });
}
