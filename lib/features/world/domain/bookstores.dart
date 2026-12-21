import 'dart:collection';
import 'dart:ui' show Color;

/// The ten walkable 3D bookstores. Pure data + navigation, no Flutter widgets,
/// so layouts and path-finding are unit-tested.
///
/// Map legend (one character per floor tile):
///   #  wall            S  bookshelf (blocks; interact from the next tile)
///   .  floor           C  reading chair (walk onto it to sit)
///   T  table (blocks)  P  plant / statue (blocks)
///   D  librarian desk  E  exit back to the world
///   @  start tile      F  feature (fireplace, aquarium, portal…; blocks)
enum Ambient { embers, stars, bubbles, leaves, snow, sand, sparks, petals, neonRain, motes }

class Bookstore {
  const Bookstore({
    required this.id,
    required this.name,
    required this.tagline,
    required this.map,
    required this.floorA,
    required this.floorB,
    required this.wall,
    required this.wallTop,
    required this.wood,
    required this.accent,
    required this.sky,
    required this.ambient,
    required this.scene,
    required this.feature,
  });
  final String id, name, tagline;
  final List<String> map;
  final Color floorA, floorB, wall, wallTop, wood, accent, sky;
  final Ambient ambient;
  /// Reading-scene id used when the reader sits down to read here.
  final String scene;
  /// What the F tiles look like.
  final String feature;

  int get rows => map.length;
  int get cols => map.first.length;
  String at(int x, int y) => (y < 0 || y >= rows || x < 0 || x >= cols) ? '#' : map[y][x];
  bool walkable(int x, int y) => const {'.', 'C', 'E', '@'}.contains(at(x, y));

  (int, int) get start {
    for (var y = 0; y < rows; y++) {
      final x = map[y].indexOf('@');
      if (x >= 0) return (x, y);
    }
    return (1, 1);
  }

  /// Shelf tiles in reading order; each shelf is stocked with one category.
  List<(int, int)> get shelves => [for (var y = 0; y < rows; y++) for (var x = 0; x < cols; x++) if (map[y][x] == 'S') (x, y)];
  List<(int, int)> tilesOf(String c) => [for (var y = 0; y < rows; y++) for (var x = 0; x < cols; x++) if (map[y][x] == c) (x, y)];
}

