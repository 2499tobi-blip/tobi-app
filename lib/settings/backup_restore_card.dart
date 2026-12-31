import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../platform/file_saver.dart';
import 'app_preferences.dart';

class BackupRestoreActions extends StatelessWidget {
  const BackupRestoreActions({super.key});

  Future<void> _exportBackup(BuildContext context) async {
    final en = AppPreferencesController.instance.isEnglish;
    final prefs = await SharedPreferences.getInstance();
    final map = <String, dynamic>{};
    for (final k in prefs.getKeys()) {
      if (k.startsWith('tobi.') && !k.contains('token') && !k.contains('pin.hash')) {
        map[k] = prefs.get(k);
      }
    }
    final payload = const JsonEncoder.withIndent('  ').convert({
      'app': 'tobi',
      'exported_at': DateTime.now().toIso8601String(),
      'data': map,
    });
    await saveBinaryFile(
      fileName: 'tobi_backup.json',
      bytes: Uint8List.fromList(utf8.encode(payload)),
      mimeType: 'application/json',
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(en ? 'Backup exported (${map.length} keys)!' : 'تم تصدير النسخة الاحتياطية (${map.length} بند)!')),
      );
    }
  }

  Future<void> _importBackup(BuildContext context) async {
    final en = AppPreferencesController.instance.isEnglish;
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      if (picked == null || picked.files.isEmpty || picked.files.first.bytes == null) return;
      final decoded = jsonDecode(utf8.decode(picked.files.first.bytes!)) as Map<String, dynamic>;
      final data = decoded['data'] as Map<String, dynamic>?;
      if (data == null) return;
      final prefs = await SharedPreferences.getInstance();
      var restored = 0;
      for (final e in data.entries) {
        if (!e.key.startsWith('tobi.') || e.key.contains('token') || e.key.contains('pin.hash')) continue;
        final v = e.value;
        if (v is bool) {
          await prefs.setBool(e.key, v);
        } else if (v is int) {
          await prefs.setInt(e.key, v);
        } else if (v is double) {
          await prefs.setDouble(e.key, v);
        } else if (v is String) {
          await prefs.setString(e.key, v);
        }
        restored++;
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(en ? 'Restored $restored items! Reload to apply all.' : 'تمت استعادة $restored بند بنجاح!')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(en ? 'Invalid backup JSON file.' : 'ملف النسخة الاحتياطية غير صالح.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final en = AppPreferencesController.instance.isEnglish;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton.tonalIcon(
          onPressed: () => _exportBackup(context),
          icon: const Icon(Icons.cloud_download_rounded, size: 17),
          label: Text(en ? 'Export Backup (JSON)' : 'تصدير نسخة احتياطية (JSON)'),
        ),
        OutlinedButton.icon(
          onPressed: () => _importBackup(context),
          icon: const Icon(Icons.upload_file_rounded, size: 17),
          label: Text(en ? 'Restore Backup' : 'استعادة نسخة احتياطية'),
        ),
      ],
    );
  }
}
