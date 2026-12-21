import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Minimal, dependency-light EPUB 2/3 reader: spine order, chapter titles and
/// text blocks (headings, paragraphs, list items). Scripts, styles and images are ignored,
/// so no book content can run code in the app.
class EpubBook {
  EpubBook(this.title, this.chapters);
  final String title;
  final List<EpubChapter> chapters;
}

class EpubChapter {
  EpubChapter(this.title, this.blocks);
  final String title;
  final List<EpubBlock> blocks;
}

class EpubBlock {
  const EpubBlock(this.text, {this.heading = 0});
  final String text;
  /// 0 = paragraph, 1..3 = heading level.
  final int heading;
}

class EpubFormatException implements Exception {
  EpubFormatException(this.message);
  final String message;
  @override
  String toString() => 'EpubFormatException: $message';
}

EpubBook parseEpub(Uint8List bytes) {
  final Archive zip;
  try {
    zip = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw EpubFormatException('Not a valid EPUB file');
  }
  String? read(String path) {
    final f = zip.findFile(path);
    if (f == null) return null;
    return utf8.decode(f.content as List<int>, allowMalformed: true);
  }

  final container = read('META-INF/container.xml') ?? (throw EpubFormatException('Missing container.xml'));
  final opfPath = RegExp(r'full-path="([^"]+)"').firstMatch(container)?.group(1) ?? (throw EpubFormatException('Missing package path'));
  final opf = read(opfPath) ?? (throw EpubFormatException('Missing package file'));
  final base = opfPath.contains('/') ? opfPath.substring(0, opfPath.lastIndexOf('/') + 1) : '';
  final title = _text(RegExp(r'<dc:title[^>]*>([\s\S]*?)</dc:title>').firstMatch(opf)?.group(1) ?? '').trim();

  final manifest = <String, String>{};
  for (final m in RegExp(r'<item\b[^>]*>').allMatches(opf)) {
    final tag = m.group(0)!;
    final id = RegExp(r'\bid="([^"]+)"').firstMatch(tag)?.group(1);
    final href = RegExp(r'\bhref="([^"]+)"').firstMatch(tag)?.group(1);
    final type = RegExp(r'media-type="([^"]+)"').firstMatch(tag)?.group(1) ?? '';
    if (id != null && href != null && type.contains('html')) manifest[id] = href;
  }
  final chapters = <EpubChapter>[];
  for (final m in RegExp(r'<itemref\b[^>]*idref="([^"]+)"[^>]*>').allMatches(opf)) {
    final href = manifest[m.group(1)];
    if (href == null) continue;
    final html = read(_normalize(base + Uri.decodeFull(href.split('#').first)));
    if (html == null) continue;
    final blocks = htmlToBlocks(html);
    if (blocks.isEmpty) continue;
    final h = blocks.where((b) => b.heading > 0).firstOrNull;
    chapters.add(EpubChapter(h?.text ?? 'Chapter ${chapters.length + 1}', blocks));
  }
  if (chapters.isEmpty) throw EpubFormatException('No readable chapters');
  return EpubBook(title.isEmpty ? 'Untitled' : title, chapters);
}

String _normalize(String p) {
  final out = <String>[];
  for (final s in p.split('/')) {
    if (s == '..') {
      if (out.isNotEmpty) out.removeLast();
    } else if (s != '.' && s.isNotEmpty) {
      out.add(s);
    }
  }
  return out.join('/');
}

/// XHTML → text blocks.
List<EpubBlock> htmlToBlocks(String html) {
  var body = RegExp(r'<body[^>]*>([\s\S]*)</body>', caseSensitive: false).firstMatch(html)?.group(1) ?? html;
  body = body.replaceAll(RegExp(r'<(script|style|svg|head)[\s\S]*?</\1>', caseSensitive: false), '');
  final out = <EpubBlock>[];
  final re = RegExp(r'<(h[1-6]|p|li|div|blockquote|br)\b[^>]*>([\s\S]*?)(?=<(?:/?(?:h[1-6]|p|li|div|blockquote)|br)\b|$)', caseSensitive: false);
  for (final m in re.allMatches(body)) {
    final tag = m.group(1)!.toLowerCase();
    final t = _text(m.group(2)!);
    if (t.isEmpty) continue;
    final level = tag.startsWith('h') && tag != 'br' ? (int.parse(tag.substring(1)).clamp(1, 3)) : 0;
    out.add(EpubBlock(t, heading: level));
  }
  if (out.isEmpty) {
    final t = _text(body);
    if (t.isNotEmpty) out.add(EpubBlock(t));
  }
  return out;
}

String _text(String s) => _entities(s.replaceAll(RegExp(r'<[^>]+>'), ' ')).replaceAll(RegExp(r'\s+'), ' ').trim();

String _entities(String s) => s.replaceAllMapped(RegExp(r'&(#x[0-9a-fA-F]+|#\d+|[a-zA-Z]+);'), (m) {
      final e = m.group(1)!;
      if (e.startsWith('#x')) return String.fromCharCode(int.parse(e.substring(2), radix: 16));
      if (e.startsWith('#')) return String.fromCharCode(int.parse(e.substring(1)));
      return const {'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'nbsp': ' ', 'mdash': '—', 'ndash': '–', 'hellip': '…', 'rsquo': '’', 'lsquo': '‘', 'ldquo': '“', 'rdquo': '”'}[e] ?? m.group(0)!;
    });
