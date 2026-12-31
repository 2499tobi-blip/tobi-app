import 'package:flutter/material.dart';

import '../features/super_tools_api.dart';
import '../settings/app_preferences.dart';

Future<void> showSystemStatusDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _SystemStatusDialog(),
  );
}

class _SystemStatusDialog extends StatefulWidget {
  const _SystemStatusDialog();

  @override
  State<_SystemStatusDialog> createState() => _SystemStatusDialogState();
}

class _SystemStatusDialogState extends State<_SystemStatusDialog> {
  bool _loading = true;
  Map<String, dynamic>? _status;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await SuperToolsApi.instance.fetchStatus();
    if (mounted) {
      setState(() {
        _status = res;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final ok = _status?['ok'] == true;
    final color = ok ? const Color(0xFF10B981) : const Color(0xFFF59E0B);

    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: palette.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            Icon(Icons.monitor_heart_rounded, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                en ? 'Live System Status' : 'حالة النظام المباشرة',
                style: TextStyle(color: palette.textPrimary, fontSize: 17, fontWeight: FontWeight.w800),
              ),
            ),
            IconButton(
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh_rounded, size: 19),
            ),
          ],
        ),
        content: SizedBox(
          width: 340,
          child: _loading
              ? const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
              : _status == null
                  ? Text(
                      en ? 'Offline mode — backend unreachable. Offline tools & games remain available.' : 'وضع أوفلاين — لا يوجد اتصال بالخادم حالياً، وتظل الأدوات والألعاب المحلية متاحة.',
                      style: TextStyle(color: palette.textMuted),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _row(en ? 'API Service' : 'واجهة API', '${_status!['api']}', const Color(0xFF10B981), palette),
                        _row(en ? 'Database' : 'قاعدة البيانات', '${_status!['database']}', ok ? const Color(0xFF10B981) : const Color(0xFFF43F5E), palette),
                        _row(en ? 'AI Engine' : 'مزوّد الذكاء', '${_status!['ai_provider']}'.toUpperCase(), const Color(0xFF38BDF8), palette),
                        _row(en ? 'Response Latency' : 'زمن الاستجابة', '${_status!['latency_ms']} ms', const Color(0xFF818CF8), palette),
                        _row(en ? 'Free Disk' : 'المساحة الحرة', '${_status!['disk_free_mb']} MB', const Color(0xFFF59E0B), palette),
                        _row(en ? 'Uptime' : 'مدة التشغيل', '${_status!['uptime_sec']} s', palette.textMuted, palette),
                        _row(en ? 'Version' : 'الإصدار', 'v${_status!['version']}', const Color(0xFF14B8A6), palette),
                      ],
                    ),
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(context), child: Text(en ? 'Close' : 'إغلاق')),
        ],
      ),
    );
  }

  Widget _row(String label, String value, Color color, TobiSurfaceColors palette) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: TextStyle(color: palette.textMuted, fontSize: 13)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(value, textDirection: TextDirection.ltr, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 11.5)),
            ),
          ],
        ),
      );
}
