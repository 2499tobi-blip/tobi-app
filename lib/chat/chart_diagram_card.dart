import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../settings/app_preferences.dart';

class ChartDatum {
  const ChartDatum({required this.label, required this.value});
  final String label;
  final double value;
}

/// Extracts simple "label: number" or markdown table numeric rows from AI text.
List<ChartDatum> extractChartDataFromText(String text) {
  final results = <ChartDatum>[];
  final numRe = RegExp(r'(-?\d+(?:\.\d+)?)');
  for (final rawLine in text.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('|--') || line.startsWith('```')) continue;
    if (line.startsWith('|') && line.endsWith('|')) {
      final cols = line
          .split('|')
          .map((c) => c.trim())
          .where((c) => c.isNotEmpty)
          .toList();
      if (cols.length >= 2) {
        final m = numRe.firstMatch(cols[1].replaceAll(',', ''));
        if (m != null) {
          final v = double.tryParse(m.group(1)!);
          if (v != null && v.isFinite) {
            results.add(ChartDatum(label: cols[0], value: v.abs()));
          }
        }
      }
      continue;
    }
    if (line.contains(':') && line.length < 70) {
      final parts = line.replaceFirst(RegExp(r'^[-*•\d.]+\s*'), '').split(':');
      if (parts.length == 2) {
        final m = numRe.firstMatch(parts[1].replaceAll(',', ''));
        if (m != null) {
          final v = double.tryParse(m.group(1)!);
          if (v != null && v.isFinite && parts[0].trim().isNotEmpty) {
            results.add(ChartDatum(label: parts[0].trim(), value: v.abs()));
          }
        }
      }
    }
    if (results.length >= 8) break;
  }
  return results.length >= 2 ? results : const [];
}

Future<void> showChartDialog(BuildContext context, List<ChartDatum> data) {
  return showDialog<void>(
    context: context,
    builder: (ctx) {
      final prefs = AppPreferencesController.instance;
      final en = prefs.isEnglish;
      final palette = TobiSurfaceColors.of(prefs.isLightMode);
      final maxVal = data.fold<double>(0.0001, (a, b) => math.max(a, b.value));
      final colors = [
        const Color(0xFF38BDF8),
        const Color(0xFF818CF8),
        const Color(0xFF10B981),
        const Color(0xFFF59E0B),
        const Color(0xFFF43F5E),
        const Color(0xFF14B8A6),
      ];
      return Directionality(
        textDirection: en ? TextDirection.ltr : TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: palette.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Row(
            children: [
              const Icon(Icons.bar_chart_rounded, color: Color(0xFF38BDF8)),
              const SizedBox(width: 8),
              Text(
                en ? 'Quick Visual Chart' : 'رسم بياني سريع للبيانات',
                style: TextStyle(color: palette.textPrimary, fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < data.length; i++) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Text(
                                data[i].label,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: palette.textPrimary, fontSize: 12.5, fontWeight: FontWeight.w700),
                              ),
                            ),
                            Text(
                              data[i].value.toStringAsFixed(data[i].value % 1 == 0 ? 0 : 1),
                              style: TextStyle(color: colors[i % colors.length], fontSize: 12, fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: (data[i].value / maxVal).clamp(0.03, 1.0),
                            minHeight: 10,
                            color: colors[i % colors.length],
                            backgroundColor: palette.chipFill,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(en ? 'Close' : 'إغلاق'),
            ),
          ],
        ),
      );
    },
  );
}
