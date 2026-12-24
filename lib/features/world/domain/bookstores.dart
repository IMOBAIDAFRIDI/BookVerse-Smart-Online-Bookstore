/// The ten bookstore libraries. Their 3D rooms are in web/universe/themes.js (same ids): each has the
/// size, chairs, librarian and Computer Room of the Universe libraries, with its own look.
class Bookstore {
  const Bookstore({required this.id, required this.name, required this.tagline, required this.scene});
  final String id, name, tagline;

  /// Reading-scene id that fits this library.
  final String scene;
}

const bookstores = <Bookstore>[
  Bookstore(id: 'oak_ember', name: 'Oak & Ember Bookshop', tagline: 'Old oak shelves and a crackling fireplace.', scene: 'mountain_cabin'),
  Bookstore(id: 'orbital', name: 'Orbital Library', tagline: 'A space station with Earth turning below.', scene: 'space'),
  Bookstore(id: 'coral_dome', name: 'Coral Reading Dome', tagline: 'Glass dome under the sea, fish drifting by.', scene: 'beach'),
  Bookstore(id: 'treetop', name: 'Treetop Books', tagline: 'A treehouse store high in the forest canopy.', scene: 'forest'),
  Bookstore(id: 'frost', name: 'Frost Archive', tagline: 'An ice palace where snow falls indoors.', scene: 'mountain_cabin'),
  Bookstore(id: 'oasis', name: 'Oasis Book Bazaar', tagline: 'Lanterns and carpets beside a desert spring.', scene: 'ancient'),
  Bookstore(id: 'clockwork', name: 'Clockwork Library', tagline: 'Brass gears turn above steam-powered shelves.', scene: 'royal'),
  Bookstore(id: 'sakura', name: 'Sakura Reading House', tagline: 'Paper walls, tatami and falling blossoms.', scene: 'japanese_garden'),
  Bookstore(id: 'neon', name: 'Neon Stacks', tagline: 'A rooftop loft in a rainy neon city.', scene: 'cyberpunk'),
  Bookstore(id: 'royal', name: 'Royal Athenaeum', tagline: 'Marble halls, gold leaf and tall arched windows.', scene: 'royal'),
];

Bookstore? bookstoreById(String id) => bookstores.where((b) => b.id == id).firstOrNull;

/// The 3D scene of a library id; an unknown id opens the space station.
String libraryScene(String id) => id == 'dome' || bookstoreById(id) != null ? id : 'station';

String libraryName(String scene) => bookstoreById(scene)?.name ?? (scene == 'dome' ? 'Glass Dome Library' : 'Orbital Station Library');

/// Picture of a library for the admin's cards.
String libraryPicture(String scene) => 'assets/images/libraries/$scene.webp';
