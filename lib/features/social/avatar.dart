import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Reader avatar – the same option lists the server accepts (functions/src/social.ts).
class AvatarSpec {
  const AvatarSpec({this.body = 'robot', this.skin = '#9ad0ec', this.hair = 'none', this.outfit = 'hoodie', this.color = '#6c4cf5', this.accessory = 'none'});
  final String body, skin, hair, outfit, color, accessory;

  static const options = <String, List<String>>{
    'body': ['robot', 'human', 'cat', 'owl', 'alien'],
    'skin': ['#f2d6c1', '#e0b08f', '#c68642', '#8d5524', '#5c3a21', '#9ad0ec', '#b4e197', '#d7b4f3'],
    'hair': ['none', 'short', 'long', 'curly', 'bun', 'hijab', 'cap'],
    'outfit': ['hoodie', 'suit', 'kurta', 'astronaut', 'wizard', 'casual'],
    'color': ['#6c4cf5', '#e53935', '#43a047', '#fb8c00', '#00acc1', '#212121', '#f5f5f5', '#d81b60'],
    'accessory': ['none', 'glasses', 'headphones', 'scarf', 'book'],
  };

  factory AvatarSpec.fromMap(Map? m) {
    String pick(String k, String d) => (options[k]!.contains(m?[k])) ? m![k] as String : d;
    const d = AvatarSpec();
    return AvatarSpec(body: pick('body', d.body), skin: pick('skin', d.skin), hair: pick('hair', d.hair), outfit: pick('outfit', d.outfit), color: pick('color', d.color), accessory: pick('accessory', d.accessory));
  }
  Map<String, String> toMap() => {'body': body, 'skin': skin, 'hair': hair, 'outfit': outfit, 'color': color, 'accessory': accessory};
  AvatarSpec copyWith(String key, String v) => AvatarSpec.fromMap({...toMap(), key: v});
  String get(String k) => toMap()[k]!;
}

