import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/tree_models.dart';

class TreePrintService {
  static Future<void> openPrintPreview(
    BuildContext context, {
    required FamilyTree tree,
    required List<Person> people,
    required List<TreeRelationship> relationships,
  }) async {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _PrintPreviewPage(
          tree: tree,
          people: people,
          relationships: relationships,
        ),
      ),
    );
  }

  static Future<Uint8List> generateTreePosterPdf({
    required PdfPageFormat format,
    required FamilyTree tree,
    required List<Person> people,
    required List<TreeRelationship> relationships,
  }) async {
    final doc = pw.Document();
    final Map<int, List<Person>> generations = {};
    for (final p in people) {
      generations.putIfAbsent(p.generationLevel, () => []).add(p);
    }
    final sortedLevels = generations.keys.toList()..sort();

    doc.addPage(
      pw.Page(
        pageFormat: format.landscape,
        margin: const pw.EdgeInsets.all(28),
        build: (pw.Context ctx) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Text(
                '${tree.name.toUpperCase()} — KULVRIKSH',
                style: pw.TextStyle(
                  fontSize: 20,
                  fontWeight: pw.FontWeight.bold,
                  letterSpacing: 1.4,
                ),
              ),
              pw.SizedBox(height: 12),
              pw.Divider(color: PdfColors.grey400, thickness: 0.8),
              pw.SizedBox(height: 16),
              pw.Expanded(
                child: pw.Column(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
                  children: sortedLevels.map((level) {
                    final rowPeople = generations[level]!;
                    return pw.Column(
                      children: [
                        pw.Wrap(
                          spacing: 14,
                          runSpacing: 10,
                          alignment: pw.WrapAlignment.center,
                          children: rowPeople.map((person) {
                            return pw.Container(
                              width: 125,
                              padding: const pw.EdgeInsets.all(8),
                              decoration: pw.BoxDecoration(
                                border: pw.Border.all(
                                  color: PdfColors.grey500,
                                  width: 0.8,
                                ),
                                borderRadius: pw.BorderRadius.circular(8),
                                color: PdfColors.grey100,
                              ),
                              child: pw.Column(
                                children: [
                                  pw.Text(
                                    person.fullName,
                                    textAlign: pw.TextAlign.center,
                                    style: pw.TextStyle(
                                      fontSize: 10,
                                      fontWeight: pw.FontWeight.bold,
                                    ),
                                  ),
                                  if (person.maidenName != null &&
                                      person.maidenName!.isNotEmpty)
                                    pw.Text(
                                      '(née ${person.maidenName})',
                                      style: const pw.TextStyle(
                                        fontSize: 8,
                                        color: PdfColors.grey700,
                                      ),
                                    ),
                                  if (person.lifespan.isNotEmpty)
                                    pw.Padding(
                                      padding: const pw.EdgeInsets.only(top: 3),
                                      child: pw.Text(
                                        person.lifespan,
                                        style: const pw.TextStyle(
                                          fontSize: 8.5,
                                          color: PdfColors.grey800,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                        if (level != sortedLevels.last)
                          pw.Padding(
                            padding: const pw.EdgeInsets.symmetric(vertical: 6),
                            child: pw.Container(
                              width: 1.2,
                              height: 18,
                              color: PdfColors.grey500,
                            ),
                          ),
                      ],
                    );
                  }).toList(),
                ),
              ),
              pw.SizedBox(height: 10),
              pw.Text(
                'Created with KulVriksh • ${people.length} Family Members',
                style: const pw.TextStyle(
                  fontSize: 8,
                  color: PdfColors.grey600,
                ),
              ),
            ],
          );
        },
      ),
    );

    return doc.save();
  }

  static Future<Uint8List> generateDirectoryBookletPdf({
    required PdfPageFormat format,
    required FamilyTree tree,
    required List<Person> people,
  }) async {
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: format.portrait,
        margin: const pw.EdgeInsets.all(32),
        header: (ctx) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 12),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                '${tree.name} — KulVriksh Register',
                style: pw.TextStyle(
                  fontSize: 13,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
                style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
              ),
            ],
          ),
        ),
        build: (ctx) => people.map((p) {
          return pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 12),
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      p.fullName,
                      style: pw.TextStyle(
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.Text(
                      p.lifespan,
                      style: const pw.TextStyle(
                        fontSize: 10,
                        color: PdfColors.grey700,
                      ),
                    ),
                  ],
                ),
                if (p.birthPlace != null && p.birthPlace!.isNotEmpty)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(top: 3),
                    child: pw.Text(
                      'Birthplace: ${p.birthPlace}',
                      style: const pw.TextStyle(
                        fontSize: 10,
                        color: PdfColors.grey700,
                      ),
                    ),
                  ),
                if (p.bio != null && p.bio!.isNotEmpty)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(top: 6),
                    child: pw.Text(
                      p.bio!,
                      style: const pw.TextStyle(fontSize: 10.5),
                    ),
                  ),
              ],
            ),
          );
        }).toList(),
      ),
    );
    return doc.save();
  }
}

class _PrintPreviewPage extends StatefulWidget {
  final FamilyTree tree;
  final List<Person> people;
  final List<TreeRelationship> relationships;

  const _PrintPreviewPage({
    required this.tree,
    required this.people,
    required this.relationships,
  });

  @override
  State<_PrintPreviewPage> createState() => _PrintPreviewPageState();
}

class _PrintPreviewPageState extends State<_PrintPreviewPage> {
  bool _isPosterMode = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Print & Export PDF'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: true,
                  label: Text('Tree Poster'),
                  icon: Icon(Icons.account_tree_outlined, size: 18),
                ),
                ButtonSegment(
                  value: false,
                  label: Text('Family Booklet'),
                  icon: Icon(Icons.menu_book_outlined, size: 18),
                ),
              ],
              selected: {_isPosterMode},
              onSelectionChanged: (val) {
                setState(() => _isPosterMode = val.first);
              },
            ),
          ),
        ),
      ),
      body: PdfPreview(
        canChangeOrientation: false,
        canDebug: false,
        pdfFileName: '${widget.tree.name.replaceAll(' ', '_')}_KulVriksh.pdf',
        build: (format) {
          if (_isPosterMode) {
            return TreePrintService.generateTreePosterPdf(
              format: format,
              tree: widget.tree,
              people: widget.people,
              relationships: widget.relationships,
            );
          } else {
            return TreePrintService.generateDirectoryBookletPdf(
              format: format,
              tree: widget.tree,
              people: widget.people,
            );
          }
        },
      ),
    );
  }
}
