import 'dart:math' as math;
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
    await Printing.layoutPdf(
      name: '${tree.name.replaceAll(' ', '_')}_KulVriksh.pdf',
      onLayout: (PdfPageFormat format) async {
        final pdf = pw.Document();

        final Map<int, List<Person>> generations = {};
        for (final p in people) {
          generations.putIfAbsent(p.generationLevel, () => []).add(p);
        }
        final sortedLevels = generations.keys.toList()..sort();

        final orderedRows = _buildFamilyUnitRows(
          allPeople: people,
          relationships: relationships,
          sortedLevels: sortedLevels,
          generations: generations,
        );

        final Map<String, String> spouseOf = {};
        for (final r in relationships) {
          if (r.relationType == 'spouse') {
            spouseOf[r.personAId] = r.personBId;
            spouseOf[r.personBId] = r.personAId;
          }
        }

        const double cardW = 110;
        const double cardH = 54;
        const double coupleGap = 10;
        const double familyUnitGap = 30;
        const double vGap = 46;

        double maxRowW = 1;
        final List<double> unscaledRowWidths = [];
        for (final rowPeople in orderedRows) {
          double w = 0;
          for (int i = 0; i < rowPeople.length; i++) {
            w += cardW;
            if (i < rowPeople.length - 1) {
              final isCouple = spouseOf[rowPeople[i].id] == rowPeople[i + 1].id;
              w += isCouple ? coupleGap : familyUnitGap;
            }
          }
          unscaledRowWidths.add(w);
          maxRowW = math.max(maxRowW, w);
        }

        final pageFormat = maxRowW > 750
            ? PdfPageFormat.a3.landscape
            : PdfPageFormat.a4.landscape;

        final double treeWidth = maxRowW;
        final double treeHeight = orderedRows.length * cardH +
            math.max(0, orderedRows.length - 1) * vGap;

        final double availW = pageFormat.availableWidth - 40;
        final double availH = pageFormat.availableHeight - 75;
        final double scale = math.min(
          1.0,
          math.min(
            availW / math.max(treeWidth, 1),
            availH / math.max(treeHeight, 1),
          ),
        );

        final double scaledW = treeWidth * scale;
        final double scaledH = treeHeight * scale;

        final Map<String, Rect> cardRects = {};
        for (int rowIdx = 0; rowIdx < orderedRows.length; rowIdx++) {
          final rowPeople = orderedRows[rowIdx];
          final double rowW = unscaledRowWidths[rowIdx] * scale;
          double cursorX = (scaledW - rowW) / 2;
          final double topY = scaledH - (rowIdx * (cardH + vGap) * scale);
          final double bottomY = topY - (cardH * scale);

          for (int colIdx = 0; colIdx < rowPeople.length; colIdx++) {
            final person = rowPeople[colIdx];
            cardRects[person.id] = Rect.fromLTRB(
              cursorX,
              bottomY,
              cursorX + (cardW * scale),
              topY,
            );
            cursorX += cardW * scale;
            if (colIdx < rowPeople.length - 1) {
              final isCouple =
                  spouseOf[person.id] == rowPeople[colIdx + 1].id;
              cursorX += (isCouple ? coupleGap : familyUnitGap) * scale;
            }
          }
        }

        pdf.addPage(
          pw.Page(
            pageFormat: pageFormat,
            margin: const pw.EdgeInsets.all(20),
            build: (pw.Context ctx) {
              return pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(
                        '${tree.name} • KulVriksh',
                        style: pw.TextStyle(
                          fontSize: 16,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColor.fromHex('#0F3D3E'),
                        ),
                      ),
                      pw.Text(
                        'Surname: ${tree.primarySurname} • ${people.length} Members',
                        style: pw.TextStyle(
                          fontSize: 10,
                          color: PdfColors.grey700,
                        ),
                      ),
                    ],
                  ),
                  pw.SizedBox(height: 12),
                  pw.Expanded(
                    child: pw.Center(
                      child: pw.SizedBox(
                        width: scaledW,
                        height: scaledH,
                        child: pw.Stack(
                          children: [
                            pw.CustomPaint(
                              size: PdfPoint(scaledW, scaledH),
                              painter: (PdfGraphics canvas, PdfPoint size) {
                                _paintPdfConnectors(
                                  canvas: canvas,
                                  cardRects: cardRects,
                                  relationships: relationships,
                                  scale: scale,
                                );
                              },
                            ),
                            ...people.map((person) {
                              final rect = cardRects[person.id];
                              if (rect == null) return pw.SizedBox();
                              final isFemale =
                                  person.gender.toLowerCase() == 'female';
                              final borderColor = isFemale
                                  ? PdfColor.fromHex('#B45309')
                                  : PdfColor.fromHex('#0F766E');

                              return pw.Positioned(
                                left: rect.left,
                                bottom: rect.bottom,
                                child: pw.Container(
                                  width: rect.width,
                                  height: rect.height,
                                  padding: pw.EdgeInsets.all(4 * scale),
                                  decoration: pw.BoxDecoration(
                                    color: PdfColors.white,
                                    borderRadius:
                                        pw.BorderRadius.circular(8 * scale),
                                    border: pw.Border.all(
                                      color: borderColor,
                                      width: 1.2,
                                    ),
                                  ),
                                  child: pw.Column(
                                    mainAxisAlignment:
                                        pw.MainAxisAlignment.center,
                                    children: [
                                      pw.Text(
                                        person.fullName,
                                        maxLines: 1,
                                        textAlign: pw.TextAlign.center,
                                        style: pw.TextStyle(
                                          fontSize: math.max(6.5, 9.5 * scale),
                                          fontWeight: pw.FontWeight.bold,
                                          color: PdfColors.grey900,
                                        ),
                                      ),
                                      if (person.birthPlace != null &&
                                          person.birthPlace!.isNotEmpty)
                                        pw.Text(
                                          person.birthPlace!,
                                          maxLines: 1,
                                          textAlign: pw.TextAlign.center,
                                          style: pw.TextStyle(
                                            fontSize:
                                                math.max(5.5, 7.5 * scale),
                                            color: PdfColors.grey600,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        );

        return pdf.save();
      },
    );
  }

  static List<List<Person>> _buildFamilyUnitRows({
    required List<Person> allPeople,
    required List<TreeRelationship> relationships,
    required List<int> sortedLevels,
    required Map<int, List<Person>> generations,
  }) {
    final Map<String, Person> byId = {for (final p in allPeople) p.id: p};
    final Map<String, String> spouseOf = {};
    final Map<String, List<String>> parentsOf = {};

    for (final r in relationships) {
      if (r.relationType == 'spouse') {
        spouseOf[r.personAId] = r.personBId;
        spouseOf[r.personBId] = r.personAId;
      } else {
        parentsOf.putIfAbsent(r.personBId, () => []).add(r.personAId);
      }
    }

    final Map<String, double> parentOrderScore = {};
    final List<List<Person>> orderedRows = [];

    for (int rowIdx = 0; rowIdx < sortedLevels.length; rowIdx++) {
      final level = sortedLevels[rowIdx];
      final rowPeople = List<Person>.from(generations[level]!);

      rowPeople.sort((a, b) {
        double scoreA = _anchorScore(a, spouseOf, parentsOf, parentOrderScore);
        double scoreB = _anchorScore(b, spouseOf, parentsOf, parentOrderScore);
        return scoreA.compareTo(scoreB);
      });

      final Set<String> placed = {};
      final List<Person> orderedRow = [];

      for (final person in rowPeople) {
        if (placed.contains(person.id)) continue;

        final partnerId = spouseOf[person.id];
        final partner = partnerId != null ? byId[partnerId] : null;

        if (partner != null &&
            !placed.contains(partner.id) &&
            partner.generationLevel == level) {
          final isPersonFemale = person.gender.toLowerCase() == 'female';
          final leftPartner = isPersonFemale ? partner : person;
          final rightPartner = isPersonFemale ? person : partner;

          orderedRow.add(leftPartner);
          orderedRow.add(rightPartner);
          placed.add(leftPartner.id);
          placed.add(rightPartner.id);
        } else {
          orderedRow.add(person);
          placed.add(person.id);
        }
      }

      for (int i = 0; i < orderedRow.length; i++) {
        parentOrderScore[orderedRow[i].id] = i.toDouble();
      }
      orderedRows.add(orderedRow);
    }

    return orderedRows;
  }

  static double _anchorScore(
    Person p,
    Map<String, String> spouseOf,
    Map<String, List<String>> parentsOf,
    Map<String, double> parentOrderScore,
  ) {
    List<String> pIds = parentsOf[p.id] ?? [];
    if (pIds.isEmpty) {
      final partnerId = spouseOf[p.id];
      if (partnerId != null) {
        pIds = parentsOf[partnerId] ?? [];
      }
    }
    if (pIds.isEmpty) return 9999.0;

    double sum = 0;
    int count = 0;
    for (final pid in pIds) {
      if (parentOrderScore.containsKey(pid)) {
        sum += parentOrderScore[pid]!;
        count++;
      }
    }
    return count > 0 ? sum / count : 9999.0;
  }

  static void _paintPdfConnectors({
    required PdfGraphics canvas,
    required Map<String, Rect> cardRects,
    required List<TreeRelationship> relationships,
    required double scale,
  }) {
    final lineColor = PdfColor.fromHex('#0F766E');
    final spouseColor = PdfColor.fromHex('#D97706');

    final Map<String, String> spouseOf = {};
    final Set<String> drawnSpouses = {};

    for (final rel in relationships) {
      if (rel.relationType == 'spouse') {
        spouseOf[rel.personAId] = rel.personBId;
        spouseOf[rel.personBId] = rel.personAId;

        final pairKey = ([rel.personAId, rel.personBId]..sort()).join('_');
        if (drawnSpouses.add(pairKey)) {
          final rectA = cardRects[rel.personAId];
          final rectB = cardRects[rel.personBId];
          if (rectA != null && rectB != null) {
            final start = Offset(rectA.center.dx, rectA.center.dy);
            final end = Offset(rectB.center.dx, rectB.center.dy);

            canvas
              ..setStrokeColor(spouseColor)
              ..setLineWidth(1.8 * scale)
              ..moveTo(start.dx, start.dy)
              ..lineTo(end.dx, end.dy)
              ..strokePath();

            final midX = (start.dx + end.dx) / 2;
            final midY = (start.dy + end.dy) / 2;
            canvas
              ..setFillColor(spouseColor)
              ..drawEllipse(midX, midY, 2.8 * scale, 2.8 * scale)
              ..fillPath();
          }
        }
      }
    }

    final Map<String, Set<String>> parentsOfChild = {};
    for (final rel in relationships) {
      if (rel.relationType != 'spouse') {
        parentsOfChild.putIfAbsent(rel.personBId, () => {}).add(rel.personAId);
      }
    }

    parentsOfChild.forEach((childId, parentIds) {
      final childRect = cardRects[childId];
      if (childRect == null || parentIds.isEmpty) return;

      final validParents =
          parentIds.where((id) => cardRects.containsKey(id)).toList();
      if (validParents.isEmpty) return;

      Offset startPt;
      if (validParents.length >= 2) {
        final r1 = cardRects[validParents[0]]!;
        final r2 = cardRects[validParents[1]]!;
        startPt = Offset(
          (r1.center.dx + r2.center.dx) / 2,
          math.min(r1.bottom, r2.bottom),
        );
      } else {
        final singleId = validParents.first;
        final r1 = cardRects[singleId]!;
        final partnerId = spouseOf[singleId];
        if (partnerId != null && cardRects.containsKey(partnerId)) {
          final r2 = cardRects[partnerId]!;
          startPt = Offset(
            (r1.center.dx + r2.center.dx) / 2,
            math.min(r1.bottom, r2.bottom),
          );
        } else {
          startPt = Offset(r1.center.dx, r1.bottom);
        }
      }

      final tip = Offset(childRect.center.dx, childRect.top);
      final midY = (startPt.dy + tip.dy) / 2;
      final arrowSize = math.max(4.5, 6.5 * scale);

      canvas
        ..setStrokeColor(lineColor)
        ..setLineWidth(1.4 * scale)
        ..moveTo(startPt.dx, startPt.dy)
        ..lineTo(startPt.dx, midY)
        ..lineTo(tip.dx, midY)
        ..lineTo(tip.dx, tip.dy + arrowSize)
        ..strokePath();

      canvas
        ..setFillColor(lineColor)
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(tip.dx - (arrowSize * 0.65), tip.dy + arrowSize)
        ..lineTo(tip.dx + (arrowSize * 0.65), tip.dy + arrowSize)
        ..closePath()
        ..fillPath();
    });
  }
}
