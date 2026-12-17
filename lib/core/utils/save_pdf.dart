import 'dart:typed_data';

import 'save_pdf_io.dart' if (dart.library.js_interop) 'save_pdf_web.dart' as impl;

/// Saves a generated file for the user: a normal browser download on the web,
/// the system share sheet on Android/iOS.
Future<void> saveFile(Uint8List bytes, String filename, String mimeType) => impl.saveFile(bytes, filename, mimeType);

Future<void> savePdf(Uint8List bytes, String filename) => saveFile(bytes, filename, 'application/pdf');
