import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/utils/save_pdf.dart';

/// CSV export (opens directly in Excel; UTF-8 BOM keeps Urdu text intact).
Future<void> exportCsv(String name, List<String> headers, List<List<Object?>> rows) async {
  String esc(Object? v) {
    final s = (v ?? '').toString();
    return s.contains(RegExp(r'[",\n]')) ? '"${s.replaceAll('"', '""')}"' : s;
  }

  final csv = StringBuffer('﻿')..writeln(headers.map(esc).join(','));
  for (final r in rows) {
    csv.writeln(r.map(esc).join(','));
  }
  final bytes = Uint8List.fromList(utf8.encode(csv.toString()));
  await saveFile(bytes, '$name.csv', 'text/csv');
}

/// Tabular PDF report with BookVerse branding.
Future<void> exportPdf(String title, List<String> headers, List<List<Object?>> rows) async {
  final doc = pw.Document();
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      header: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            'BookVerse – $title',
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFF7C3AED)),
          ),
          pw.Text('Generated ${DateTime.now()}', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
          pw.SizedBox(height: 10),
        ],
      ),
      build: (_) => [
        pw.TableHelper.fromTextArray(
          headers: headers,
          data: rows.map((r) => r.map((c) => c?.toString() ?? '').toList()).toList(),
          headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 9),
          headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF101828)),
          cellStyle: const pw.TextStyle(fontSize: 8.5),
        ),
      ],
    ),
  );
  await savePdf(await doc.save(), '${title.replaceAll(' ', '_')}.pdf');
}

/// Real Excel workbook (.xlsx) export – a minimal Office Open XML writer
/// (zip of XML parts), so no extra spreadsheet dependency is needed.
Future<void> exportXlsx(String name, String sheet, List<String> headers, List<List<Object?>> rows) async {
  String esc(String v) => v.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
  String col(int i) {
    var n = i + 1, s = '';
    while (n > 0) {
      final m = (n - 1) % 26;
      s = String.fromCharCode(65 + m) + s;
      n = (n - 1) ~/ 26;
    }
    return s;
  }

  String cell(int r, int c, Object? v, {bool bold = false}) {
    final ref = '${col(c)}${r + 1}';
    if (v == null) return '';
    if (v is num) return '<c r="$ref"><v>$v</v></c>';
    return '<c r="$ref" t="inlineStr"${bold ? ' s="1"' : ''}><is><t xml:space="preserve">${esc(v.toString())}</t></is></c>';
  }

  final sb = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>');
  final all = [headers.cast<Object?>(), ...rows];
  for (var r = 0; r < all.length; r++) {
    sb.write('<row r="${r + 1}">');
    for (var c = 0; c < all[r].length; c++) {
      sb.write(cell(r, c, all[r][c], bold: r == 0));
    }
    sb.write('</row>');
  }
  sb.write('</sheetData></worksheet>');
  final safeSheet = esc(sheet.length > 31 ? sheet.substring(0, 31) : sheet);
  final parts = <String, String>{
    '[Content_Types].xml':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/></Types>',
    '_rels/.rels':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>',
    'xl/workbook.xml':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="$safeSheet" sheetId="1" r:id="rId1"/></sheets></workbook>',
    'xl/_rels/workbook.xml.rels':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>',
    'xl/styles.xml':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts><fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills><borders count="1"><border/></borders><cellStyleXfs count="1"><xf/></cellStyleXfs><cellXfs count="2"><xf/><xf fontId="1" applyFont="1"/></cellXfs></styleSheet>',
    'xl/worksheets/sheet1.xml': sb.toString(),
  };
  final archive = Archive();
  parts.forEach((path, xml) {
    final data = utf8.encode(xml);
    archive.addFile(ArchiveFile(path, data.length, data));
  });
  final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
  await saveFile(bytes, '$name.xlsx', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
}
