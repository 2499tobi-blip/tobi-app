import 'package:flutter/material.dart';

import '../games/achievements_and_sudoku.dart';
import '../local_api.dart';
import '../memory/memory_sheet.dart';
import '../platform/display_rate.dart';
import '../platform/file_saver.dart';
import '../ui/feedback_section.dart';
import '../ui/shortcuts_dialog.dart';
import '../ui/system_status_dialog.dart';
import '../voice/voice_catalog.dart';
import '../voice/voice_sheets.dart';
import 'app_lock_dialog.dart';
import 'app_preferences.dart';
import 'backup_restore_card.dart';
import 'font_catalog.dart';
import 'liquid_glass_mode_card.dart';

/// Modern collapsible Settings Dashboard supporting Dark/Light appearance
/// previews, Arabic/English language switching, adaptive refresh rate, AI voice
/// selection, theme studio, live assistant, account access, and official feedback.
class TobiSettingsHub extends StatefulWidget {
  const TobiSettingsHub({
    super.key,
    required this.accentColor,
    required this.selectedVoiceId,
    required this.autoSpeak,
    required this.playbackRate,
    required this.previewingVoiceId,
    required this.wakeWordEnabled,
    required this.isGuest,
    required this.user,
    required this.onSelectVoice,
    required this.onToggleAutoSpeak,
    required this.onChangeRate,
    required this.onPreviewVoice,
    required this.onOpenThemeStudio,
    required this.onOpenLiveAssistant,
    required this.onToggleWakeWord,
    required this.onOpenProfile,
    required this.onOpenUrl,
    required this.onShareWhatsApp,
    required this.onShareEmail,
  });

  final Color accentColor;
  final String selectedVoiceId;
  final bool autoSpeak;
  final double playbackRate;
  final String? previewingVoiceId;
  final bool wakeWordEnabled;
  final bool isGuest;
  final LocalUser? user;
  final Future<void> Function(String voiceId) onSelectVoice;
  final Future<void> Function(bool enabled) onToggleAutoSpeak;
  final Future<void> Function(double rate) onChangeRate;
  final Future<void> Function(VoiceOption voice) onPreviewVoice;
  final VoidCallback onOpenThemeStudio;
  final VoidCallback onOpenLiveAssistant;
  final Future<void> Function(bool enabled) onToggleWakeWord;
  final VoidCallback onOpenProfile;
  final Future<bool> Function(String url) onOpenUrl;
  final ShareWhatsAppCardCallback? onShareWhatsApp;
  final ShareEmailCardCallback? onShareEmail;

  @override
  State<TobiSettingsHub> createState() => _TobiSettingsHubState();
}

class _TobiSettingsHubState extends State<TobiSettingsHub> {
  final Set<String> _expanded = <String>{};

