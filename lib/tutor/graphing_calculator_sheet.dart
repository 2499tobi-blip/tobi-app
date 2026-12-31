import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../settings/app_preferences.dart';

/// Pure-Dart safe math evaluator supporting + - * / ^ ( ), sin, cos, tan, sqrt, abs, log, ln, exp, pi, e, and variable x.
double evalMathExpr(String raw, {double x = 0}) {
  final tokens = _tokenize(raw.replaceAll('π', 'pi').replaceAll('×', '*').replaceAll('÷', '/'));
  final parser = _MathParser(tokens, x);
  return parser.parseExpr();
}

List<String> _tokenize(String s) {
  final out = <String>[];
  var i = 0;
  while (i < s.length) {
    final c = s[i];
    if (c.trim().isEmpty) {
      i++;
      continue;
    }
    if ('+-*/^(),'.contains(c)) {
      out.add(c);
      i++;
      continue;
    }
    if (RegExp(r'[0-9.]').hasMatch(c)) {
      final start = i;
      while (i < s.length && RegExp(r'[0-9.]').hasMatch(s[i])) {
        i++;
      }
      out.add(s.substring(start, i));
      continue;
    }
    if (RegExp(r'[a-zA-Z]').hasMatch(c)) {
      final start = i;
      while (i < s.length && RegExp(r'[a-zA-Z]').hasMatch(s[i])) {
        i++;
      }
      out.add(s.substring(start, i).toLowerCase());
      continue;
    }
    i++;
  }
  return out;
}

class _MathParser {
  _MathParser(this.tokens, this.x);
  final List<String> tokens;
  final double x;
  int pos = 0;

  String? get peek => pos < tokens.length ? tokens[pos] : null;
  String next() => tokens[pos++];

  double parseExpr() {
    var left = parseTerm();
    while (peek == '+' || peek == '-') {
      final op = next();
      final right = parseTerm();
      left = op == '+' ? left + right : left - right;
    }
    return left;
  }

  double parseTerm() {
    var left = parsePower();
    while (peek == '*' || peek == '/') {
      final op = next();
      final right = parsePower();
      left = op == '*' ? left * right : left / right;
    }
    return left;
  }

  double parsePower() {
    var base = parseUnary();
    if (peek == '^') {
      next();
      final exp = parsePower();
      base = math.pow(base, exp).toDouble();
    }
    return base;
  }

  double parseUnary() {
    if (peek == '-') {
      next();
      return -parseUnary();
    }
    if (peek == '+') {
      next();
      return parseUnary();
    }
    return parsePrimary();
  }

  double parsePrimary() {
    final t = peek;
    if (t == null) return 0;
    if (t == '(') {
      next();
      final v = parseExpr();
      if (peek == ')') next();
      return v;
    }
    final numVal = double.tryParse(t);
    if (numVal != null) {
      next();
      return numVal;
    }
    next();
    if (t == 'x') return x;
    if (t == 'pi') return math.pi;
    if (t == 'e') return math.e;
    if (peek == '(') {
      next();
      final arg = parseExpr();
      if (peek == ')') next();
      return switch (t) {
        'sin' => math.sin(arg),
        'cos' => math.cos(arg),
        'tan' => math.tan(arg),
        'sqrt' => math.sqrt(arg),
        'abs' => arg.abs(),
        'ln' => math.log(arg),
        'log' => math.log(arg) / math.ln10,
        'exp' => math.exp(arg),
        _ => double.nan,
      };
    }
    return double.nan;
  }
}

Future<void> showGraphingCalculatorSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const GraphingCalculatorSheet(),
  );
}

class GraphingCalculatorSheet extends StatefulWidget {
  const GraphingCalculatorSheet({super.key});

  @override
  State<GraphingCalculatorSheet> createState() => _GraphingCalculatorSheetState();
}

class _GraphingCalculatorSheetState extends State<GraphingCalculatorSheet> {
  final _exprCtrl = TextEditingController(text: 'sin(x) * 2');
  double _zoom = 10.0;
  String _resultText = '';

  @override
  void initState() {
    super.initState();
    _recalc();
  }

  @override
  void dispose() {
    _exprCtrl.dispose();
    super.dispose();
  }

