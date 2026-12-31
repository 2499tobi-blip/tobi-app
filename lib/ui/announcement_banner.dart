import 'package:flutter/material.dart';

import '../features/features_api.dart';
import '../settings/app_preferences.dart';

class AnnouncementBanner extends StatefulWidget {
  const AnnouncementBanner({super.key});

  @override
  State<AnnouncementBanner> createState() => _AnnouncementBannerState();
}

class _AnnouncementBannerState extends State<AnnouncementBanner> {
  AnnouncementItem? _active;
  final Set<String> _dismissed = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await FeaturesApi.instance.fetchActiveAnnouncements();
    if (!mounted) return;
    final next = list.where((a) => !_dismissed.contains(a.id)).firstOrNull;
    if (next != null) setState(() => _active = next);
  }

  @override
  Widget build(BuildContext context) {
    final ann = _active;
    if (ann == null || _dismissed.contains(ann.id)) {
      return const SizedBox.shrink();
    }
    return AnimatedBuilder(
      animation: AppPreferencesController.instance,
      builder: (context, _) {
        final en = AppPreferencesController.instance.isEnglish;
        final color = switch (ann.level) {
          'warning' => const Color(0xFFF59E0B),
          'success' => const Color(0xFF10B981),
          'promo' => const Color(0xFF818CF8),
          _ => const Color(0xFF38BDF8),
        };
        return Container(
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withValues(alpha: 0.45)),
          ),
          child: Row(
            children: [
              Icon(Icons.campaign_rounded, color: color, size: 19),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      ann.title(en),
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    ),
                    if (ann.body(en).isNotEmpty)
                      Text(
                        ann.body(en),
                        style: const TextStyle(fontSize: 11.5),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _dismissed.add(ann.id)),
                icon: Icon(Icons.close_rounded, size: 16, color: color),
              ),
            ],
          ),
        );
      },
    );
  }
}
