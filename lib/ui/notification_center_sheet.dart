import 'package:flutter/material.dart';

import '../features/features_api.dart';
import '../settings/app_preferences.dart';
import '../tutor/study_progress.dart';

Future<void> showNotificationCenterSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _NotificationCenterSheet(),
  );
}

class _NotificationCenterSheet extends StatefulWidget {
  const _NotificationCenterSheet();

  @override
  State<_NotificationCenterSheet> createState() => _NotificationCenterSheetState();
}

class _NotificationCenterSheetState extends State<_NotificationCenterSheet> {
  bool _loading = true;
  List<AnnouncementItem> _announcements = const [];
  int _dueCards = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final anns = await FeaturesApi.instance.fetchActiveAnnouncements();
    final sm2 = await Sm2Storage.loadAll();
    final now = DateTime.now().millisecondsSinceEpoch;
    final due = sm2.values.where((c) => c.dueEpochMs <= now).length;
    if (mounted) {
      setState(() {
        _announcements = anns;
        _dueCards = due;
        _loading = false;
      });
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
      child: Container(
        margin: const EdgeInsets.all(14),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: palette.hairline),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.notifications_active_rounded, color: accent),
                  const SizedBox(width: 8),
                  Text(
                    en ? 'Notification Center' : 'مركز الإشعارات والتذكيرات',
                    style: TextStyle(color: palette.textPrimary, fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (_loading)
                const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
              else ...[
                _tile(
                  palette,
                  Icons.style_rounded,
                  const Color(0xFF818CF8),
                  en ? 'Spaced Repetition Review' : 'تذكير المراجعة الذكية (SM-2)',
                  _dueCards > 0
                      ? (en ? 'You have $_dueCards flashcard(s) due today!' : 'لديك $_dueCards بطاقة جاهزة للمراجعة اليوم!')
                      : (en ? 'All cards are up to date — great job!' : 'أنت متابع جيداً! لا توجد بطاقات متأخرة حالياً.'),
                ),
                for (final a in _announcements)
                  _tile(
                    palette,
                    Icons.campaign_rounded,
                    const Color(0xFF38BDF8),
                    a.title(en),
                    a.body(en),
                  ),
                if (_announcements.isEmpty)
                  _tile(
                    palette,
                    Icons.check_circle_outline_rounded,
                    const Color(0xFF10B981),
                    en ? 'Admin Announcements' : 'إعلانات الإدارة',
                    en ? 'No new broadcasts right now.' : 'لا توجد إعلانات جديدة في الوقت الحالي.',
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _tile(TobiSurfaceColors palette, IconData icon, Color color, String title, String body) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: palette.surfaceHigh,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(color: palette.textPrimary, fontWeight: FontWeight.w800, fontSize: 13.5)),
                  if (body.isNotEmpty) Text(body, style: TextStyle(color: palette.textMuted, fontSize: 12, height: 1.4)),
                ],
              ),
            ),
          ],
        ),
      );
}
