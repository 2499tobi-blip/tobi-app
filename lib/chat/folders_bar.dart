import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../settings/app_preferences.dart';

class WorkspaceFolder {
  const WorkspaceFolder({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.colorHex,
    this.systemPromptHint = '',
  });

  final String id;
  final String nameAr;
  final String nameEn;
  final int colorHex;
  final String systemPromptHint;

  String label(bool en) => en ? nameEn : nameAr;
  Color get color => Color(colorHex);

  Map<String, dynamic> toJson() => {
        'id': id,
        'nameAr': nameAr,
        'nameEn': nameEn,
        'colorHex': colorHex,
        'hint': systemPromptHint,
      };

  factory WorkspaceFolder.fromJson(Map<String, dynamic> j) => WorkspaceFolder(
        id: '${j['id'] ?? ''}',
        nameAr: '${j['nameAr'] ?? ''}',
        nameEn: '${j['nameEn'] ?? ''}',
        colorHex: (j['colorHex'] as num?)?.toInt() ?? 0xFF38BDF8,
        systemPromptHint: '${j['hint'] ?? ''}',
      );
}

const List<WorkspaceFolder> kDefaultFolders = [
  WorkspaceFolder(id: 'all', nameAr: 'الكل', nameEn: 'All', colorHex: 0xFF38BDF8),
  WorkspaceFolder(
    id: 'study',
    nameAr: 'الدراسة',
    nameEn: 'Study',
    colorHex: 0xFF10B981,
    systemPromptHint: 'أجب بأسلوب تعليمي واضح ومرتب مع أمثلة وتدريب قصير.',
  ),
  WorkspaceFolder(
    id: 'work',
    nameAr: 'العمل',
    nameEn: 'Work',
    colorHex: 0xFF818CF8,
    systemPromptHint: 'أجب بأسلوب مهني ومباشر قابل للتنفيذ في بيئة العمل.',
  ),
  WorkspaceFolder(
    id: 'coding',
    nameAr: 'البرمجة',
    nameEn: 'Coding',
    colorHex: 0xFFF59E0B,
    systemPromptHint: 'قدّم حلولاً برمجية نظيفة وآمنة مع ذكر التعقيد والملاحظات.',
  ),
  WorkspaceFolder(
    id: 'personal',
    nameAr: 'شخصي',
    nameEn: 'Personal',
    colorHex: 0xFFF472B6,
  ),
];

class FoldersStore {
  FoldersStore._();
  static const _prefKey = 'tobi.chat.folders.v1';

  static Future<List<WorkspaceFolder>> loadCustom() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKey);
      if (raw == null || raw.isEmpty) return const [];
      return (jsonDecode(raw) as List)
          .whereType<Map<String, dynamic>>()
          .map(WorkspaceFolder.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> saveCustom(List<WorkspaceFolder> list) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, jsonEncode(list.map((e) => e.toJson()).toList()));
    } catch (_) {}
  }
}

class ChatFoldersBar extends StatefulWidget {
  const ChatFoldersBar({
    super.key,
    required this.activeFolderId,
    required this.onSelectFolder,
  });

  final String activeFolderId;
  final ValueChanged<WorkspaceFolder> onSelectFolder;

  @override
  State<ChatFoldersBar> createState() => _ChatFoldersBarState();
}

class _ChatFoldersBarState extends State<ChatFoldersBar> {
  List<WorkspaceFolder> _custom = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await FoldersStore.loadCustom();
    if (mounted) setState(() => _custom = items);
  }

  Future<void> _promptAddFolder() async {
    final en = AppPreferencesController.instance.isEnglish;
    final ctrl = TextEditingController();
    final created = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(en ? 'New Workspace Folder' : 'مجلد مساحة عمل جديد'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            hintText: en ? 'Folder name (e.g. Graduation)...' : 'اسم المجلد (مثل: التخرج)...',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(en ? 'Cancel' : 'إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: Text(en ? 'Add' : 'إضافة')),
        ],
      ),
    );
    ctrl.dispose();
    if (created == null || created.isEmpty) return;
    final next = [
      ..._custom,
      WorkspaceFolder(
        id: 'f_${DateTime.now().millisecondsSinceEpoch}',
        nameAr: created,
        nameEn: created,
        colorHex: 0xFF2DD4BF,
      ),
    ];
    setState(() => _custom = next);
    await FoldersStore.saveCustom(next);
  }

  @override
  Widget build(BuildContext context) {
    final prefs = AppPreferencesController.instance;
    final en = prefs.isEnglish;
    final palette = TobiSurfaceColors.of(prefs.isLightMode);
    final folders = [...kDefaultFolders, ..._custom];

    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: folders.length + 1,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (_, idx) {
          if (idx == folders.length) {
            return ActionChip(
              avatar: Icon(Icons.create_new_folder_outlined, size: 14, color: palette.textSecondary),
              label: Text(
                en ? 'Folder' : 'مجلد',
                style: TextStyle(fontSize: 11.5, height: 1.3, color: palette.textSecondary),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              labelPadding: const EdgeInsets.symmetric(horizontal: 4),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              backgroundColor: palette.chipFill,
              side: BorderSide(color: palette.hairline),
              onPressed: _promptAddFolder,
            );
          }
          final f = folders[idx];
          final active = f.id == widget.activeFolderId;
          return ChoiceChip(
            avatar: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: f.color, shape: BoxShape.circle),
            ),
            label: Text(
              f.label(en),
              style: TextStyle(
                fontSize: 11.5,
                height: 1.3,
                fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                color: active ? f.color : palette.textSecondary,
              ),
            ),
            selected: active,
            showCheckmark: false,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            labelPadding: const EdgeInsets.symmetric(horizontal: 4),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            selectedColor: f.color.withValues(alpha: 0.16),
            backgroundColor: palette.chipFill,
            side: BorderSide(
              color: active ? f.color.withValues(alpha: 0.65) : palette.hairline,
            ),
            onSelected: (_) => widget.onSelectFolder(f),
          );
        },
      ),
    );
  }
}
