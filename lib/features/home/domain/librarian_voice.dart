/// Voice understanding for the robot librarian (English + Roman Urdu), deliberately rule-based:
/// it only chooses between the options already on screen, so a misheard word can never
/// buy, pay, grant access or change settings.
const librarianKeywords = <String, List<String>>{
  'read': ['read', 'reading', 'yes', 'yeah', 'sure', 'haan', 'han', 'ji', 'parhna', 'parhni', 'parhunga', 'parhungi', 'parh'],
  'buy': ['buy', 'purchase', 'shop', 'order', 'kharid', 'khareed', 'lena', 'leni'],
  'explore': ['explore', 'world', 'walk', 'ghoom', 'dekhna', 'later', 'baad'],
  'suggested': ['yes', 'sure', 'ok', 'okay', 'take me', 'suggest', 'haan', 'han', 'ji', 'theek', 'chalo', 'le chalo'],
  'pick': ['choose', 'pick', 'manual', 'myself', 'khud', 'select', 'chunna'],
  'none': ['no setting', 'plain', 'simple', 'none', 'nahi', 'nahin', 'sada', 'bina'],
};

/// Returns the option whose keywords best match [heard], or null when nothing matches clearly.
String? matchSpokenOption(String heard, Iterable<String> options, {Map<String, List<String>> keywords = librarianKeywords}) {
  final h = ' ${heard.toLowerCase().replaceAll(RegExp(r"[^a-z0-9\s']"), ' ')} ';
  String? best;
  var bestScore = 0, tie = false;
  for (final o in options) {
    var score = 0;
    for (final k in keywords[o] ?? const <String>[]) {
      if (h.contains(' $k ') || (k.length > 4 && h.contains(k))) score += k.contains(' ') ? 2 : 1;
    }
    // "no" overrides "yes"-style words for the setting question
    if (o == 'none' && RegExp(r'\b(no|nahi|nahin)\b').hasMatch(h) && !h.contains('not sure')) score += 1;
    if (score > bestScore) {
      best = o;
      bestScore = score;
      tie = false;
    } else if (score == bestScore && score > 0) {
      tie = true;
    }
  }
  return tie ? null : best;
}

/// "I want to read a book about space" → "space"; "mujhe horror kitab parhni hai" → "horror".
String spokenQuery(String heard) {
  var q = ' ${heard.toLowerCase()} ';
  for (final f in [
    'i want to read', 'i would like to read', "i'd like to read", 'can you find', 'find me', 'show me', 'search for', 'search',
    'a book about', 'books about', 'book about', 'a book on', 'books on', 'something about', 'about', 'please',
    'mujhe', 'mujhay', 'kitab', 'kitaab', 'kitabein', 'parhni hai', 'parhna hai', 'chahiye', 'dikhao', 'wali', 'wala', 'ki', 'ka', 'ke', 'hai',
    'a book', 'books', 'book', ' a ', ' the ', ' some ',
  ]) {
    q = q.replaceAll(' $f ', ' ').replaceAll(' ${f.trim()} ', ' ');
  }
  return q.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// True when the reader asks to continue their last book.
bool wantsContinue(String heard) => RegExp(r'\b(continue|resume|last book|where i left|jari|wahi|pichli)\b').hasMatch(heard.toLowerCase());
