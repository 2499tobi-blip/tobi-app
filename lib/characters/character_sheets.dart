import 'package:flutter/material.dart';

import '../voice/voice_catalog.dart';
import 'character_artwork.dart';
import 'character_catalog.dart';

Future<TobiCharacter?> showCharacterGallerySheet({
  required BuildContext context,
  required List<TobiCharacter> characters,
  required String selectedCharacterId,
  required Future<TobiCharacter?> Function() onCreateCustomCharacter,
  required ValueChanged<TobiCharacter> onDeleteCustomCharacter,
}) {
  return showModalBottomSheet<TobiCharacter>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => Directionality(
      textDirection: TextDirection.rtl,
      child: DraggableScrollableSheet(
        initialChildSize: 0.78,
        minChildSize: 0.5,
        maxChildSize: 0.94,
        expand: false,
        builder: (context, scrollController) => Material(
          color: const Color(0xFF0E1629),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 46,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(100),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'شخصيات الذكاء الاصطناعي',
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFFF8FAFC),
                            ),
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        final created = await onCreateCustomCharacter();
                        if (created != null && sheetContext.mounted) {
                          Navigator.of(sheetContext).pop(created);
                        }
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF1F2D4D),
                        foregroundColor: const Color(0xFFF5B841),
                      ),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('شخصية جديدة'),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: Colors.white.withValues(alpha: 0.08)),
              Expanded(
                child: ListView.separated(
                  controller: scrollController,
                  padding: const EdgeInsets.all(16),
                  itemCount: characters.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final item = characters[index];
                    final selected = item.id == selectedCharacterId;
                    final defaultVoice = findVoiceById(item.defaultVoiceId);
                    return Material(
                      color: selected
                          ? item.surfaceTint
                          : const Color(0xFF152038),
                      borderRadius: BorderRadius.circular(20),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => Navigator.of(sheetContext).pop(item),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: selected
                                  ? item.primaryColor
                                  : Colors.white.withValues(alpha: 0.08),
                              width: selected ? 1.8 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              CharacterPortraitAvatar(
                                character: item,
                                size: 56,
                                selected: selected,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          item.name,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                                color: selected
                                                    ? item.accentColor
                                                    : const Color(0xFFF8FAFC),
                                              ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: item.primaryColor
                                                .withValues(alpha: 0.16),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            'صوت: ${defaultVoice.name}',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: item.primaryColor,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      item.role,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                            color: const Color(0xFF94A3B8),
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              if (item.isCustom)
                                IconButton(
                                  tooltip: 'مسح الشخصية',
                                  onPressed: () {
                                    onDeleteCustomCharacter(item);
                                    Navigator.of(sheetContext).pop();
                                  },
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    color: Color(0xFFF87171),
                                  ),
                                )
                              else if (selected)
                                Icon(
                                  Icons.check_circle_rounded,
                                  color: item.primaryColor,
                                )
                              else
                                Icon(
                                  Icons.arrow_forward_ios_rounded,
                                  size: 16,
                                  color: Colors.white.withValues(alpha: 0.35),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<TobiCharacter?> showCreateCustomCharacterDialog(BuildContext context) {
  return showDialog<TobiCharacter>(
    context: context,
    builder: (dialogContext) => const _CreateCustomCharacterDialog(),
  );
}

class _CreateCustomCharacterDialog extends StatefulWidget {
  const _CreateCustomCharacterDialog();

  @override
  State<_CreateCustomCharacterDialog> createState() =>
      _CreateCustomCharacterDialogState();
}

class _CreateCustomCharacterDialogState
    extends State<_CreateCustomCharacterDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _roleController = TextEditingController();
  final _promptController = TextEditingController();
  String _voiceId = defaultVoiceOption.id;
  int _colorIndex = 0;

  static const _palette = [
    (Color(0xFF818CF8), Color(0xFFF472B6), Color(0xFF1E1B3A)),
    (Color(0xFF2DD4BF), Color(0xFF34D399), Color(0xFF102A2B)),
    (Color(0xFFF5B841), Color(0xFFFB923C), Color(0xFF2D1E12)),
    (Color(0xFF38BDF8), Color(0xFF60A5FA), Color(0xFF112639)),
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _roleController.dispose();
    _promptController.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final name = _nameController.text.trim();
    final role = _roleController.text.trim().isEmpty
        ? 'شخصية ذكاء اصطناعي مخصصة'
        : _roleController.text.trim();
    final prompt = _promptController.text.trim();
    final colors = _palette[_colorIndex];

    final character = TobiCharacter(
      id: 'custom-${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      englishName: name,
      role: role,
      description: prompt,
      greeting: 'مرحباً بك، أنا $name',
      composerHint: 'اكتب رسالتك لـ $name هنا...',
      defaultVoiceId: _voiceId,
      primaryColor: colors.$1,
      accentColor: colors.$2,
      surfaceTint: colors.$3,
      visualStyle: CharacterVisualStyle.customStar,
      customPrompt: prompt,
      isCustom: true,
      suggestions: const [
        CharacterSuggestion(
          icon: Icons.chat_bubble_outline_rounded,
          label: 'حوار تعريفي',
          prompt: 'مرحباً! عرّفني بنفسك بالعربية الفصحى وكيف يمكنك مساعدتي.',
        ),
        CharacterSuggestion(
          icon: Icons.auto_awesome_outlined,
          label: 'فكرة جديدة',
          prompt: 'اقترح علي فكرة مفيدة ومميزة في مجالك.',
        ),
      ],
    );
    Navigator.of(context).pop(character);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: const Color(0xFF111B2E),
        surfaceTintColor: Colors.transparent,
        titleTextStyle: const TextStyle(
          color: Color(0xFFF8FAFC),
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        title: const Text('إنشاء شخصية جديدة'),
        content: SizedBox(
          width: 420,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _nameController,
                    style: const TextStyle(color: Color(0xFFF8FAFC)),
                    decoration: const InputDecoration(
                      labelText: 'اسم الشخصية',
                      hintText: 'مثال: بتول أو د. طارق',
                    ),
                    validator: (value) =>
                        value == null || value.trim().isEmpty
                            ? 'أدخل اسم الشخصية أولاً.'
                            : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _roleController,
                    style: const TextStyle(color: Color(0xFFF8FAFC)),
                    decoration: const InputDecoration(
                      labelText: 'التخصص أو الدور (اختياري)',
                      hintText: 'مثال: مرشد سياحي، أستاذ تاريخ...',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _promptController,
                    style: const TextStyle(color: Color(0xFFF8FAFC)),
                    minLines: 3,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      labelText: 'طبع الشخصية وكلامها',
                      hintText:
                          'اشرح كيف تجيب الشخصية ونبرتها بالعربية الفصحى...',
                    ),
                    validator: (value) =>
                        value == null || value.trim().isEmpty
                            ? 'اكتب وصف لأسلوب الشخصية.'
                            : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _voiceId,
                    dropdownColor: const Color(0xFF17233B),
                    style: const TextStyle(color: Color(0xFFF8FAFC)),
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'الصوت المفضل'),
                    items: builtInVoices
                        .map(
                          (voice) => DropdownMenuItem(
                            value: voice.id,
                            child: Text(
                              '${voice.name} (${voice.description})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (value) {
                      if (value != null) setState(() => _voiceId = value);
                    },
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'لون الشخصية',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFCBD5E1),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    children: List.generate(_palette.length, (index) {
                      final color = _palette[index].$1;
                      final selected = _colorIndex == index;
                      return GestureDetector(
                        onTap: () => setState(() => _colorIndex = index),
                        child: CircleAvatar(
                          radius: 16,
                          backgroundColor: color,
                          child: selected
                              ? const Icon(
                                  Icons.check,
                                  size: 16,
                                  color: Colors.white,
                                )
                              : null,
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: _save,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFF5B841),
              foregroundColor: const Color(0xFF0A1120),
            ),
            child: const Text('حفظ الشخصية'),
          ),
        ],
      ),
    );
  }
}

Future<void> showVoiceSettingsSheet({
  required BuildContext context,
  required String selectedVoiceId,
  required bool autoSpeak,
  required double playbackRate,
  required String? previewingVoiceId,
  required ValueChanged<String> onSelectVoice,
  required ValueChanged<bool> onToggleAutoSpeak,
  required ValueChanged<double> onChangeRate,
  required Future<void> Function(VoiceOption voice) onPreviewVoice,
}) {
  var currentVoiceId = selectedVoiceId;
  var currentAutoSpeak = autoSpeak;
  var currentRate = playbackRate;
  var currentPreviewId = previewingVoiceId;

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => StatefulBuilder(
      builder: (context, setModalState) => Directionality(
            textDirection: TextDirection.rtl,
            child: DraggableScrollableSheet(
              initialChildSize: 0.78,
              minChildSize: 0.5,
              maxChildSize: 0.94,
              expand: false,
              builder: (context, scrollController) => Material(
                color: const Color(0xFF0E1629),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(28)),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 46,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(100),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'أصوات الذكاء الاصطناعي',
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFFF8FAFC),
                                ),
                          ),
                          const SizedBox(height: 8),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            value: currentAutoSpeak,
                            activeTrackColor: const Color(0xFFF5B841),
                            title: const Text(
                              'نطق الردود تلقائيًا',
                              style: TextStyle(color: Color(0xFFF8FAFC)),
                            ),
                            onChanged: (value) {
                              setModalState(() => currentAutoSpeak = value);
                              onToggleAutoSpeak(value);
                            },
                          ),
                          Row(
                            children: [
                              const Text(
                                'سرعة الصوت:',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFFCBD5E1),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Wrap(
                                  spacing: 6,
                                  children: [0.85, 1.0, 1.15, 1.3].map((rate) {
                                    final isSelected =
                                        (currentRate - rate).abs() < 0.01;
                                    return ChoiceChip(
                                      label: Text('${rate}x'),
                                      selected: isSelected,
                                      selectedColor: const Color(0xFF6C8CFF),
                                      backgroundColor: const Color(0xFF18243E),
                                      labelStyle: TextStyle(
                                        color: isSelected
                                            ? Colors.white
                                            : const Color(0xFFCBD5E1),
                                        fontWeight: FontWeight.w600,
                                      ),
                                      onSelected: (_) {
                                        setModalState(
                                            () => currentRate = rate);
                                        onChangeRate(rate);
                                      },
                                    );
                                  }).toList(growable: false),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: Colors.white.withValues(alpha: 0.08)),
                    Expanded(
                      child: ListView.separated(
                        controller: scrollController,
                        padding: const EdgeInsets.all(16),
                        itemCount: builtInVoices.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final voice = builtInVoices[index];
                          final selected = voice.id == currentVoiceId;
                          final previewing = voice.id == currentPreviewId;
                          return Material(
                            color: selected
                                ? const Color(0xFF1B2B4B)
                                : const Color(0xFF152038),
                            borderRadius: BorderRadius.circular(18),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(18),
                              onTap: () {
                                setModalState(
                                    () => currentVoiceId = voice.id);
                                onSelectVoice(voice.id);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: selected
                                        ? const Color(0xFFF5B841)
                                        : Colors.white.withValues(alpha: 0.08),
                                    width: selected ? 1.8 : 1,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      backgroundColor:
                                          voice.gender == VoiceGender.female
                                              ? const Color(0xFF3A1D38)
                                              : const Color(0xFF152D46),
                                      child: Icon(
                                        voice.gender == VoiceGender.female
                                            ? Icons.record_voice_over_rounded
                                            : Icons.graphic_eq_rounded,
                                        color:
                                            voice.gender == VoiceGender.female
                                                ? const Color(0xFFF472B6)
                                                : const Color(0xFF38BDF8),
                                        size: 20,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Text(
                                                voice.name,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 15,
                                                  color: selected
                                                      ? const Color(0xFFF5B841)
                                                      : const Color(0xFFF8FAFC),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 7,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFF213152),
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          999),
                                                ),
                                                child: Text(
                                                  voice.language == 'ar'
                                                      ? 'العربية الفصحى'
                                                      : 'English',
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    color: Color(0xFFCBD5E1),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            voice.description,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: Color(0xFF94A3B8),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton.outlined(
                                      tooltip: 'جرّب الصوت',
                                      style: IconButton.styleFrom(
                                        side: BorderSide(
                                          color: Colors.white
                                              .withValues(alpha: 0.16),
                                        ),
                                        foregroundColor:
                                            const Color(0xFFF5B841),
                                      ),
                                      onPressed: () async {
                                        setModalState(
                                            () => currentPreviewId = voice.id);
                                        try {
                                          await onPreviewVoice(voice);
                                        } finally {
                                          if (sheetContext.mounted) {
                                            setModalState(
                                                () => currentPreviewId = null);
                                          }
                                        }
                                      },
                                      icon: previewing
                                          ? const SizedBox.square(
                                              dimension: 16,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            )
                                          : const Icon(
                                              Icons.play_arrow_rounded,
                                            ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ),
    );
}
