import 'dart:convert';
import 'dart:io';

import 'package:bookverse/core/ml/intent_model.dart';
import 'package:flutter_test/flutter_test.dart';

/// Exported-model parity: the Dart port must reproduce the Python probabilities.
void main() {
  final art = File('ml/intent/artifacts/intent_model.json');
  test('Dart inference matches the trained Python model', () {
    final m = IntentModel(jsonDecode(art.readAsStringSync()) as Map<String, dynamic>);
    final probes = jsonDecode(File('ml/intent/artifacts/parity.json').readAsStringSync()) as List;
    for (final p in probes) {
      final got = m.probabilities(p['text'] as String);
      (p['probs'] as Map).forEach((k, v) => expect(got[k], closeTo((v as num).toDouble(), 1e-4), reason: '${p['text']} / $k'));
    }
  }, skip: art.existsSync() ? false : 'run ml/intent/train.py first');
}