Color hexColor(String h) => Color(int.parse('ff${h.replaceFirst('#', '')}', radix: 16));

class AvatarView extends StatelessWidget {
  const AvatarView(this.spec, {super.key, this.size = 48});
  final AvatarSpec spec;
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: Semantics(label: 'Avatar: ${spec.body}', child: CustomPaint(painter: _AvatarPainter(spec))),
      );
}

class _AvatarPainter extends CustomPainter {
  _AvatarPainter(this.s);
  final AvatarSpec s;

  @override
  void paint(Canvas c, Size size) {
    final w = size.width;
    c.scale(w / 100);
    final skin = hexColor(s.skin), cloth = hexColor(s.color);
    final p = Paint()..isAntiAlias = true;
    final dark = Paint()..color = const Color(0xff1b1b2f);
    // background disc
    c.drawCircle(const Offset(50, 50), 50, p..color = cloth.withValues(alpha: .18));
    // outfit / shoulders
    final torso = Path()..addRRect(RRect.fromLTRBR(18, 70, 82, 112, const Radius.circular(26)));
    c.drawPath(torso, p..color = cloth);
    switch (s.outfit) {
      case 'suit':
        c.drawPath(Path()..moveTo(42, 70)..lineTo(50, 86)..lineTo(58, 70)..close(), p..color = Colors.white);
        c.drawRect(const Rect.fromLTWH(48, 76, 4, 14), dark);
      case 'kurta':
        c.drawRect(const Rect.fromLTWH(48.5, 72, 3, 22), p..color = Colors.white.withValues(alpha: .7));
      case 'astronaut':
        c.drawRRect(RRect.fromLTRBR(36, 80, 64, 96, const Radius.circular(4)), p..color = Colors.white70);
        c.drawCircle(const Offset(44, 88), 3, p..color = Colors.redAccent);
      case 'wizard':
        for (final o in [const Offset(32, 88), const Offset(66, 84), const Offset(50, 100)]) {
          c.drawCircle(o, 2.2, p..color = Colors.amberAccent);
        }
      case 'hoodie':
        c.drawArc(const Rect.fromLTWH(30, 62, 40, 20), 0, math.pi, false, p..color = cloth.withValues(alpha: .7)..style = PaintingStyle.stroke..strokeWidth = 4);
        p.style = PaintingStyle.fill;
      default:
        break;
    }
    // head
    final head = switch (s.body) {
      'robot' => RRect.fromLTRBR(26, 18, 74, 66, const Radius.circular(10)),
      'alien' => RRect.fromLTRBXY(24, 14, 76, 68, 26, 30),
      _ => RRect.fromLTRBR(28, 18, 72, 66, const Radius.circular(22)),
    };
    if (s.body == 'cat') {
      c.drawPath(Path()..moveTo(30, 30)..lineTo(34, 8)..lineTo(48, 22)..close(), p..color = skin);
      c.drawPath(Path()..moveTo(70, 30)..lineTo(66, 8)..lineTo(52, 22)..close(), p..color = skin);
    }
    if (s.body == 'owl') {
      c.drawPath(Path()..moveTo(28, 26)..lineTo(30, 10)..lineTo(42, 20)..close(), p..color = skin);
      c.drawPath(Path()..moveTo(72, 26)..lineTo(70, 10)..lineTo(58, 20)..close(), p..color = skin);
    }
    if (s.body == 'robot') {
      c.drawLine(const Offset(50, 18), const Offset(50, 8), Paint()..color = Colors.grey.shade700..strokeWidth = 3);
      c.drawCircle(const Offset(50, 7), 4, p..color = Colors.redAccent);
    }
    c.drawRRect(head, p..color = skin);
    // hair / headwear (drawn over the head top)
    switch (s.hair) {
      case 'short':
        c.drawArc(const Rect.fromLTWH(27, 16, 46, 26), math.pi, math.pi, true, dark);
      case 'long':
        c.drawRRect(RRect.fromLTRBR(24, 16, 76, 74, const Radius.circular(24)), dark..color = const Color(0xff3e2723));
        c.drawRRect(RRect.fromLTRBR(31, 28, 69, 66, const Radius.circular(18)), p..color = skin);
        dark.color = const Color(0xff1b1b2f);
      case 'curly':
        for (var i = 0; i < 7; i++) {
          c.drawCircle(Offset(30 + i * 6.7, 20 + (i.isEven ? 0 : 3)), 7, p..color = const Color(0xff2b1d14));
        }
      case 'bun':
        c.drawCircle(const Offset(50, 12), 9, p..color = const Color(0xff4e342e));
        c.drawArc(const Rect.fromLTWH(28, 17, 44, 22), math.pi, math.pi, true, p);
      case 'hijab':
        c.drawRRect(RRect.fromLTRBR(22, 12, 78, 80, const Radius.circular(28)), p..color = cloth.withValues(alpha: .95));
        c.drawRRect(RRect.fromLTRBR(32, 26, 68, 64, const Radius.circular(18)), p..color = skin);
      case 'cap':
        c.drawArc(const Rect.fromLTWH(27, 14, 46, 28), math.pi, math.pi, true, p..color = cloth);
        c.drawRRect(RRect.fromLTRBR(46, 24, 82, 30, const Radius.circular(3)), p);
      default:
        break;
    }
    // face
    final eyeY = s.body == 'owl' ? 40.0 : 42.0;
    if (s.body == 'owl') {
      for (final x in [40.0, 60.0]) {
        c.drawCircle(Offset(x, eyeY), 8, p..color = Colors.white);
      }
      c.drawPath(Path()..moveTo(47, 50)..lineTo(53, 50)..lineTo(50, 56)..close(), p..color = Colors.orange);
    }
    if (s.body == 'robot') {
      c.drawRRect(RRect.fromLTRBR(32, 34, 68, 50, const Radius.circular(6)), dark);
      for (final x in [42.0, 58.0]) {
        c.drawCircle(Offset(x, eyeY), 4, p..color = Colors.cyanAccent);
      }
    } else {
      final eye = s.body == 'alien' ? 6.0 : 3.2;
      for (final x in [41.0, 59.0]) {
        c.drawOval(Rect.fromCenter(center: Offset(x, eyeY), width: eye * 2, height: eye * (s.body == 'alien' ? 2.6 : 2)), dark);
      }
    }
    if (s.body != 'owl') {
      c.drawArc(const Rect.fromLTWH(42, 50, 16, 8), 0.2, math.pi - 0.4, false, Paint()..color = const Color(0xff1b1b2f)..style = PaintingStyle.stroke..strokeWidth = 2..strokeCap = StrokeCap.round);
    }
    if (s.body == 'cat') {
      final wp = Paint()..color = Colors.black54..strokeWidth = 1;
      for (final dy in [-2.0, 2.0]) {
        c.drawLine(Offset(30, 52 + dy), const Offset(40, 52), wp);
        c.drawLine(Offset(70, 52 + dy), const Offset(60, 52), wp);
      }
    }
    // accessory
    final line = Paint()..style = PaintingStyle.stroke..strokeWidth = 2.4..color = const Color(0xff1b1b2f);
    switch (s.accessory) {
      case 'glasses':
        c.drawCircle(Offset(41, eyeY), 7, line);
        c.drawCircle(Offset(59, eyeY), 7, line);
        c.drawLine(Offset(48, eyeY), Offset(52, eyeY), line);
      case 'headphones':
        c.drawArc(const Rect.fromLTWH(22, 12, 56, 50), math.pi, math.pi, false, line..strokeWidth = 4);
        c.drawRRect(RRect.fromLTRBR(18, 36, 28, 54, const Radius.circular(4)), p..color = const Color(0xff1b1b2f));
        c.drawRRect(RRect.fromLTRBR(72, 36, 82, 54, const Radius.circular(4)), p);
      case 'scarf':
        c.drawRRect(RRect.fromLTRBR(28, 64, 72, 74, const Radius.circular(5)), p..color = Colors.redAccent);
        c.drawRect(const Rect.fromLTWH(58, 70, 8, 16), p);
      case 'book':
        c.drawRRect(RRect.fromLTRBR(60, 78, 84, 98, const Radius.circular(2)), p..color = Colors.brown);
        c.drawRect(const Rect.fromLTWH(62, 80, 20, 3), p..color = Colors.amber);
      default:
        break;
    }
  }

  @override
  bool shouldRepaint(_AvatarPainter old) => old.s.toMap().toString() != s.toMap().toString();
}
