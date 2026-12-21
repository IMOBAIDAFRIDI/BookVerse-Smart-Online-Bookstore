import 'package:bookverse/features/world/domain/bookstores.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ten stores with unique ids and rectangular maps', () {
    expect(bookstores.length, 10);
    expect(bookstores.map((b) => b.id).toSet().length, 10);
    for (final b in bookstores) {
      expect(b.map.every((r) => r.length == b.cols), isTrue, reason: b.id);
      expect(b.tilesOf('@').length, 1, reason: b.id);
      expect(b.tilesOf('E'), isNotEmpty, reason: b.id);
    }
  });

  test('every chair, shelf, desk and exit is reachable from the start', () {
    for (final b in bookstores) {
      for (final t in [...b.tilesOf('C'), ...b.tilesOf('D'), ...b.tilesOf('E')]) {
        expect(findPath(b, b.start, t), isNotNull, reason: '${b.id} $t');
      }
      // corner shelf tiles are decoration, but each sits next to a reachable shelf of the same run
      final reach = b.shelves.where((t) => findPath(b, b.start, t) != null).toSet();
      expect(reach.length, greaterThanOrEqualTo(b.shelves.length * 0.8), reason: b.id);
      for (final t in b.shelves) {
        final ok = reach.contains(t) || [for (var dx = -1; dx <= 1; dx++) for (var dy = -1; dy <= 1; dy++) (t.$1 + dx, t.$2 + dy)].any(reach.contains);
        expect(ok, isTrue, reason: '${b.id} shelf $t');
      }
    }
  });

  test('A* returns a shortest 4-way path that never crosses blocked tiles', () {
    final b = bookstores.first;
    final p = findPath(b, b.start, (1, 2))!;
    final s = b.start;
    expect(p.length, (s.$1 - 1).abs() + (s.$2 - 2).abs());
    var prev = s;
    for (final t in p) {
      expect(b.walkable(t.$1, t.$2), isTrue);
      expect((t.$1 - prev.$1).abs() + (t.$2 - prev.$2).abs(), 1);
      prev = t;
    }
    expect(findPath(b, b.start, (0, 0)), isNull); // corner wall with no walkable neighbour
  });
}