  void _recalc() {
    try {
      final expr = _exprCtrl.text.trim();
      final val = evalMathExpr(expr, x: 0);
      setState(() {
        _resultText = val.isFinite ? val.toStringAsFixed(4).replaceFirst(RegExp(r'\.?0+$'), '') : 'Undefined';
      });
    } catch (_) {
      setState(() => _resultText = 'Err');
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final accent = palette.resolveAccent(const Color(0xFF38BDF8));

    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: DraggableScrollableSheet(
        initialChildSize: 0.84,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (_, scrollCtrl) => Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: palette.hairline),
          ),
          child: SingleChildScrollView(
            controller: scrollCtrl,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(color: palette.hairline, borderRadius: BorderRadius.circular(99)),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.show_chart_rounded, color: accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        en ? 'Scientific & Graphing Calculator' : 'الحاسبة العلمية وراسم الدوال',
                        style: TextStyle(color: palette.textPrimary, fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                    ),
                    Chip(
                      label: Text('f(0) = $_resultText', textDirection: TextDirection.ltr, style: TextStyle(color: accent, fontWeight: FontWeight.w800, fontSize: 11.5)),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _exprCtrl,
                  textDirection: TextDirection.ltr,
                  onChanged: (_) => _recalc(),
                  decoration: InputDecoration(
                    prefixText: 'f(x) = ',
                    hintText: 'x^2 - 4, sin(x), sqrt(abs(x))',
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.clear_rounded),
                      onPressed: () {
                        _exprCtrl.clear();
                        _recalc();
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final preset in ['x^2 - 3', 'sin(x) * 2', 'cos(x) + 0.5*x', 'sqrt(abs(x))', 'log(abs(x)+1)*3'])
                      ActionChip(
                        label: Text(preset, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 11)),
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          _exprCtrl.text = preset;
                          _recalc();
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  height: 260,
                  decoration: BoxDecoration(
                    color: palette.isLight ? Colors.white : const Color(0xFF0B1120),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: accent.withValues(alpha: 0.4)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: CustomPaint(
                    painter: _FunctionGraphPainter(
                      expression: _exprCtrl.text.trim(),
                      range: _zoom,
                      accent: accent,
                      gridColor: palette.hairline.withValues(alpha: 0.35),
                      axisColor: palette.textMuted.withValues(alpha: 0.7),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text(en ? 'Zoom Range' : 'نطاق المحاور', style: TextStyle(color: palette.textMuted, fontSize: 12)),
                    Expanded(
                      child: Slider(
                        value: _zoom,
                        min: 3,
                        max: 25,
                        divisions: 22,
                        label: '±${_zoom.round()}',
                        onChanged: (v) => setState(() => _zoom = v),
                      ),
                    ),
                    Text('±${_zoom.round()}', textDirection: TextDirection.ltr, style: TextStyle(color: palette.textPrimary, fontWeight: FontWeight.w700)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FunctionGraphPainter extends CustomPainter {
  _FunctionGraphPainter({
    required this.expression,
    required this.range,
    required this.accent,
    required this.gridColor,
    required this.axisColor,
  });

  final String expression;
  final double range;
  final Color accent;
  final Color gridColor;
  final Color axisColor;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final gridPaint = Paint()..color = gridColor..strokeWidth = 0.8;
    for (var i = -5; i <= 5; i++) {
      final gx = cx + (i / 5) * cx;
      final gy = cy + (i / 5) * cy;
      canvas.drawLine(Offset(gx, 0), Offset(gx, size.height), gridPaint);
      canvas.drawLine(Offset(0, gy), Offset(size.width, gy), gridPaint);
    }
    final axisPaint = Paint()..color = axisColor..strokeWidth = 1.4;
    canvas.drawLine(Offset(0, cy), Offset(size.width, cy), axisPaint);
    canvas.drawLine(Offset(cx, 0), Offset(cx, size.height), axisPaint);

    if (expression.isEmpty) return;
    final linePaint = Paint()
      ..color = accent
      ..strokeWidth = 2.6
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;
    final path = Path();
    var penDown = false;
    final steps = size.width.round().clamp(120, 600);
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      final x = -range + t * (2 * range);
      double y;
      try {
        y = evalMathExpr(expression, x: x);
      } catch (_) {
        penDown = false;
        continue;
      }
      if (!y.isFinite || y.abs() > range * 6) {
        penDown = false;
        continue;
      }
      final px = t * size.width;
      final py = cy - (y / range) * cy;
      if (!penDown) {
        path.moveTo(px, py);
        penDown = true;
      } else {
        path.lineTo(px, py);
      }
    }
    canvas.drawPath(path, linePaint);
  }

  @override
  bool shouldRepaint(covariant _FunctionGraphPainter old) =>
      old.expression != expression || old.range != range || old.accent != accent;
}
