import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/tree_models.dart';

class _FamilyUnit {
  final Person primary;
  final Person? spouse;
  final List<_FamilyUnit> childUnits;
  double subtreeWidth = 0;
  double centerX = 0;

  _FamilyUnit({
    required this.primary,
    this.spouse,
    required this.childUnits,
  });

  bool get isCouple => spouse != null;
}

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

        const double cardW = 104;
        const double cardH = 48;
        const double coupleGap = 8;
        const double siblingGap = 24;
        const double vGap = 54;

        // 1. Build true hierarchical family-unit tree so parents center over their own kids
        final roots = _buildFamilyForest(people, relationships);

        double measureUnit(_FamilyUnit unit) {
          final double ownWidth =
              unit.isCouple ? (cardW * 2 + coupleGap) : cardW;
          if (unit.childUnits.isEmpty) {
            unit.subtreeWidth = ownWidth;
            return ownWidth;
          }
          double childrenTotalW = 0;
          for (int i = 0; i < unit.childUnits.length; i++) {
            childrenTotalW += measureUnit(unit.childUnits[i]);
            if (i < unit.childUnits.length - 1) {
              childrenTotalW += siblingGap;
            }
          }
          unit.subtreeWidth = math.max(ownWidth, childrenTotalW);
          return unit.subtreeWidth;
        }

        double totalTreeW = 0;
        for (int i = 0; i < roots.length; i++) {
          totalTreeW += measureUnit(roots[i]);
          if (i < roots.length - 1) totalTreeW += siblingGap * 1.5;
        }
        totalTreeW = math.max(totalTreeW, cardW);

        // Assign exact X and generation depth to every person
        final Map<String, Rect> unscaledRects = {};
        final List<_FamilyUnit> allUnits = [];
        int maxDepth = 0;

        void layoutUnit(_FamilyUnit unit, double leftX, int depth) {
          maxDepth = math.max(maxDepth, depth);
          allUnits.add(unit);

          final double ownWidth =
              unit.isCouple ? (cardW * 2 + coupleGap) : cardW;
          final double unitStartX = leftX + (unit.subtreeWidth - ownWidth) / 2;
          final double topY = depth * (cardH + vGap);

          if (unit.isCouple) {
            final isPrimaryFemale =
                unit.primary.gender.toLowerCase() == 'female';
            final leftPerson = isPrimaryFemale ? unit.spouse! : unit.primary;
            final rightPerson = isPrimaryFemale ? unit.primary : unit.spouse!;

            unscaledRects[leftPerson.id] =
                Rect.fromLTWH(unitStartX, topY, cardW, cardH);
            unscaledRects[rightPerson.id] = Rect.fromLTWH(
                unitStartX + cardW + coupleGap, topY, cardW, cardH);
            unit.centerX = unitStartX + ownWidth / 2;
          } else {
            unscaledRects[unit.primary.id] =
                Rect.fromLTWH(unitStartX, topY, cardW, cardH);
            unit.centerX = unitStartX + cardW / 2;
          }

          if (unit.childUnits.isNotEmpty) {
            double childrenTotalW = 0;
            for (int i = 0; i < unit.childUnits.length; i++) {
              childrenTotalW += unit.childUnits[i].subtreeWidth;
              if (i < unit.childUnits.length - 1) childrenTotalW += siblingGap;
            }
            double childCursorX =
                leftX + (unit.subtreeWidth - childrenTotalW) / 2;
            for (final childUnit in unit.childUnits) {
              layoutUnit(childUnit, childCursorX, depth + 1);
              childCursorX += childUnit.subtreeWidth + siblingGap;
            }
          }
        }

        double rootCursorX = 0;
        for (final root in roots) {
          layoutUnit(root, rootCursorX, 0);
          rootCursorX += root.subtreeWidth + siblingGap * 1.5;
        }

        final double totalTreeH = (maxDepth + 1) * cardH + maxDepth * vGap;

        // Use A3 Landscape for wide 30+ member family trees so names & arrows stay crisp
        final pageFormat = (totalTreeW > 780 || people.length > 15)
            ? PdfPageFormat.a3.landscape
            : PdfPageFormat.a4.landscape;

        final double availW = pageFormat.availableWidth - 36;
        final double availH = pageFormat.availableHeight - 68;
        final double scale = math.min(
          1.0,
          math.min(
            availW / math.max(totalTreeW, 1),
            availH / math.max(totalTreeH, 1),
          ),
        );

        final double scaledW = totalTreeW * scale;
        final double scaledH = totalTreeH * scale;

        // Scale all rects in top-down coordinates (top = 0 at top of tree canvas)
        final Map<String, Rect> scaledTopDownRects = {};
        unscaledRects.forEach((id, r) {
          scaledTopDownRects[id] = Rect.fromLTWH(
            r.left * scale,
            r.top * scale,
            r.width * scale,
            r.height * scale,
          );
        });

        pdf.addPage(
          pw.Page(
            pageFormat: pageFormat,
            margin: const pw.EdgeInsets.all(18),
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
                          fontSize: 15,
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
                  pw.SizedBox(height: 10),
                  pw.Expanded(
                    child: pw.Center(
                      child: pw.SizedBox(
                        width: scaledW,
                        height: scaledH,
                        child: pw.Stack(
                          children: [
                            // 1. Member Cards positioned with top-down coordinates
                            ...people.map((person) {
                              final rect = scaledTopDownRects[person.id];
                              if (rect == null) return pw.SizedBox();
                              final isFemale =
                                  person.gender.toLowerCase() == 'female';
                              final borderColor = isFemale
                                  ? PdfColor.fromHex('#B45309')
                                  : PdfColor.fromHex('#0F766E');

                              return pw.Positioned(
                                left: rect.left,
                                top: rect.top,
                                child: pw.Container(
                                  width: rect.width,
                                  height: rect.height,
                                  padding: pw.EdgeInsets.all(3 * scale),
                                  decoration: pw.BoxDecoration(
                                    color: PdfColors.white,
                                    borderRadius:
                                        pw.BorderRadius.circular(6 * scale),
                                    border: pw.Border.all(
                                      color: borderColor,
                                      width: 1.1,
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
                                          fontSize: math.max(6.0, 9.0 * scale),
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
                                                math.max(5.0, 7.0 * scale),
                                            color: PdfColors.grey600,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            }),

                            // 2. Vector Connectors & Downward Arrowheads aligned to exact card coordinates
                            pw.CustomPaint(
                              size: PdfPoint(scaledW, scaledH),
                              painter: (PdfGraphics canvas, PdfPoint size) {
                                _paintAlignedPdfConnectors(
                                  canvas: canvas,
                                  canvasHeight: scaledH,
                                  allUnits: allUnits,
                                  rects: scaledTopDownRects,
                                  scale: scale,
                                );
                              },
                            ),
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

  /// Builds a clean family-unit forest where each couple & their children form one subtree
  static List<_FamilyUnit> _buildFamilyForest(
    List<Person> people,
    List<TreeRelationship> relationships,
  ) {
    if (people.isEmpty) return [];

    // Preserve DB query insertion order via list index
    final Map<String, int> orderIndex = {
      for (int i = 0; i < people.length; i++) people[i].id: i
    };
    final Map<String, Person> byId = {for (final p in people) p.id: p};
    final Map<String, String> spouseOf = {};
    final Map<String, Set<String>> childrenOf = {};
    final Map<String, Set<String>> parentsOf = {};

    for (final r in relationships) {
      if (r.relationType == 'spouse') {
        spouseOf[r.personAId] = r.personBId;
        spouseOf[r.personBId] = r.personAId;
      } else {
        childrenOf.putIfAbsent(r.personAId, () => {}).add(r.personBId);
        parentsOf.putIfAbsent(r.personBId, () => {}).add(r.personAId);
      }
    }

    final Set<String> visited = {};

    _FamilyUnit buildUnitFor(Person person) {
      visited.add(person.id);
      final partnerId = spouseOf[person.id];
      Person? partner;
      if (partnerId != null &&
          byId.containsKey(partnerId) &&
          !visited.contains(partnerId)) {
        partner = byId[partnerId];
        visited.add(partnerId);
      }

      // Collect all children belonging to either partner
      final Set<String> childIds = {
        ...(childrenOf[person.id] ?? const <String>{}),
        if (partner != null) ...(childrenOf[partner.id] ?? const <String>{}),
      };

      final sortedChildren = childIds
          .map((id) => byId[id])
          .whereType<Person>()
          .where((c) => !visited.contains(c.id))
          .toList()
        ..sort((a, b) =>
            (orderIndex[a.id] ?? 0).compareTo(orderIndex[b.id] ?? 0));

      final List<_FamilyUnit> childUnits = [];
      for (final child in sortedChildren) {
        if (!visited.contains(child.id)) {
          childUnits.add(buildUnitFor(child));
        }
      }

      return _FamilyUnit(
        primary: person,
        spouse: partner,
        childUnits: childUnits,
      );
    }

    // Find top-level ancestors (people with no parents in this tree, and whose spouse also has no parents)
    final sortedAll = List<Person>.from(people)
      ..sort((a, b) {
        final cmp = a.generationLevel.compareTo(b.generationLevel);
        return cmp != 0
            ? cmp
            : (orderIndex[a.id] ?? 0).compareTo(orderIndex[b.id] ?? 0);
      });

    final List<_FamilyUnit> roots = [];
    for (final p in sortedAll) {
      if (visited.contains(p.id)) continue;
      final hasParents = (parentsOf[p.id] ?? const <String>{}).isNotEmpty;
      final partnerId = spouseOf[p.id];
      final partnerHasParents = partnerId != null &&
          (parentsOf[partnerId] ?? const <String>{}).isNotEmpty;

      if (!hasParents && !partnerHasParents) {
        roots.add(buildUnitFor(p));
      }
    }

    // Fallback for any disconnected nodes
    for (final p in sortedAll) {
      if (!visited.contains(p.id)) {
        roots.add(buildUnitFor(p));
      }
    }

    return roots;
  }

  static void _paintAlignedPdfConnectors({
    required PdfGraphics canvas,
    required double canvasHeight,
    required List<_FamilyUnit> allUnits,
    required Map<String, Rect> rects,
    required double scale,
  }) {
    // Helper converting top-down Y (0 = top) to PdfGraphics Y (0 = bottom)
    double pdfY(double topDownY) => canvasHeight - topDownY;

    final spouseColor = PdfColor.fromHex('#D97706');
    final branchPalette = [
      PdfColor.fromHex('#0F766E'), // Deep Teal
      PdfColor.fromHex('#1D4ED8'), // Royal Blue
      PdfColor.fromHex('#9333EA'), // Plum
      PdfColor.fromHex('#B45309'), // Amber Brown
      PdfColor.fromHex('#047857'), // Emerald
    ];

    for (int uIdx = 0; uIdx < allUnits.length; uIdx++) {
      final unit = allUnits[uIdx];
      final branchColor = branchPalette[uIdx % branchPalette.length];

      final r1 = rects[unit.primary.id];
      if (r1 == null) continue;

      double parentStartX;
      double parentBottomTopDownY;

      if (unit.spouse != null && rects.containsKey(unit.spouse!.id)) {
        final r2 = rects[unit.spouse!.id]!;
        final leftRect = r1.left < r2.left ? r1 : r2;
        final rightRect = r1.left < r2.left ? r2 : r1;
        final midTopDownY = (leftRect.center.dy + rightRect.center.dy) / 2;

        // Draw gold spouse connector bar & center ring
        canvas
          ..saveContext()
          ..setStrokeColor(spouseColor)
          ..setLineWidth(math.max(1.4, 2.0 * scale))
          ..moveTo(leftRect.right, pdfY(midTopDownY))
          ..lineTo(rightRect.left, pdfY(midTopDownY))
          ..strokePath()
          ..restoreContext();

        final midX = (leftRect.right + rightRect.left) / 2;
        canvas
          ..saveContext()
          ..setFillColor(spouseColor)
          ..drawEllipse(midX, pdfY(midTopDownY), math.max(2.2, 3.0 * scale),
              math.max(2.2, 3.0 * scale))
          ..fillPath()
          ..restoreContext();

        parentStartX = midX;
        parentBottomTopDownY = math.max(leftRect.bottom, rightRect.bottom);
      } else {
        parentStartX = r1.center.dx;
        parentBottomTopDownY = r1.bottom;
      }

      if (unit.childUnits.isEmpty) continue;

      // Collect top-center points of this couple's direct children
      final List<Offset> childTopCenters = [];
      for (final childUnit in unit.childUnits) {
        final childRect = rects[childUnit.primary.id];
        if (childRect != null) {
          childTopCenters.add(Offset(childRect.center.dx, childRect.top));
        }
      }
      if (childTopCenters.isEmpty) continue;

      // Stagger bus Y slightly per unit so adjacent family buses never overlap
      final double firstChildTopY = childTopCenters.first.dy;
      final double gapHeight = firstChildTopY - parentBottomTopDownY;
      final double staggerOffset = ((uIdx % 3) - 1) * (gapHeight * 0.12);
      final double busTopDownY =
          parentBottomTopDownY + (gapHeight * 0.48) + staggerOffset;

      final double arrowH = math.max(6.5, 8.5 * scale);
      final double arrowHalfW = math.max(3.8, 5.0 * scale);

      // 1. Vertical stem down from couple midpoint to bus line
      canvas
        ..saveContext()
        ..setStrokeColor(branchColor)
        ..setLineWidth(math.max(1.2, 1.6 * scale))
        ..moveTo(parentStartX, pdfY(parentBottomTopDownY))
        ..lineTo(parentStartX, pdfY(busTopDownY))
        ..strokePath()
        ..restoreContext();

      // 2. Horizontal bus spanning only across THIS couple's children
      double minBusX = parentStartX;
      double maxBusX = parentStartX;
      for (final pt in childTopCenters) {
        minBusX = math.min(minBusX, pt.dx);
        maxBusX = math.max(maxBusX, pt.dx);
      }

      if ((maxBusX - minBusX).abs() > 0.5) {
        canvas
          ..saveContext()
          ..setStrokeColor(branchColor)
          ..setLineWidth(math.max(1.2, 1.6 * scale))
          ..moveTo(minBusX, pdfY(busTopDownY))
          ..lineTo(maxBusX, pdfY(busTopDownY))
          ..strokePath()
          ..restoreContext();
      }

      // 3. Drop vertical stem + solid downward arrowhead onto each child's top edge
      for (final tipPt in childTopCenters) {
        final double tipX = tipPt.dx;
        final double tipTopDownY = tipPt.dy - 0.5;
        final double baseTopDownY = tipTopDownY - arrowH;

        canvas
          ..saveContext()
          ..setStrokeColor(branchColor)
          ..setLineWidth(math.max(1.2, 1.6 * scale))
          ..moveTo(tipX, pdfY(busTopDownY))
          ..lineTo(tipX, pdfY(baseTopDownY))
          ..strokePath()
          ..restoreContext();

        // Filled downward arrowhead triangle pointing directly at child card
        canvas
          ..saveContext()
          ..setFillColor(branchColor)
          ..setStrokeColor(branchColor)
          ..setLineWidth(0.7)
          ..moveTo(tipX, pdfY(tipTopDownY))
          ..lineTo(tipX - arrowHalfW, pdfY(baseTopDownY))
          ..lineTo(tipX + arrowHalfW, pdfY(baseTopDownY))
          ..closePath()
          ..fillAndStrokePath()
          ..restoreContext();
      }
    }
  }
}
