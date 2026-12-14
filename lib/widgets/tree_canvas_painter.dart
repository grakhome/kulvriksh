import 'package:flutter/material.dart';
import '../models/tree_models.dart';

class TreeConnectorPainter extends CustomPainter {
  final Map<String, Offset> nodeCenters;
  final List<TreeRelationship> relationships;
  final Color lineColor;
  final Color spouseColor;

  TreeConnectorPainter({
    required this.nodeCenters,
    required this.relationships,
    required this.lineColor,
    required this.spouseColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final parentPaint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final spousePaint = Paint()
      ..color = spouseColor
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke;

    for (final rel in relationships) {
      final start = nodeCenters[rel.personAId];
      final end = nodeCenters[rel.personBId];
      if (start == null || end == null) continue;

      if (rel.relationType == 'spouse') {
        canvas.drawLine(start, end, spousePaint);
      } else {
        final midY = (start.dy + end.dy) / 2;
        final path = Path()
          ..moveTo(start.dx, start.dy)
          ..cubicTo(start.dx, midY, end.dx, midY, end.dx, end.dy);
        canvas.drawPath(path, parentPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant TreeConnectorPainter oldDelegate) => true;
}
