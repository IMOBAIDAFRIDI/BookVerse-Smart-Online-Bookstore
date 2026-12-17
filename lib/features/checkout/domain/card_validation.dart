import 'dart:math';

/// Card networks supported by the BookVerse card form.
enum CardNetwork {
  visa('Visa', [13, 16, 19], 3),
  mastercard('Mastercard', [16], 3),
  amex('American Express', [15], 4),
  unionpay('UnionPay', [16, 17, 18, 19], 3),
  unknown('Card', [12, 13, 14, 15, 16, 17, 18, 19], 3);

  const CardNetwork(this.label, this.lengths, this.cvvLength);
  final String label;
  final List<int> lengths;
  final int cvvLength;

  /// Server-side brand code.
  String get code => name;
}

/// Pure card-validation helpers. These run on the device for instant feedback
/// and academic demonstration. A valid Luhn checksum is NOT a payment
/// authorisation – only the gateway can authorise a card.
class CardValidation {
  static String digitsOnly(String s) => s.replaceAll(RegExp(r'\D'), '');

  /// Luhn (mod 10) checksum.
  static bool luhnValid(String input) {
    final d = digitsOnly(input);
    if (d.length < 12 || d.length > 19) return false;
    var sum = 0;
    var alt = false;
    for (var i = d.length - 1; i >= 0; i--) {
      var n = d.codeUnitAt(i) - 48;
      if (alt) {
        n *= 2;
        if (n > 9) n -= 9;
      }
      sum += n;
      alt = !alt;
    }
    return sum % 10 == 0;
  }

  /// Detects the network from the leading digits (IIN ranges).
  static CardNetwork detect(String input) {
    final d = digitsOnly(input);
    if (d.isEmpty) return CardNetwork.unknown;
    int p(int n) => d.length >= n ? int.parse(d.substring(0, n)) : -1;
    if (d.startsWith('34') || d.startsWith('37')) return CardNetwork.amex;
    if (d.startsWith('4')) return CardNetwork.visa;
    if ((p(2) >= 51 && p(2) <= 55) || (p(4) >= 2221 && p(4) <= 2720)) return CardNetwork.mastercard;
    if (d.startsWith('62')) return CardNetwork.unionpay;
    return CardNetwork.unknown;
  }

  /// Groups digits for display: 4-4-4-4 (Amex 4-6-5).
  static String format(String input) {
    final d = digitsOnly(input);
    final net = detect(d);
    final max = net.lengths.reduce((a, b) => a > b ? a : b);
    final s = d.substring(0, min(d.length, max));
    final groups = net == CardNetwork.amex ? [4, 6, 5] : [4, 4, 4, 4, 3];
    final out = StringBuffer();
    var i = 0;
    for (final g in groups) {
      if (i >= s.length) break;
      if (out.isNotEmpty) out.write(' ');
      out.write(s.substring(i, min(i + g, s.length)));
      i += g;
    }
    return out.toString();
  }

  /// Number check: null = valid, otherwise a friendly error.
  static String? numberError(String input) {
    final d = digitsOnly(input);
    if (d.isEmpty) return 'Enter your card number';
    final net = detect(d);
    if (net == CardNetwork.unknown) return 'Unsupported card type';
    if (!net.lengths.contains(d.length)) return '${net.label} numbers have ${net.lengths.join(' or ')} digits';
    if (!luhnValid(d)) return 'Card number is not valid';
    return null;
  }

  /// MM/YY auto-format.
  static String formatExpiry(String input) {
    final d = digitsOnly(input);
    if (d.isEmpty) return '';
    if (d.length == 1) return int.parse(d) > 1 ? '0$d/' : d;
    final s = d.substring(0, min(4, d.length));
    return s.length <= 2 ? (s.length == 2 ? '$s/' : s) : '${s.substring(0, 2)}/${s.substring(2)}';
  }

  /// Expiry check against the current month: null = valid.
  static String? expiryError(String input, {DateTime? now}) {
    final m = RegExp(r'^(\d{2})/(\d{2})$').firstMatch(input.trim());
    if (m == null) return 'Use MM/YY';
    final month = int.parse(m.group(1)!), year = 2000 + int.parse(m.group(2)!);
    if (month < 1 || month > 12) return 'Month must be 01–12';
    final n = now ?? DateTime.now();
    if (year < n.year || (year == n.year && month < n.month)) return 'This card has expired';
    if (year > n.year + 20) return 'Check the expiry year';
    return null;
  }

  static String? cvvError(String input, CardNetwork net) {
    final d = digitsOnly(input);
    if (d.length != net.cvvLength) return '${net.cvvLength}-digit security code';
    return null;
  }

  static String? nameError(String input) {
    final s = input.trim();
    if (s.length < 3) return 'Enter the name on the card';
    if (!RegExp(r"^[A-Za-z .'-]+$").hasMatch(s)) return 'Use letters only';
    return null;
  }

  /// Masked display: •••• •••• •••• 4242 (never shows more than the last 4).
  static String masked(String input) {
    final d = digitsOnly(input);
    final last4 = d.length >= 4 ? d.substring(d.length - 4) : d.padRight(4, '•');
    return '•••• •••• •••• $last4';
  }
}

/// Pakistani mobile numbers (03XX XXXXXXX, +92 3XX XXXXXXX, 923XXXXXXXXX).
class PkMobile {
  static String? normalize(String input) {
    final d = input.replaceAll(RegExp(r'[\s\-()]'), '');
    final m = RegExp(r'^(?:\+92|0092|92|0)(3\d{9})$').firstMatch(d);
    return m == null ? null : '0${m.group(1)}';
  }

  static String mask(String canonical) => '${canonical.substring(0, 4)} ***${canonical.substring(canonical.length - 4)}';
}

/// Sandbox test cards. In demonstration mode only these numbers are accepted,
/// so no real banking credentials can ever be entered.
class SandboxCards {
  static const cards = <String, String>{
    '4242424242424242': 'success',
    '5555555555554444': 'success',
    '4000000000000002': 'declined',
    '4000000000009995': 'insufficient_funds',
    '4000000000000069': 'expired_card',
    '4000000000003220': 'three_ds',
  };

  static const labels = <String, String>{
    '4242 4242 4242 4242': 'Visa – approved',
    '5555 5555 5555 4444': 'Mastercard – approved',
    '4000 0000 0000 3220': 'Visa – 3-D Secure OTP (123456)',
    '4000 0000 0000 0002': 'Visa – declined',
    '4000 0000 0000 9995': 'Visa – insufficient funds',
    '4000 0000 0000 0069': 'Visa – expired card',
  };

  /// Converts a test card into an opaque token on the device. The full card
  /// number and CVV are never sent to the server or stored anywhere.
  static SandboxCardToken? tokenize(String number) {
    final d = CardValidation.digitsOnly(number);
    final scenario = cards[d];
    if (scenario == null) return null;
    final r = Random.secure();
    final nonce = List.generate(12, (_) => 'abcdefghijklmnopqrstuvwxyz0123456789'[r.nextInt(36)]).join();
    return SandboxCardToken('sbx_tok_${scenario}_$nonce', CardValidation.detect(d).code, d.substring(d.length - 4), scenario);
  }
}

class SandboxCardToken {
  const SandboxCardToken(this.token, this.brand, this.last4, this.scenario);
  final String token;
  final String brand;
  final String last4;
  final String scenario;
}
