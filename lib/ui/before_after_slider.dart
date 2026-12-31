import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../settings/app_preferences.dart';

/// Draggable interactive Before / After comparison slider for image editing.
class BeforeAfterImageSlider extends StatefulWidget {
  const BeforeAfterImageSlider({
    super.key,
    required this.beforeBytes,
    required this.afterBytes,
    this.height = 240,
  });

  final Uint8List beforeBytes;
  final Uint8List afterBytes;
  final double height;

  @override
  State<BeforeAfterImageSlider> createState() => _BeforeAfterImageSliderState();
}

class _BeforeAfterImageSliderState extends State<BeforeAfterImageSlider> {
  double _split = 0.5;

  @override
  Widget build(BuildContext context) {
    final en = AppPreferencesController.instance.isEnglish;
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final handleX = (w * _split).clamp(0.0, w);
        return GestureDetector(
          onHorizontalDragUpdate: (details) {
            if (w <= 0) return;
            setState(() {
              _split = ((_split * w + details.delta.dx) / w).clamp(0.04, 0.96);
            });
          },
          onTapDown: (details) {
            if (w <= 0) return;
            setState(() {
              _split = (details.localPosition.dx / w).clamp(0.04, 0.96);
            });
          },
          child: Container(
            height: widget.height,
            decoration: BoxDecoration(
              color: const Color(0xFF0B0F19),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: const Color(0xFF38BDF8).withValues(alpha: 0.45),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.memory(widget.afterBytes, fit: BoxFit.contain),
                ClipRect(
                  clipper: _LeftHalfClipper(widthFactor: _split),
                  child: Image.memory(widget.beforeBytes, fit: BoxFit.contain),
                ),
                // Vertical divider line + draggable knob
                Positioned(
                  left: handleX - 1.2,
                  top: 0,
                  bottom: 0,
                  child: Container(width: 2.4, color: Colors.white),
                ),
                Positioned(
                  left: handleX - 18,
                  top: widget.height / 2 - 18,
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: const Color(0xFF0EA5E9),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2.5),
                      boxShadow: const [
                        BoxShadow(color: Colors.black45, blurRadius: 10),
                      ],
                    ),
                    child: const Icon(
                      Icons.compare_arrows_rounded,
                      size: 19,
                      color: Colors.white,
                    ),
                  ),
                ),
                // Labels
                Positioned(
                  top: 10,
                  left: 10,
                  child: _Tag(en ? 'Before' : 'الأصلية'),
                ),
                Positioned(
                  top: 10,
                  right: 10,
                  child: _Tag(en ? 'After' : 'بعد التعديل',
                      color: const Color(0xFF10B981)),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {this.color = const Color(0xFF0F172A)});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _LeftHalfClipper extends CustomClipper<Rect> {
  const _LeftHalfClipper({required this.widthFactor});
  final double widthFactor;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * widthFactor, size.height);

  @override
  bool shouldReclip(covariant _LeftHalfClipper oldClipper) =>
      oldClipper.widthFactor != widthFactor;
}
