import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/site_config.dart';
import '../../../core/ml/face/camera_blendshapes.dart';
import '../../../core/ml/face_mood_model.dart';
import 'reading_scenes.dart';

/// Camera mood → reading setting suggestion.
/// * Off unless the admin enables design.camera_mood AND the reader opts in each time.
/// * Analysis runs on this device (MediaPipe Face Landmarker + a tiny local model);
///   no frame, landmark, score or mood is uploaded, stored, logged or used for training.
/// * The camera is switched off as soon as a suggestion is made or the sheet closes.
final faceMoodModelProvider = FutureProvider<FaceMoodModel>((ref) async =>
    FaceMoodModel.fromJson(await rootBundle.loadString('assets/ml/face_mood_model.json')));

final cameraMoodAvailableProvider = Provider<bool>((ref) => ref.watch(configProvider).design['camera_mood'] == true);

const moodScene = <String, ReadingScene>{
  'neutral': ReadingScene.royal,
  'happy': ReadingScene.beach,
  'focused': ReadingScene.personalRoom,
  'sad': ReadingScene.japaneseGarden,
  'tired': ReadingScene.mountainCabin,
  'surprised': ReadingScene.space,
  'tense': ReadingScene.forest,
};

const _moodWords = {'neutral': 'calm', 'happy': 'cheerful', 'focused': 'focused', 'sad': 'a little low', 'tired': 'tired', 'surprised': 'curious', 'tense': 'tense'};

/// Returns the chosen scene, or null.
Future<ReadingScene?> suggestSceneFromCamera(BuildContext context) => showModalBottomSheet<ReadingScene>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _CameraMoodSheet(),
    );

class _CameraMoodSheet extends ConsumerStatefulWidget {
  const _CameraMoodSheet();
  @override
  ConsumerState<_CameraMoodSheet> createState() => _CameraMoodSheetState();
}

class _CameraMoodSheetState extends ConsumerState<_CameraMoodSheet> {
  final _cam = CameraBlendshapes();
  bool _consent = false, _running = false;
  String? _error, _mood;
  final _votes = <String>[];
  int _frames = 0;
  Timer? _limit;

  @override
  void dispose() {
    _limit?.cancel();
    _cam.stop();
    super.dispose();
  }

  Future<void> _start() async {
    final model = await ref.read(faceMoodModelProvider.future);
    setState(() {
      _running = true;
      _error = null;
      _votes.clear();
      _frames = 0;
    });
    _limit = Timer(const Duration(seconds: 12), () => _finish(timeout: true));
    final ok = await _cam.start((scores) {
      if (!mounted || !_running) return;
      _frames++;
      if (scores != null) {
        final m = model.predict(scores);
        if (m != null) _votes.add(m);
      }
      setState(() {});
      if (_votes.length >= 6) _finish();
    }, (e) {
      if (mounted) setState(() => _error = e.contains('NotAllowed') ? 'Camera permission was not given.' : 'The camera could not start on this device.');
    });
    if (!ok && mounted) setState(() => _running = false);
  }

  Future<void> _finish({bool timeout = false}) async {
    _limit?.cancel();
    await _cam.stop();
    if (!mounted) return;
    String? best;
    if (_votes.length >= 3) {
      final c = <String, int>{};
      for (final v in _votes) {
        c[v] = (c[v] ?? 0) + 1;
      }
      best = (c.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
    }
    setState(() {
      _running = false;
      _mood = best;
      if (best == null && _frames > 0 && _votes.isEmpty) {
        // a calm, neutral face: the Royal Library (tentative, the reader confirms)
        _mood = 'neutral';
      } else if (best == null) {
        _error = _frames == 0 ? (_error ?? 'No camera frames arrived.') : 'I could not read your expression clearly – try better light, or just pick a setting yourself.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final model = ref.watch(faceMoodModelProvider);
    final scene = _mood == null ? null : moodScene[_mood];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Suggest a setting from my expression', style: t.titleLarge),
          const SizedBox(height: 8),
          const Text('Your camera turns on for a few seconds. Your face is analysed only on this device – '
              'no photo, video, face data or mood is sent, saved or used for training. The camera switches off automatically.'),
          if (model.value?.accepted == false)
            const Padding(padding: EdgeInsets.only(top: 8), child: Text('Experimental: this model has not yet passed BookVerse\'s accuracy check.', style: TextStyle(fontStyle: FontStyle.italic))),
          const SizedBox(height: 8),
          if (_mood == null && !_running)
            CheckboxListTile(
              value: _consent,
              onChanged: (v) => setState(() => _consent = v ?? false),
              contentPadding: EdgeInsets.zero,
              title: const Text('I agree to turn on my camera for this suggestion'),
            ),
          if (_running) ...[
            const LinearProgressIndicator(),
            Padding(padding: const EdgeInsets.only(top: 8), child: Text('Camera on · looking… (${_votes.length}/6)', semanticsLabel: 'Camera is on')),
            TextButton.icon(onPressed: () => _finish(), icon: const Icon(Icons.videocam_off_rounded), label: const Text('Stop camera')),
          ],
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          if (scene != null) ...[
            Text('You look ${_moodWords[_mood]}. How about the ${scene.label}?', style: t.titleMedium),
            Text(scene.caption),
            const SizedBox(height: 12),
            FilledButton(onPressed: () => Navigator.pop(context, scene), child: Text('Use ${scene.label}')),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('No thanks, I\'ll choose')),
          ] else if (!_running)
            FilledButton.icon(
              onPressed: _consent && model.hasValue ? _start : null,
              icon: const Icon(Icons.videocam_rounded),
              label: Text(_error == null ? 'Start camera' : 'Try again'),
            ),
        ]),
      ),
    );
  }
}
