import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'local_api.dart';

enum _FileKind { image, video, document }

class FileToolsScreen extends StatefulWidget {
  const FileToolsScreen({super.key});

  @override
  State<FileToolsScreen> createState() => _FileToolsScreenState();
}

class _FileToolsScreenState extends State<FileToolsScreen> {
  static const _imageExtensions = [
    'jpg',
    'jpeg',
    'png',
    'webp',
    'bmp',
    'tif',
    'tiff'
  ];
  static const _videoExtensions = ['mp4', 'mov', 'mkv', 'webm', 'avi', 'm4v'];
  static const _documentExtensions = [
    'pdf',
    'docx',
    'txt',
    'md',
    'csv',
    'xlsx',
    'pptx'
  ];

  final _instructionController = TextEditingController();
  final _widthController = TextEditingController(text: '1024');
  final _heightController = TextEditingController(text: '1024');
  final _leftController = TextEditingController(text: '0');
  final _topController = TextEditingController(text: '0');
  final _rightController = TextEditingController();
  final _bottomController = TextEditingController();
  final _startController = TextEditingController(text: '0');
  final _durationController = TextEditingController(text: '10');

  PlatformFile? _file;
  _FileKind? _kind;
  String? _operation;
  String _imageFormat = 'PNG';
  String? _result;
  bool _busy = false;

  List<String> get _operations => switch (_kind) {
        _FileKind.image => const ['resize', 'crop', 'convert'],
        _FileKind.video => const [
            'compress',
            'trim',
            'extract-audio',
            'extract-frames'
          ],
        _FileKind.document => const ['read', 'ask', 'edit'],
        null => const [],
      };

  String get _operationLabel => _labelFor(_operation ?? '');

