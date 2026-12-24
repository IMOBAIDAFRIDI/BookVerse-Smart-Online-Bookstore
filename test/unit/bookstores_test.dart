import 'dart:io';

import 'package:bookverse/features/world/domain/bookstores.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ten bookstore libraries with unique ids and names', () {
    expect(bookstores, hasLength(10));
    expect(bookstores.map((b) => b.id).toSet(), hasLength(10));
    expect(bookstores.map((b) => b.name).toSet(), hasLength(10));
  });

  test('every library has its own 3D look, under the same name, and a picture', () {
    final themes = File('web/universe/themes.js').readAsStringSync();
    final halls = File('web/universe/halls.js').readAsStringSync();
    final rooms = File('web/universe/pcrooms.js').readAsStringSync();
    for (final b in bookstores) {
      expect(themes, contains("  ${b.id}: { name: '${b.name}', own: true"));
      expect(halls, contains('    ${b.id}() {'), reason: 'its own building');
      expect(rooms, contains('    ${b.id}() {'), reason: 'its own Computer Room');
    }
    for (final id in ['station', 'dome', for (final b in bookstores) b.id]) {
      expect(themes, contains("  $id: { name: '${libraryName(id)}'"));
      expect(File(libraryPicture(id)).existsSync(), isTrue, reason: id);
    }
  });

  test('an unknown library opens the space station', () {
    expect(libraryScene('dome'), 'dome');
    expect(libraryScene('sakura'), 'sakura');
    expect(libraryScene('nowhere'), 'station');
    expect(libraryScene('../secret'), 'station');
  });
}
