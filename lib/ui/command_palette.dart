import 'package:flutter/material.dart';

import '../settings/app_preferences.dart';

class CommandPaletteAction {
  const CommandPaletteAction({
    required this.id,
    required this.titleAr,
    required this.titleEn,
    required this.icon,
    required this.onRun,
    this.shortcut,
  });

  final String id;
  final String titleAr;
  final String titleEn;
  final IconData icon;
  final VoidCallback onRun;
  final String? shortcut;

  String title(bool en) => en ? titleEn : titleAr;
}

Future<void> showTobiCommandPalette(
  BuildContext context, {
  required List<CommandPaletteAction> actions,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _CommandPaletteDialog(actions: actions),
  );
}

class _CommandPaletteDialog extends StatefulWidget {
  const _CommandPaletteDialog({required this.actions});

  final List<CommandPaletteAction> actions;

  @override
  State<_CommandPaletteDialog> createState() => _CommandPaletteDialogState();
}

class _CommandPaletteDialogState extends State<_CommandPaletteDialog> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final accent = palette.resolveAccent(const Color(0xFF38BDF8));
    final q = _search.text.trim().toLowerCase();
    final filtered = widget.actions.where((a) {
      if (q.isEmpty) return true;
      return a.titleAr.toLowerCase().contains(q) ||
          a.titleEn.toLowerCase().contains(q) ||
          a.id.toLowerCase().contains(q);
    }).toList(growable: false);

    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 48),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 460),
          child: Container(
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: accent.withValues(alpha: 0.45)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.42),
                  blurRadius: 34,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: TextField(
                    controller: _search,
                    autofocus: true,
                    style: TextStyle(color: palette.textPrimary),
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded, color: accent),
                      hintText: en
                          ? 'Type a command, tab, theme, or tool...'
                          : 'ابحث عن أمر أو تبويب أو أداة أو إعداد...',
                      suffixIcon: Container(
                        margin: const EdgeInsets.all(8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: palette.chipFill,
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(color: palette.hairline),
                        ),
                        child: Text(
                          'ESC',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: palette.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Divider(height: 1, color: palette.hairline),
                Flexible(
                  child: Material(
                    type: MaterialType.transparency,
                    child: ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.all(8),
                      itemCount: filtered.length,
                      itemBuilder: (_, idx) {
                        final action = filtered[idx];
                        return ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          leading: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(action.icon, color: accent, size: 18),
                          ),
                          title: Text(
                            action.title(en),
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                          trailing: action.shortcut == null
                              ? null
                              : Text(
                                  action.shortcut!,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: palette.textMuted,
                                  ),
                                ),
                          onTap: () {
                            Navigator.of(context).pop();
                            action.onRun();
                          },
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
