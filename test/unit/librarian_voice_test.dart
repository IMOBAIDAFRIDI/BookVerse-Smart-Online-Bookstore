import 'package:bookverse/features/home/domain/librarian_voice.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('matches spoken answers in English and Roman Urdu', () {
    expect(matchSpokenOption('yes I want to read', ['read', 'buy', 'explore']), 'read');
    expect(matchSpokenOption('mujhe kitab kharidni hai', ['read', 'buy', 'explore']), 'buy');
    expect(matchSpokenOption('main khud chunna chahta hoon', ['suggested', 'pick', 'none']), 'pick');
    expect(matchSpokenOption('no setting please', ['suggested', 'pick', 'none']), 'none');
    expect(matchSpokenOption('banana', ['read', 'buy', 'explore']), isNull);
  });
  test('extracts the topic from a spoken request', () {
    expect(spokenQuery('I want to read a book about space'), 'space');
    expect(spokenQuery('mujhe horror kitab parhni hai'), 'horror');
    expect(wantsContinue('continue my last book'), isTrue);
    expect(wantsContinue('show me history'), isFalse);
  });
}