/// Four-directional A* on the tile grid. Returns the tiles to walk (excluding [from]),
/// or null when [to] can't be reached. If [to] blocks (a shelf/desk), the path ends on the
/// nearest walkable neighbour so the reader can interact with it.
List<(int, int)>? findPath(Bookstore s, (int, int) from, (int, int) to) {
  var goals = <(int, int)>{};
  if (s.walkable(to.$1, to.$2)) {
    goals.add(to);
  } else {
    for (final d in _dirs) {
      final n = (to.$1 + d.$1, to.$2 + d.$2);
      if (s.walkable(n.$1, n.$2)) goals.add(n);
    }
  }
  if (goals.isEmpty) return null;
  if (goals.contains(from)) return const [];
  int h((int, int) p) => goals.map((g) => (g.$1 - p.$1).abs() + (g.$2 - p.$2).abs()).reduce((a, b) => a < b ? a : b);
  final open = SplayTreeSet<(int, int, int, int)>((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 != b.$2 ? a.$2 - b.$2 : a.$3 != b.$3 ? a.$3 - b.$3 : a.$4 - b.$4);
  final g = <(int, int), int>{from: 0};
  final came = <(int, int), (int, int)>{};
  var seq = 0;
  open.add((h(from), seq++, from.$1, from.$2));
  while (open.isNotEmpty) {
    final cur = open.first;
    open.remove(cur);
    final p = (cur.$3, cur.$4);
    if (goals.contains(p)) {
      final path = <(int, int)>[p];
      var c = p;
      while (came.containsKey(c)) {
        c = came[c]!;
        if (c != from) path.add(c);
      }
      return path.reversed.toList();
    }
    for (final d in _dirs) {
      final n = (p.$1 + d.$1, p.$2 + d.$2);
      if (!s.walkable(n.$1, n.$2)) continue;
      final ng = g[p]! + 1;
      if (ng < (g[n] ?? 1 << 30)) {
        g[n] = ng;
        came[n] = p;
        open.add((ng + h(n), seq++, n.$1, n.$2));
      }
    }
  }
  return null;
}

const _dirs = [(1, 0), (-1, 0), (0, 1), (0, -1)];

// ---------------------------------------------------------------- layouts
const _hall = [
  '################',
  '#SSSS..SSSS..SS#',
  '#..............#',
  '#.TT..C..C..TT.#',
  '#..............#',
  '#S..P......P..S#',
  '#S............S#',
  '#S..C.TTT.C...S#',
  '#.......D......#',
  '#..............#',
  '#P.....@.....F.#',
  '#######EE#######',
];
const _ring = [
  '################',
  '#SSSSS....SSSSS#',
  '#S............S#',
  '#S..C......C..S#',
  '#....SSSSSS....#',
  '#....SFFFFS....#',
  '#..C.SFFFFS.C..#',
  '#....SSSSSS....#',
  '#S............S#',
  '#S...D....P...S#',
  '#......@.......#',
  '#######EE#######',
];
const _aisles = [
  '################',
  '#SSSSSSSSSSSSSS#',
  '#..............#',
  '#.SS.SS.SS.SS..#',
  '#..............#',
  '#.SS.SS.SS.SS..#',
  '#..............#',
  '#C.C...D...C.C.#',
  '#..............#',
  '#P....T@T....FP#',
  '#..............#',
  '#######EE#######',
];
const _cozy = [
  '##############',
  '#SSS..SS..SSS#',
  '#S..........S#',
  '#S.C..FF..C.S#',
  '#....T..T....#',
  '#S..........S#',
  '#S.P..C...P.S#',
  '#......D.....#',
  '#.....@......#',
  '######EE######',
];
const _gallery = [
  '##################',
  '#SSSS.SSSSSS.SSSS#',
  '#................#',
  '#..C.TT....TT.C..#',
  '#................#',
  '#SS..P......P..SS#',
  '#................#',
  '#..FF...D....FF..#',
  '#................#',
  '#C......@.......C#',
  '########EE########',
];

const bookstores = <Bookstore>[
  Bookstore(id: 'oak_ember', name: 'Oak & Ember Bookshop', tagline: 'Old oak shelves and a crackling fireplace.', map: _hall,
      floorA: Color(0xFF8B5A2B), floorB: Color(0xFF7A4E25), wall: Color(0xFF5B3A1E), wallTop: Color(0xFF7C5230), wood: Color(0xFF4A2C14),
      accent: Color(0xFFFFA94D), sky: Color(0xFF2A1810), ambient: Ambient.embers, scene: 'mountain_cabin', feature: 'fireplace'),
  Bookstore(id: 'orbital', name: 'Orbital Library', tagline: 'A space station with Earth turning below.', map: _ring,
      floorA: Color(0xFF2B3245), floorB: Color(0xFF242A3B), wall: Color(0xFF3A4560), wallTop: Color(0xFF9AA8C7), wood: Color(0xFF1C2233),
      accent: Color(0xFF5EEAD4), sky: Color(0xFF05060F), ambient: Ambient.stars, scene: 'space', feature: 'earth window'),
  Bookstore(id: 'coral_dome', name: 'Coral Reading Dome', tagline: 'Glass dome under the sea, fish drifting by.', map: _ring,
      floorA: Color(0xFFE8D9B0), floorB: Color(0xFFDCCB9C), wall: Color(0xFF1E6F8C), wallTop: Color(0xFF7FD4F0), wood: Color(0xFF2A4C5C),
      accent: Color(0xFFFF8FA3), sky: Color(0xFF032B43), ambient: Ambient.bubbles, scene: 'beach', feature: 'aquarium'),
  Bookstore(id: 'treetop', name: 'Treetop Books', tagline: 'A treehouse store high in the forest canopy.', map: _cozy,
      floorA: Color(0xFFA47148), floorB: Color(0xFF94653F), wall: Color(0xFF4E7A3A), wallTop: Color(0xFF7DB257), wood: Color(0xFF5C3B1E),
      accent: Color(0xFFFFE08A), sky: Color(0xFF1F3B1A), ambient: Ambient.leaves, scene: 'forest', feature: 'tree trunk'),
  Bookstore(id: 'frost', name: 'Frost Archive', tagline: 'An ice palace where snow falls indoors.', map: _gallery,
      floorA: Color(0xFFDDEFF8), floorB: Color(0xFFCDE5F2), wall: Color(0xFF8FC3DD), wallTop: Color(0xFFF2FBFF), wood: Color(0xFF6B97B3),
      accent: Color(0xFF7DD3FC), sky: Color(0xFF0B2236), ambient: Ambient.snow, scene: 'mountain_cabin', feature: 'ice sculpture'),
  Bookstore(id: 'oasis', name: 'Oasis Book Bazaar', tagline: 'Lanterns and carpets beside a desert spring.', map: _aisles,
      floorA: Color(0xFFE7C58F), floorB: Color(0xFFDDB97E), wall: Color(0xFFC0814A), wallTop: Color(0xFFE5A86A), wood: Color(0xFF8A4F23),
      accent: Color(0xFF22D3EE), sky: Color(0xFF3B1F0E), ambient: Ambient.sand, scene: 'ancient', feature: 'fountain'),
  Bookstore(id: 'clockwork', name: 'Clockwork Library', tagline: 'Brass gears turn above steam-powered shelves.', map: _hall,
      floorA: Color(0xFF6B5B4A), floorB: Color(0xFF5E5041), wall: Color(0xFF4A3B2E), wallTop: Color(0xFFB08D57), wood: Color(0xFF3B2A1C),
      accent: Color(0xFFE0B252), sky: Color(0xFF1A130D), ambient: Ambient.sparks, scene: 'royal', feature: 'great clock'),
  Bookstore(id: 'sakura', name: 'Sakura Reading House', tagline: 'Paper walls, tatami and falling blossoms.', map: _cozy,
      floorA: Color(0xFFD8C79A), floorB: Color(0xFFCDBB8C), wall: Color(0xFFF3EBDD), wallTop: Color(0xFF7A3E2E), wood: Color(0xFF5A3A2A),
      accent: Color(0xFFF9A8D4), sky: Color(0xFF2B1B2E), ambient: Ambient.petals, scene: 'japanese_garden', feature: 'koi pond'),
  Bookstore(id: 'neon', name: 'Neon Stacks', tagline: 'A rooftop loft in a rainy neon city.', map: _aisles,
      floorA: Color(0xFF1F1B2E), floorB: Color(0xFF191626), wall: Color(0xFF2D2442), wallTop: Color(0xFFE879F9), wood: Color(0xFF151221),
      accent: Color(0xFF22D3EE), sky: Color(0xFF07040F), ambient: Ambient.neonRain, scene: 'cyberpunk', feature: 'hologram'),
  Bookstore(id: 'royal', name: 'Royal Athenaeum', tagline: 'Marble halls, gold leaf and tall arched windows.', map: _gallery,
      floorA: Color(0xFFEDE6DA), floorB: Color(0xFFE0D6C6), wall: Color(0xFF8C2F39), wallTop: Color(0xFFD4AF37), wood: Color(0xFF5B1F26),
      accent: Color(0xFFD4AF37), sky: Color(0xFF1A0E10), ambient: Ambient.motes, scene: 'royal', feature: 'throne statue'),
];

Bookstore? bookstoreById(String id) => bookstores.where((b) => b.id == id).firstOrNull;
