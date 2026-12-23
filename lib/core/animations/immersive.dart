import 'package:flutter/foundation.dart';

/// Above zero while a full-screen 3D library covers the app: the animated page backgrounds
/// behind it pause, so the whole graphics card is there for the library.
final immersive3d = ValueNotifier<int>(0);

/// A reader is using a library computer (it fills the screen, so the menu buttons are hidden).
final libraryPcOpen = ValueNotifier<bool>(false);