  @override
  void dispose() {
    _instructionController.dispose();
    _widthController.dispose();
    _heightController.dispose();
    _leftController.dispose();
    _topController.dispose();
    _rightController.dispose();
    _bottomController.dispose();
    _startController.dispose();
    _durationController.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: [
          ..._imageExtensions,
          ..._videoExtensions,
          ..._documentExtensions,
        ],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      final extension = (file.extension ?? '').toLowerCase();
      final kind = _imageExtensions.contains(extension)
          ? _FileKind.image
          : _videoExtensions.contains(extension)
              ? _FileKind.video
              : _documentExtensions.contains(extension)
                  ? _FileKind.document
                  : null;
      if (kind == null) {
        _showMessage('نوع الملف غير مدعوم.');
        return;
      }
      if (file.bytes == null) {
        _showMessage('تعذر قراءة الملف من الجهاز. حاول اختياره مرة أخرى.');
        return;
      }
      final maxBytes = switch (kind) {
        _FileKind.image => 8 * 1024 * 1024,
        _FileKind.video => 50 * 1024 * 1024,
        _FileKind.document => 15 * 1024 * 1024,
      };
      if (file.size > maxBytes) {
        _showMessage('حجم الملف أكبر من الحد المسموح لهذا النوع.');
        return;
      }
      setState(() {
        _file = file;
        _kind = kind;
        _operation = switch (kind) {
          _FileKind.image => 'resize',
          _FileKind.video => 'compress',
          _FileKind.document => 'read',
        };
        _result = null;
        _rightController.clear();
        _bottomController.clear();
      });
    } on Exception catch (error) {
      _showMessage('تعذر اختيار الملف: $error');
    }
  }

  Future<void> _processFile() async {
    final file = _file;
    final kind = _kind;
    final operation = _operation;
    final bytes = file?.bytes;
    if (file == null || kind == null || operation == null || bytes == null) {
      _showMessage('اختر ملفًا وعملية أولاً.');
      return;
    }

    final fields = <String, String>{};
    var path = '';
    if (kind == _FileKind.image) {
      path = '/images/transform';
      fields['operation'] = operation;
      fields['output_format'] = _imageFormat;
      if (operation == 'resize') {
        final width = int.tryParse(_widthController.text.trim());
        final height = int.tryParse(_heightController.text.trim());
        if (width == null || height == null || width < 1 || height < 1) {
          _showMessage('أدخل عرضًا وارتفاعًا صحيحين.');
          return;
        }
        fields.addAll({'width': '$width', 'height': '$height'});
      } else if (operation == 'crop') {
        final left = int.tryParse(_leftController.text.trim());
        final top = int.tryParse(_topController.text.trim());
        final right = int.tryParse(_rightController.text.trim());
        final bottom = int.tryParse(_bottomController.text.trim());
        if (left == null || top == null || right == null || bottom == null) {
          _showMessage('أدخل إحداثيات القص الأربعة كأرقام صحيحة.');
          return;
        }
        fields.addAll({
          'left': '$left',
          'top': '$top',
          'right': '$right',
          'bottom': '$bottom',
        });
      }
    } else if (kind == _FileKind.video) {
      switch (operation) {
        case 'compress':
          path = '/video/compress';
          fields['crf'] = '28';
          break;
        case 'trim':
          path = '/video/trim';
          final start = double.tryParse(_startController.text.trim());
          final duration = double.tryParse(_durationController.text.trim());
          if (start == null || duration == null || start < 0 || duration <= 0) {
            _showMessage('أدخل وقت بداية ومدة صحيحين بالثواني.');
            return;
          }
          fields.addAll({'start': '$start', 'duration': '$duration'});
          break;
        case 'extract-audio':
          path = '/video/extract-audio';
          break;
        case 'extract-frames':
          path = '/video/extract-frames';
          fields['interval_seconds'] = '1';
          break;
      }
    } else {
      switch (operation) {
        case 'read':
          path = '/documents/read';
          break;
        case 'ask':
          path = '/documents/ask';
          final question = _instructionController.text.trim();
          if (question.isEmpty) {
            _showMessage('اكتب سؤالك عن المستند.');
            return;
          }
          fields['question'] = question;
          break;
        case 'edit':
          path = '/documents/edit';
          final instruction = _instructionController.text.trim();
          if (instruction.isEmpty) {
            _showMessage('اكتب التعديل المطلوب على المستند.');
            return;
          }
          fields['instruction'] = instruction;
          break;
      }
    }

    setState(() {
      _busy = true;
      _result = null;
    });
    try {
      final response = await LocalApiClient.instance.uploadFile(
        path,
        filename: file.name,
        bytes: bytes,
        fields: fields,
      );
      if (kind == _FileKind.document && operation != 'edit') {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is! Map<String, dynamic>) {
          throw const LocalApiException(
            'invalid-response',
            'أعاد الخادم بيانات مستند غير صالحة.',
          );
        }
        final content = operation == 'ask' ? decoded['answer'] : decoded['text'];
        if (content is! String) {
          throw const LocalApiException(
            'invalid-response',
            'لم يُرجع الخادم نصًا للمستند.',
          );
        }
        if (mounted) setState(() => _result = content);
      } else {
        await _saveResult(response, file, kind, operation);
      }
    } on LocalApiException catch (error) {
      _showMessage(error.message);
    } on FormatException catch (error) {
      _showMessage('تعذر قراءة نتيجة الخادم: $error');
    } on Exception catch (error) {
      _showMessage('تعذرت معالجة الملف: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveResult(
    http.Response response,
    PlatformFile file,
    _FileKind kind,
    String operation,
  ) async {
    final contentDisposition = response.headers['content-disposition'];
    final match = contentDisposition == null
        ? null
        : RegExp(r'filename="?([^";]+)"?').firstMatch(contentDisposition);
    final extension = switch (kind) {
      _FileKind.image => _imageFormat.toLowerCase() == 'jpeg'
          ? 'jpg'
          : _imageFormat.toLowerCase(),
      _FileKind.video => operation == 'extract-audio'
          ? 'mp3'
          : operation == 'extract-frames'
              ? 'zip'
              : 'mp4',
      _FileKind.document => (file.extension ?? 'txt').toLowerCase(),
    };
    final outputName = match?.group(1) ??
        '${file.name.replaceFirst(RegExp(r'\.[^.]+$'), '')}_edited.$extension';
    await FilePicker.platform.saveFile(
      fileName: outputName,
      bytes: response.bodyBytes,
    );
    if (mounted) _showMessage('تم تجهيز الملف الناتج للتنزيل.');
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget _numberField(String label, TextEditingController controller) =>
      TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: label),
      );

  Widget _buildOperationOptions() {
    if (_kind == _FileKind.image) {
      if (_operation == 'resize') {
        return Row(
          children: [
            Expanded(child: _numberField('العرض بالبكسل', _widthController)),
            const SizedBox(width: 12),
            Expanded(child: _numberField('الارتفاع بالبكسل', _heightController)),
          ],
        );
      }
      if (_operation == 'crop') {
        return Column(
          children: [
            Row(
              children: [
                Expanded(child: _numberField('من اليسار', _leftController)),
                const SizedBox(width: 12),
                Expanded(child: _numberField('من الأعلى', _topController)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _numberField('إلى اليمين', _rightController)),
                const SizedBox(width: 12),
                Expanded(child: _numberField('إلى الأسفل', _bottomController)),
              ],
            ),
          ],
        );
      }
      if (_operation == 'convert') {
        return DropdownButtonFormField<String>(
          initialValue: _imageFormat,
          decoration: const InputDecoration(labelText: 'صيغة الصورة الناتجة'),
          items: const [
            DropdownMenuItem(value: 'PNG', child: Text('PNG')),
            DropdownMenuItem(value: 'JPEG', child: Text('JPEG')),
            DropdownMenuItem(value: 'WEBP', child: Text('WEBP')),
          ],
          onChanged: (value) {
            if (value != null) setState(() => _imageFormat = value);
          },
        );
      }
    }
    if (_kind == _FileKind.video && _operation == 'trim') {
      return Row(
        children: [
          Expanded(child: _numberField('البداية بالثواني', _startController)),
          const SizedBox(width: 12),
          Expanded(child: _numberField('المدة بالثواني', _durationController)),
        ],
      );
    }
    if (_kind == _FileKind.document &&
        (_operation == 'ask' || _operation == 'edit')) {
      return TextField(
        controller: _instructionController,
        minLines: 2,
        maxLines: 4,
        decoration: InputDecoration(
          labelText: _operation == 'ask' ? 'سؤالك عن المستند' : 'التعديل المطلوب',
        ),
      );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('أدوات الملفات')),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    const Text(
                      'ارفع صورة أو فيديو أو مستندًا لاختيار عملية معالجة.',
                      style: TextStyle(color: Color(0xFF68717D)),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _pickFile,
                      icon: const Icon(Icons.attach_file_rounded),
                      label: Text(_file?.name ?? 'اختيار ملف'),
                    ),
                    if (_file != null) ...[
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        initialValue: _operation,
                        decoration: const InputDecoration(labelText: 'العملية'),
                        items: _operations
                            .map((operation) => DropdownMenuItem(
                                  value: operation,
                                  child: Text(_labelFor(operation)),
                                ))
                            .toList(),
                        onChanged: _busy
                            ? null
                            : (value) => setState(() {
                                  _operation = value;
                                  _result = null;
                                }),
                      ),
                      const SizedBox(height: 12),
                      _buildOperationOptions(),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _busy ? null : _processFile,
                        icon: _busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.play_arrow_rounded),
                        label: Text(
                            _busy ? 'جارٍ المعالجة...' : _operationLabel),
                      ),
                    ],
                    if (_result != null) ...[
                      const SizedBox(height: 24),
                      Text(
                        'النتيجة',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: const Color(0xFFE1E5EB)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: SelectableText(_result!),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  String _labelFor(String operation) => switch (operation) {
        'resize' => 'تغيير الحجم',
        'crop' => 'قص الصورة',
        'convert' => 'تحويل الصيغة',
        'compress' => 'ضغط الفيديو',
        'trim' => 'قص الفيديو',
        'extract-audio' => 'استخراج الصوت',
        'extract-frames' => 'استخراج الإطارات',
        'read' => 'قراءة المستند',
        'ask' => 'اسأل عن المستند',
        'edit' => 'تعديل المستند',
        _ => 'اختر العملية',
      };
}