  void _toggleSection(String id) {
    setState(() {
      if (_expanded.contains(id)) {
        _expanded.remove(id);
      } else {
        _expanded.add(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final rateCtrl = DisplayRateController.instance;

    return AnimatedBuilder(
      animation: Listenable.merge([prefs, rateCtrl]),
      builder: (context, _) {
        final palette = TobiSurfaceColors.of(prefs.isLightMode);
        final accent = palette.resolveAccent(widget.accentColor);
        final voice = findVoiceById(widget.selectedVoiceId);
        final en = prefs.isEnglish;
        final rateLabel = rateCtrl.isAutoMode
            ? (en
                ? 'Auto • ${rateCtrl.currentRateHz.round()}Hz'
                : 'تلقائي • ${rateCtrl.currentRateHz.round()} Hz')
            : '${rateCtrl.currentRateHz.round()} Hz';

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeroBanner(palette, accent, prefs, rateLabel, voice),
                  const SizedBox(height: 14),

                  // 1. Appearance (Dark Mode / Light Mode)
                  _SettingsAccordionCard(
                    id: 'appearance',
                    expanded: _expanded.contains('appearance'),
                    onTap: () => _toggleSection('appearance'),
                    palette: palette,
                    icon: prefs.isLightMode
                        ? Icons.light_mode_rounded
                        : Icons.dark_mode_rounded,
                    iconColor: prefs.isLightMode
                        ? const Color(0xFFF59E0B)
                        : const Color(0xFF818CF8),
                    title: en ? 'Appearance' : 'المظهر والوضع',
                    subtitle: en
                        ? 'Switch between Dark and Light mode'
                        : 'التبديل بين الوضع الداكن والفاتح',
                    badge: prefs.isLightMode
                        ? (en ? 'Light' : 'فاتح')
                        : (en ? 'Dark' : 'داكن'),
                    child: _buildAppearanceSelector(palette, accent, prefs),
                  ),
                  const SizedBox(height: 10),

                  // 2. Language (Arabic / English)
                  _SettingsAccordionCard(
                    id: 'language',
                    expanded: _expanded.contains('language'),
                    onTap: () => _toggleSection('language'),
                    palette: palette,
                    icon: Icons.language_rounded,
                    iconColor: const Color(0xFF10B981),
                    title: en ? 'Language' : 'اللغة',
                    subtitle: en
                        ? 'Choose app interface language'
                        : 'اختر لغة واجهة التطبيق (العربية / الإنجليزية)',
                    badge: en ? 'English' : 'العربية',
                    child: _buildLanguageSelector(palette, accent, prefs),
                  ),
                  const SizedBox(height: 10),

                  // 3. Fonts (9 Arabic + 9 English)
                  _SettingsAccordionCard(
                    id: 'fonts',
                    expanded: _expanded.contains('fonts'),
                    onTap: () => _toggleSection('fonts'),
                    palette: palette,
                    icon: Icons.font_download_rounded,
                    iconColor: const Color(0xFF38BDF8),
                    title: en ? 'App Fonts' : 'خطوط التطبيق',
                    subtitle: en
                        ? '9 Arabic & 9 English typography styles'
                        : '9 خطوط عربية و9 خطوط إنجليزية عالية الوضوح',
                    badge: en
                        ? TobiFontCatalog.findEnglishFont(
                            prefs.englishFontFamily,
                          ).labelEn
                        : TobiFontCatalog.findArabicFont(
                            prefs.arabicFontFamily,
                          ).family,
                    child: _buildFontsSelector(palette, accent, prefs),
                  ),
                  const SizedBox(height: 10),

                  // 2b. Smart Long-Term Memory (#1)
                  _SettingsAccordionCard(
                    id: 'memory',
                    expanded: _expanded.contains('memory'),
                    onTap: () => _toggleSection('memory'),
                    palette: palette,
                    icon: Icons.psychology_rounded,
                    iconColor: const Color(0xFF818CF8),
                    title: en ? 'Smart Memory' : 'ذاكرة توبي الذكية',
                    subtitle: en
                        ? 'View or manage what Tobi remembers about you'
                        : 'إدارة المعلومات التي يتذكّرها توبي عنك بين الجلسات',
                    badge: en ? 'AI Memory' : 'ذاكرة',
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FilledButton.icon(
                        onPressed: () => showSmartMemorySheet(context),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF6366F1),
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.psychology_rounded, size: 18),
                        label: Text(
                          en
                              ? 'Manage What Tobi Remembers'
                              : 'فتح: ماذا يتذكّر توبي عنك؟',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // 3. Display Refresh Rate
                  _SettingsAccordionCard(
                    id: 'display_rate',
                    expanded: _expanded.contains('display_rate'),
                    onTap: () => _toggleSection('display_rate'),
                    palette: palette,
                    icon: Icons.speed_rounded,
                    iconColor: accent,
                    title: en ? 'Display Refresh Rate' : 'معدل تحديث الشاشة',
                    subtitle: en
                        ? 'Adaptive (${rateCtrl.minRateHz.round()}–${rateCtrl.maxRateHz.round()}Hz device auto)'
                        : rateCtrl.rangeSummary,
                    badge: rateLabel,
                    child: _buildRefreshRateBody(palette, accent, rateCtrl, en),
                  ),
                  const SizedBox(height: 10),

                  // 4. AI Voice Selection
                  _SettingsAccordionCard(
                    id: 'voice',
                    expanded: _expanded.contains('voice'),
                    onTap: () => _toggleSection('voice'),
                    palette: palette,
                    icon: Icons.record_voice_over_rounded,
                    iconColor: const Color(0xFFEC4899),
                    title: en ? 'Voice Selection' : 'اختيار الصوت',
                    subtitle: en
                        ? 'Auto-speak, speech speed, and AI voices'
                        : 'النطق التلقائي وسرعة الصوت وأصوات الذكاء الاصطناعي',
                    badge: voice.localizedName(en),
                    child: Theme(
                      data: Theme.of(context).copyWith(
                        brightness: prefs.isLightMode
                            ? Brightness.light
                            : Brightness.dark,
                      ),
                      child: VoiceSettingsPanel(
                        embedded: true,
                        selectedVoiceId: widget.selectedVoiceId,
                        autoSpeak: widget.autoSpeak,
                        playbackRate: widget.playbackRate,
                        previewingVoiceId: widget.previewingVoiceId,
                        onSelectVoice: widget.onSelectVoice,
                        onToggleAutoSpeak: widget.onToggleAutoSpeak,
                        onChangeRate: widget.onChangeRate,
                        onPreviewVoice: widget.onPreviewVoice,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // 5. Customization & Smart Controls
                  _SettingsAccordionCard(
                    id: 'customization',
                    expanded: _expanded.contains('customization'),
                    onTap: () => _toggleSection('customization'),
                    palette: palette,
                    icon: Icons.palette_rounded,
                    iconColor: const Color(0xFFA78BFA),
                    title: en
                        ? 'Themes, Live & Account'
                        : 'السمات وتوبي لايف والحساب',
                    subtitle: en
                        ? 'Theme studio, wake word, live screen & profile'
                        : 'تخصيص الألوان، النداء الصوتي، توبي لايف، والبروفايل',
                    badge: widget.isGuest
                        ? (en ? 'Guest' : 'ضيف')
                        : (widget.user?.preferredName ?? 'Tobi'),
                    child: _buildQuickControlsBody(palette, accent, en),
                  ),
                  const SizedBox(height: 10),

                  // 6. Display Density & Text Scale (#37)
                  _SettingsAccordionCard(
                    id: 'density',
                    expanded: _expanded.contains('density'),
                    onTap: () => _toggleSection('density'),
                    palette: palette,
                    icon: Icons.text_fields_rounded,
                    iconColor: const Color(0xFF38BDF8),
                    title: en ? 'Font Size & Chat Density' : 'حجم الخط وكثافة العرض',
                    subtitle: en
                        ? 'Adjust reading scale and compact message spacing'
                        : 'تحكّم في مقياس الخط والمسافات بين الرسائل لراحة العين',
                    badge: '${(prefs.fontScale * 100).round()}%',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Text(en ? 'Scale' : 'المقياس', style: TextStyle(color: palette.textMuted, fontSize: 12.5)),
                            Expanded(
                              child: Slider(
                                value: prefs.fontScale,
                                min: 0.88,
                                max: 1.22,
                                divisions: 17,
                                onChanged: prefs.setFontScale,
                              ),
                            ),
                            Text('${(prefs.fontScale * 100).round()}%', style: TextStyle(color: accent, fontWeight: FontWeight.w800)),
                          ],
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: prefs.compactMessages,
                          onChanged: prefs.setCompactMessages,
                          title: Text(en ? 'Compact chat bubbles' : 'فقاعات محادثة مدمجة', style: TextStyle(color: palette.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w700)),
                          subtitle: Text(en ? 'Show more messages on screen at once' : 'عرض عدد أكبر من الرسائل على الشاشة', style: TextStyle(color: palette.textMuted, fontSize: 11.5)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // 7. Security, Backup & System (#39, #40, #42, #36, #32)
                  _SettingsAccordionCard(
                    id: 'security_backup',
                    expanded: _expanded.contains('security_backup'),
                    onTap: () => _toggleSection('security_backup'),
                    palette: palette,
                    icon: Icons.security_rounded,
                    iconColor: const Color(0xFF14B8A6),
                    title: en ? 'Security, Backup & Status' : 'الأمان والنسخ الاحتياطي وحالة النظام',
                    subtitle: en
                        ? 'PIN app lock, JSON backup/restore, badges & diagnostics'
                        : 'قفل برمز PIN، تصدير/استعادة البيانات، الإنجازات، وحالة الخادم',
                    badge: en ? 'Pro' : 'متقدم',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.tonalIcon(
                              onPressed: () => showManageAppLockDialog(context),
                              icon: const Icon(Icons.lock_rounded, size: 17),
                              label: Text(en ? 'PIN App Lock' : 'قفل برمز PIN'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => showSystemStatusDialog(context),
                              icon: const Icon(Icons.monitor_heart_rounded, size: 17),
                              label: Text(en ? 'System Status' : 'حالة النظام'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => showAchievementsSheet(context),
                              icon: const Icon(Icons.emoji_events_rounded, size: 17),
                              label: Text(en ? 'Achievements' : 'الإنجازات'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => showShortcutsDialog(context),
                              icon: const Icon(Icons.keyboard_rounded, size: 17),
                              label: Text(en ? 'Shortcuts' : 'الاختصارات'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        const BackupRestoreActions(),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // 8. Complaint & Rating
                  _SettingsAccordionCard(
                    id: 'feedback',
                    expanded: _expanded.contains('feedback'),
                    onTap: () => _toggleSection('feedback'),
                    palette: palette,
                    icon: Icons.star_rate_rounded,
                    iconColor: const Color(0xFFF59E0B),
                    title: en ? 'Complaint & Rating' : 'الشكوى والتقييم',
                    subtitle: en
                        ? 'Send an official 5-star rating or note'
                        : 'إرسال تقييم رسمي أو شكوى مباشرة لإدارة التطبيق',
                    badge: en ? 'Official' : 'رسمي',
                    child: SettingsFeedbackHub(
                      accentColor: accent,
                      onSubmitFeedback: (
                        comment, {
                        rating,
                        category,
                        cardImageBase64,
                      }) =>
                          LocalApiClient.instance.submitFeedback(
                        comment,
                        rating: rating,
                        category: category,
                        cardImageBase64: cardImageBase64,
                      ),
                      onOpenUrl: widget.onOpenUrl,
                      onShareWhatsApp: widget.onShareWhatsApp,
                      onShareEmail: widget.onShareEmail,
                      onSaveCardImage: (filename, bytes) async {
                        await saveBinaryFile(
                          fileName: filename,
                          bytes: bytes,
                          mimeType: 'image/png',
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeroBanner(
    TobiSurfaceColors palette,
    Color accent,
    AppPreferencesController prefs,
    String rateLabel,
    VoiceOption voice,
  ) {
    final en = prefs.isEnglish;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: palette.isLight
              ? [
                  accent.withValues(alpha: 0.14),
                  Colors.white,
                  const Color(0xFFF4F7FE),
                ]
              : [
                  accent.withValues(alpha: 0.16),
                  palette.surface,
                  palette.surface,
                ],
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: palette.hairline.withValues(alpha: 0.85)),
        boxShadow: palette.isLight
            ? [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.06),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: accent.withValues(alpha: 0.35)),
                ),
                child: Icon(Icons.tune_rounded, color: accent, size: 23),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      en ? 'Settings' : 'الإعدادات',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      en
                          ? 'Tap any section below to open its options'
                          : 'انقر على أي قسم بالأسفل لفتح خياراته وتخصيص تطبيقك',
                      style: TextStyle(
                        color: palette.textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _StatusSummaryPill(
                icon: prefs.isLightMode
                    ? Icons.light_mode_rounded
                    : Icons.dark_mode_rounded,
                label: prefs.isLightMode
                    ? (en ? 'Light Mode' : 'الوضع الفاتح')
                    : (en ? 'Dark Mode' : 'الوضع الداكن'),
                palette: palette,
                accent: accent,
                onTap: () => _toggleSection('appearance'),
              ),
              _StatusSummaryPill(
                icon: Icons.language_rounded,
                label: en ? 'English' : 'العربية',
                palette: palette,
                accent: const Color(0xFF10B981),
                onTap: () => _toggleSection('language'),
              ),
              _StatusSummaryPill(
                icon: Icons.speed_rounded,
                label: rateLabel,
                palette: palette,
                accent: const Color(0xFF38BDF8),
                onTap: () => _toggleSection('display_rate'),
              ),
              _StatusSummaryPill(
                icon: Icons.graphic_eq_rounded,
                label: voice.localizedName(en),
                palette: palette,
                accent: const Color(0xFFEC4899),
                onTap: () => _toggleSection('voice'),
              ),
              _StatusSummaryPill(
                icon: Icons.font_download_rounded,
                label: en ? prefs.englishFontFamily : prefs.arabicFontFamily,
                palette: palette,
                accent: const Color(0xFF38BDF8),
                onTap: () => _toggleSection('fonts'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAppearanceSelector(
    TobiSurfaceColors palette,
    Color accent,
    AppPreferencesController prefs,
  ) {
    final en = prefs.isEnglish;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LiquidGlassModeCard(prefs: prefs),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _ModePreviewTile(
                label: en ? 'Dark Mode' : 'الوضع الداكن',
                subtitle: en ? 'Easy on the eyes' : 'مريح للعين وأنيق ليلاً',
                selected: !prefs.isLightMode,
                isLightPreview: false,
                accent: accent,
                palette: palette,
                onTap: () => prefs.setLightMode(false),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ModePreviewTile(
                label: en ? 'Light Mode' : 'الوضع الفاتح',
                subtitle: en ? 'Clean & bright' : 'واضح ومشرق للنهار',
                selected: prefs.isLightMode,
                isLightPreview: true,
                accent: accent,
                palette: palette,
                onTap: () => prefs.setLightMode(true),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFontsSelector(
    TobiSurfaceColors palette,
    Color accent,
    AppPreferencesController prefs,
  ) {
    final en = prefs.isEnglish;
    final accentBlue = palette.resolveAccent(const Color(0xFF38BDF8));

    Widget buildGrid(
      List<TobiFontOption> fonts,
      String selectedFamily,
      Future<void> Function(String) onPick,
      bool isArabicGroup,
    ) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final cols = constraints.maxWidth >= 560
              ? 3
              : (constraints.maxWidth >= 340 ? 2 : 1);
          const spacing = 8.0;
          final w = (constraints.maxWidth - (spacing * (cols - 1))) / cols;
          return Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: [
              for (final f in fonts)
                SizedBox(
                  width: w,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => onPick(f.family),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 170),
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: selectedFamily == f.family
                              ? accentBlue.withValues(alpha: 0.14)
                              : palette.chipFill.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selectedFamily == f.family
                                ? accentBlue
                                : palette.hairline.withValues(alpha: 0.75),
                            width: selectedFamily == f.family ? 1.5 : 1.0,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    f.label(en),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: f.family,
                                      color: palette.textPrimary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (selectedFamily == f.family)
                                  Icon(
                                    Icons.check_circle_rounded,
                                    size: 16,
                                    color: accentBlue,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              isArabicGroup ? f.sampleAr : f.sampleEn,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textDirection: isArabicGroup
                                  ? TextDirection.rtl
                                  : TextDirection.ltr,
                              style: TextStyle(
                                fontFamily: f.family,
                                color: accentBlue,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              f.description(en),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: palette.textMuted,
                                fontSize: 10.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          en ? 'Arabic Fonts (9)' : 'الخطوط العربية (9 خطوط)',
          style: TextStyle(
            color: palette.textSecondary,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        buildGrid(
          TobiFontCatalog.arabicFonts,
          prefs.arabicFontFamily,
          prefs.setArabicFontFamily,
          true,
        ),
        const SizedBox(height: 14),
        Text(
          en ? 'English Fonts (9)' : 'الخطوط الإنجليزية (9 خطوط)',
          style: TextStyle(
            color: palette.textSecondary,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        buildGrid(
          TobiFontCatalog.englishFonts,
          prefs.englishFontFamily,
          prefs.setEnglishFontFamily,
          false,
        ),
      ],
    );
  }

  Widget _buildLanguageSelector(
    TobiSurfaceColors palette,
    Color accent,
    AppPreferencesController prefs,
  ) {
    return Row(
      children: [
        Expanded(
          child: _LanguageOptionTile(
            code: 'AR',
            title: 'العربية',
            subtitle: 'واجهة من اليمين لليسار (RTL)',
            selected: prefs.isArabic,
            accent: const Color(0xFF10B981),
            palette: palette,
            onTap: () => prefs.setLanguageCode('ar'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _LanguageOptionTile(
            code: 'EN',
            title: 'English',
            subtitle: 'Left-to-right interface (LTR)',
            selected: prefs.isEnglish,
            accent: const Color(0xFF10B981),
            palette: palette,
            onTap: () => prefs.setLanguageCode('en'),
          ),
        ),
      ],
    );
  }

  Widget _buildRefreshRateBody(
    TobiSurfaceColors palette,
    Color accent,
    DisplayRateController rateCtrl,
    bool en,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: Text(
                en ? 'Auto (Device)' : 'تلقائي (حسب الهاتف)',
                style: TextStyle(
                  color: rateCtrl.isAutoMode
                      ? accent
                      : palette.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              selected: rateCtrl.isAutoMode,
              showCheckmark: false,
              backgroundColor: palette.chipFill,
              selectedColor: accent.withValues(alpha: 0.18),
              side: BorderSide(
                color: rateCtrl.isAutoMode
                    ? accent.withValues(alpha: 0.7)
                    : palette.hairline,
              ),
              onSelected: (_) => rateCtrl.setRefreshRateMode(null),
            ),
            for (final hz in rateCtrl.availableSelectableRates)
              Builder(
                builder: (context) {
                  final selected = !rateCtrl.isAutoMode &&
                      (rateCtrl.manualRateHz! - hz).abs() < 1.0;
                  return ChoiceChip(
                    label: Text(
                      '${hz.round()} Hz',
                      style: TextStyle(
                        color: selected ? accent : palette.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    selected: selected,
                    showCheckmark: false,
                    backgroundColor: palette.chipFill,
                    selectedColor: accent.withValues(alpha: 0.18),
                    side: BorderSide(
                      color: selected
                          ? accent.withValues(alpha: 0.7)
                          : palette.hairline,
                    ),
                    onSelected: (_) => rateCtrl.setRefreshRateMode(hz),
                  );
                },
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildQuickControlsBody(
    TobiSurfaceColors palette,
    Color accent,
    bool en,
  ) {
    final chevronIcon =
        en ? Icons.chevron_right_rounded : Icons.chevron_left_rounded;

    return Column(
      children: [
        _ActionSettingsTile(
          palette: palette,
          icon: Icons.palette_rounded,
          iconColor: const Color(0xFFA78BFA),
          title: en ? 'Themes, Colors & Wallpapers' : 'السمات والألوان والخلفيات',
          subtitle: en
              ? 'Customize presets, patterns & accents'
              : 'تخصيص الألوان والخلفيات والأنماط',
          trailing: Icon(chevronIcon, color: palette.textMuted),
          onTap: widget.onOpenThemeStudio,
        ),
        const SizedBox(height: 8),
        _ActionSettingsTile(
          palette: palette,
          icon: Icons.bubble_chart_rounded,
          iconColor: const Color(0xFF38BDF8),
          title: en
              ? 'Tobi Live (Screen & Songs)'
              : 'توبي لايف (الشاشة والأغاني والأوامر)',
          subtitle: en
              ? 'Screen guidance, music recognition & alarms'
              : 'رؤية الشاشة والتعرّف على الأغاني والأوامر',
          trailing: Icon(chevronIcon, color: palette.textMuted),
          onTap: widget.onOpenLiveAssistant,
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: palette.chipFill.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: palette.hairline.withValues(alpha: 0.7)),
          ),
          child: SwitchListTile.adaptive(
            secondary: const Icon(
              Icons.record_voice_over_rounded,
              color: Color(0xFF10B981),
            ),
            title: Text(
              en
                  ? 'Hands-free Voice Activation'
                  : 'التحدث إلى توبي بدون لمس الجهاز',
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              en
                  ? 'Wake with "Hey Tobi" voice command'
                  : 'تفعيل الأوامر الصوتية عبر نداء «يا توبي» أو «Hey Tobi»',
              style: TextStyle(color: palette.textMuted, fontSize: 12),
            ),
            value: widget.wakeWordEnabled,
            onChanged: widget.onToggleWakeWord,
          ),
        ),
        const SizedBox(height: 8),
        _ActionSettingsTile(
          palette: palette,
          icon: Icons.person_outline_rounded,
          iconColor: accent,
          leadingOverride: widget.user?.avatarBytes != null && !widget.isGuest
              ? CircleAvatar(
                  radius: 17,
                  backgroundImage: MemoryImage(widget.user!.avatarBytes!),
                )
              : null,
          title: widget.isGuest
              ? (en ? 'Guest Account' : 'حساب ضيف')
              : '${widget.user?.preferredName ?? 'Tobi Account'}'
                  '${widget.user?.email != null ? ' • ${widget.user!.email}' : ''}',
          subtitle: widget.isGuest
              ? (en
                  ? 'Tap to sign in or create an account'
                  : 'اضغط لتسجيل الدخول أو إنشاء حساب')
              : (en
                  ? 'Edit profile, photo & account security'
                  : 'عرض وتعديل الملف الشخصي وصورة الحساب'),
          trailing: Icon(chevronIcon, color: palette.textMuted),
          onTap: widget.onOpenProfile,
        ),
      ],
    );
  }
}

class _SettingsAccordionCard extends StatelessWidget {
  const _SettingsAccordionCard({
    required this.id,
    required this.expanded,
    required this.onTap,
    required this.palette,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.child,
  });

  final String id;
  final bool expanded;
  final VoidCallback onTap;
  final TobiSurfaceColors palette;
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final String badge;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final resolvedIcon = palette.resolveAccent(iconColor);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: expanded
              ? resolvedIcon.withValues(alpha: 0.55)
              : palette.hairline.withValues(alpha: 0.8),
          width: expanded ? 1.3 : 1.0,
        ),
        boxShadow: palette.isLight
            ? [
                BoxShadow(
                  color: const Color(0xFF0F172A)
                      .withValues(alpha: expanded ? 0.08 : 0.04),
                  blurRadius: expanded ? 18 : 10,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: onTap,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: resolvedIcon.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: resolvedIcon.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Icon(icon, color: resolvedIcon, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              color: palette.textPrimary,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: resolvedIcon.withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: resolvedIcon.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Text(
                        badge,
                        style: TextStyle(
                          color: resolvedIcon,
                          fontSize: 11.2,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    AnimatedRotation(
                      turns: expanded ? 0.5 : 0.0,
                      duration: const Duration(milliseconds: 220),
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: palette.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: expanded
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Divider(
                        height: 1,
                        color: palette.hairline.withValues(alpha: 0.65),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(15),
                        child: Material(
                          type: MaterialType.transparency,
                          child: child,
                        ),
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

class _StatusSummaryPill extends StatelessWidget {
  const _StatusSummaryPill({
    required this.icon,
    required this.label,
    required this.palette,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final TobiSurfaceColors palette;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: palette.chipFill,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: palette.hairline.withValues(alpha: 0.75)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: accent),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: 11.8,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModePreviewTile extends StatelessWidget {
  const _ModePreviewTile({
    required this.label,
    required this.subtitle,
    required this.selected,
    required this.isLightPreview,
    required this.accent,
    required this.palette,
    required this.onTap,
  });

  final String label;
  final String subtitle;
  final bool selected;
  final bool isLightPreview;
  final Color accent;
  final TobiSurfaceColors palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bgPreview =
        isLightPreview ? const Color(0xFFF1F5F9) : const Color(0xFF131417);
    final cardPreview =
        isLightPreview ? const Color(0xFFFFFFFF) : const Color(0xFF23252B);
    final barPreview =
        isLightPreview ? const Color(0xFFCBD5E1) : const Color(0xFF3E424D);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 190),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: 0.1)
                : palette.chipFill.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? accent : palette.hairline,
              width: selected ? 1.6 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 58,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: bgPreview,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isLightPreview
                        ? const Color(0xFFCBD5E1)
                        : const Color(0xFF2E3138),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: isLightPreview
                                ? const Color(0xFFF59E0B)
                                : const Color(0xFF818CF8),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Container(
                            height: 6,
                            decoration: BoxDecoration(
                              color: barPreview,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Container(
                      height: 18,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: cardPreview,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 28,
                            height: 5,
                            decoration: BoxDecoration(
                              color: accent,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                          const Spacer(),
                          Icon(
                            isLightPreview
                                ? Icons.wb_sunny_rounded
                                : Icons.nightlight_round,
                            size: 11,
                            color: isLightPreview
                                ? const Color(0xFFF59E0B)
                                : const Color(0xFFA5B4FC),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    selected
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: selected ? accent : palette.textMuted,
                    size: 19,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LanguageOptionTile extends StatelessWidget {
  const _LanguageOptionTile({
    required this.code,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.accent,
    required this.palette,
    required this.onTap,
  });

  final String code;
  final String title;
  final String subtitle;
  final bool selected;
  final Color accent;
  final TobiSurfaceColors palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final resolvedAccent = palette.resolveAccent(accent);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 190),
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: selected
                ? resolvedAccent.withValues(alpha: 0.12)
                : palette.chipFill.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? resolvedAccent : palette.hairline,
              width: selected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected
                      ? resolvedAccent.withValues(alpha: 0.22)
                      : palette.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected
                        ? resolvedAccent.withValues(alpha: 0.45)
                        : palette.hairline,
                  ),
                ),
                child: Text(
                  code,
                  style: TextStyle(
                    color: selected ? resolvedAccent : palette.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textMuted,
                        fontSize: 10.8,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected ? resolvedAccent : palette.textMuted,
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionSettingsTile extends StatelessWidget {
  const _ActionSettingsTile({
    required this.palette,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.onTap,
    this.leadingOverride,
  });

  final TobiSurfaceColors palette;
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final Widget trailing;
  final VoidCallback onTap;
  final Widget? leadingOverride;

  @override
  Widget build(BuildContext context) {
    final resolved = palette.resolveAccent(iconColor);
    return Material(
      color: palette.chipFill.withValues(alpha: 0.7),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: palette.hairline.withValues(alpha: 0.7)),
          ),
          child: Row(
            children: [
              leadingOverride ??
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: resolved.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: resolved, size: 18),
                  ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textMuted,
                        fontSize: 11.8,
                      ),
                    ),
                  ],
                ),
              ),
              trailing,
            ],
          ),
        ),
      ),
    );
  }
}
