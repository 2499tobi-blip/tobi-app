import 'dart:convert';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'local_api.dart';
import 'settings/app_preferences.dart';
import 'ui/before_after_slider.dart';
import 'ui/video_timeline_trimmer.dart';

enum _FileKind { image, video, document }

class FileToolsScreen extends StatefulWidget {
  const FileToolsScreen({
    super.key,
    this.onSendExtractedToChat,
    this.onSendEditedToChat,
    this.initialFile,
    this.embedded = false,
  });

  final void Function(String filename, String format, String extractedText)?
      onSendExtractedToChat;
  final void Function(String filename, Uint8List bytes, bool isImage, String summary)?
      onSendEditedToChat;
  final PlatformFile? initialFile;
  final bool embedded;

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
    'tiff',
    'gif',
    'ico',
  ];
  static const _videoExtensions = [
    'mp4',
    'mov',
    'mkv',
    'webm',
    'avi',
    'm4v',
    '3gp',
  ];

  final _instructionController = TextEditingController();
  final _aiPromptController = TextEditingController();
  final _widthController = TextEditingController();
  final _heightController = TextEditingController();
  final _leftController = TextEditingController(text: '0');
  final _topController = TextEditingController(text: '0');
  final _rightController = TextEditingController();
  final _bottomController = TextEditingController();
  final _startController = TextEditingController(text: '0');
  final _durationController = TextEditingController(text: '10');
  final _overlayTextController = TextEditingController();

  PlatformFile? _file;
  _FileKind? _kind;
  String? _operation;
  String _imageFormat = 'PNG';

  // Rich image editing controls
  double _imageRotate = 0;
  bool _imageFlipH = false;
  bool _imageFlipV = false;
  String _imageFilter = 'none';
  double _brightness = 1.0;
  double _contrast = 1.0;
  double _saturation = 1.0;
  Uint8List? _editedImageBytes;
  String? _imageMetaLabel;
  bool _compareSliderMode = true;

  // Rich video editing controls
  double _videoSpeed = 1.0;
  int _videoRotate = 0;
  bool _videoFlipH = false;
  bool _videoFlipV = false;
  int? _videoScaleHeight;
  String _videoFilter = 'none';
  bool _videoMute = false;
  double _videoCrf = 26;
  String? _videoMetaLabel;
  double _videoTotalDuration = 10.0;
  double _trimStartSec = 0.0;
  double _trimEndSec = 10.0;
  List<VideoStripFrame> _videoStripFrames = const [];
  bool _loadingVideoStrip = false;

  String? _result;
  Uint8List? _resultFileBytes;
  String? _resultFilename;
  bool _busy = false;

  List<String> get _operations => switch (_kind) {
        _FileKind.image => const ['edit', 'resize', 'crop', 'convert'],
        _FileKind.video => const [
            'edit',
            'trim',
            'compress',
            'extract-audio',
            'extract-frames',
          ],
        _FileKind.document => const ['read', 'ask', 'edit'],
        null => const [],
      };

  bool get _en => AppPreferencesController.instance.isEnglish;
  String get _operationLabel => _labelFor(_operation ?? '');

  @override
  void initState() {
    super.initState();
    final initial = widget.initialFile;
    if (initial != null && initial.bytes != null) {
      _applySelectedFile(initial, notifySetState: false);
    }
  }

  _FileKind _detectFileKind(PlatformFile file) {
    final extension = (file.extension ?? '').toLowerCase();
    return _imageExtensions.contains(extension)
        ? _FileKind.image
        : _videoExtensions.contains(extension)
            ? _FileKind.video
            : _FileKind.document;
  }

  void _applySelectedFile(PlatformFile file, {bool notifySetState = true}) {
    final kind = _detectFileKind(file);
    void assign() {
      _file = file;
      _kind = kind;
      _operation = switch (kind) {
        _FileKind.image => 'edit',
        _FileKind.video => 'edit',
        _FileKind.document => 'read',
      };
      _result = null;
      _resultFileBytes = null;
      _resultFilename = null;
      _editedImageBytes = null;
      _imageMetaLabel = null;
      _videoMetaLabel = null;
      _imageRotate = 0;
      _imageFlipH = false;
      _imageFlipV = false;
      _imageFilter = 'none';
      _brightness = 1.0;
      _contrast = 1.0;
      _saturation = 1.0;
      _aiPromptController.clear();
      _overlayTextController.clear();
      _widthController.clear();
      _heightController.clear();
      _rightController.clear();
      _bottomController.clear();
      _videoSpeed = 1.0;
      _videoRotate = 0;
      _videoFlipH = false;
      _videoFlipV = false;
      _videoScaleHeight = null;
      _videoFilter = 'none';
      _videoMute = false;
      _videoCrf = 26;
      _videoTotalDuration = 10.0;
      _trimStartSec = 0.0;
      _trimEndSec = 10.0;
      _startController.text = '0';
      _durationController.text = '10';
      _videoStripFrames = const [];
      _loadingVideoStrip = false;
    }

    if (notifySetState) {
      setState(assign);
    } else {
      assign();
    }

    if (kind == _FileKind.image) {
      _inspectPickedImage(file);
    } else if (kind == _FileKind.video) {
      _probePickedVideo(file);
    }
  }

  @override
  void dispose() {
    _instructionController.dispose();
    _aiPromptController.dispose();
    _widthController.dispose();
    _heightController.dispose();
    _leftController.dispose();
    _topController.dispose();
    _rightController.dispose();
    _bottomController.dispose();
    _startController.dispose();
    _durationController.dispose();
    _overlayTextController.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    try {
      final pickerType = widget.initialFile != null
          ? switch (_kind) {
              _FileKind.image => FileType.image,
              _FileKind.video => FileType.video,
              _ => FileType.any,
            }
          : FileType.any;
      final result = await FilePicker.platform.pickFiles(
        type: pickerType,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      final kind = _detectFileKind(file);

      if (file.bytes == null) {
        _showMessage(_en
            ? 'Could not read the file from device. Please try again.'
            : 'تعذر قراءة الملف من الجهاز. حاول اختياره مرة أخرى.');
        return;
      }
      final maxBytes = switch (kind) {
        _FileKind.image => 15 * 1024 * 1024,
        _FileKind.video => 80 * 1024 * 1024,
        _FileKind.document => 25 * 1024 * 1024,
      };
      if (file.size > maxBytes) {
        _showMessage(_en
            ? 'File size exceeds the current limit.'
            : 'حجم الملف أكبر من الحد المسموح حالياً.');
        return;
      }
      _applySelectedFile(file);
    } on Exception catch (error) {
      _showMessage(_en
          ? 'Could not pick file: $error'
          : 'تعذر اختيار الملف: $error');
    }
  }

  Future<void> _inspectPickedImage(PlatformFile file) async {
    final bytes = file.bytes;
    if (bytes == null) return;
    try {
      final resp = await LocalApiClient.instance.uploadFile(
        '/images/inspect',
        filename: file.name,
        bytes: bytes,
      );
      final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
      if (!mounted || decoded is! Map<String, dynamic>) return;
      final w = decoded['width'];
      final h = decoded['height'];
      final fmt = decoded['format'] ?? '';
      setState(() {
        _imageMetaLabel = '$w × $h px • $fmt';
        if (_widthController.text.isEmpty && w != null) {
          _widthController.text = '$w';
        }
        if (_heightController.text.isEmpty && h != null) {
          _heightController.text = '$h';
        }
        if (_rightController.text.isEmpty && w != null) {
          _rightController.text = '$w';
        }
        if (_bottomController.text.isEmpty && h != null) {
          _bottomController.text = '$h';
        }
      });
    } catch (_) {}
  }

  Future<void> _probePickedVideo(PlatformFile file) async {
    final bytes = file.bytes;
    if (bytes == null) return;
    setState(() => _loadingVideoStrip = true);
    try {
      final resp = await LocalApiClient.instance.uploadFile(
        '/video/preview-strip',
        filename: file.name,
        bytes: bytes,
        fields: {'max_frames': '8'},
      );
      final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
      if (!mounted || decoded is! Map<String, dynamic>) return;
      final w = decoded['width'];
      final h = decoded['height'];
      final durRaw = decoded['duration'] ?? decoded['format']?['duration'];
      final parsedDur = durRaw is num
          ? durRaw.toDouble()
          : double.tryParse('$durRaw') ?? 10.0;
      final safeDur = math.max(1.0, parsedDur);
      final durStr = safeDur.toStringAsFixed(1);
      final audio = decoded['has_audio'] == true
          ? (_en ? 'With audio' : 'مع صوت')
          : (_en ? 'Muted' : 'صامت');

      final rawFrames = decoded['frames'];
      final strip = <VideoStripFrame>[];
      if (rawFrames is List) {
        for (final item in rawFrames.whereType<Map<String, dynamic>>()) {
          final b64 = item['image_b64'] as String? ?? '';
          final t = (item['time'] as num?)?.toDouble() ?? 0.0;
          if (b64.isEmpty) continue;
          try {
            strip.add(VideoStripFrame(time: t, bytes: base64Decode(b64)));
          } catch (_) {}
        }
      }

      setState(() {
        _videoTotalDuration = safeDur;
        _trimStartSec = 0.0;
        _trimEndSec = safeDur;
        _startController.text = '0.0';
        _durationController.text = durStr;
        _videoStripFrames = strip;
        _videoMetaLabel = [
          if (w != null && h != null) '$w × $h',
          _en ? '${durStr}s' : '$durStr ث',
          audio,
        ].join(' • ');
      });
    } catch (_) {
      try {
        final resp = await LocalApiClient.instance.uploadFile(
          '/video/probe',
          filename: file.name,
          bytes: bytes,
        );
        final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
        if (!mounted || decoded is! Map<String, dynamic>) return;
        final w = decoded['width'];
        final h = decoded['height'];
        final durRaw = decoded['duration'] ?? decoded['format']?['duration'];
        final parsedDur = durRaw is num
            ? durRaw.toDouble()
            : double.tryParse('$durRaw') ?? 10.0;
        final safeDur = math.max(1.0, parsedDur);
        final durStr = safeDur.toStringAsFixed(1);
        final audio = decoded['has_audio'] == true
            ? (_en ? 'With audio' : 'مع صوت')
            : (_en ? 'Muted' : 'صامت');
        setState(() {
          _videoTotalDuration = safeDur;
          _trimStartSec = 0.0;
          _trimEndSec = safeDur;
          _startController.text = '0.0';
          _durationController.text = durStr;
          _videoMetaLabel = [
            if (w != null && h != null) '$w × $h',
            _en ? '${durStr}s' : '$durStr ث',
            audio,
          ].join(' • ');
        });
      } catch (_) {}
    } finally {
      if (mounted) setState(() => _loadingVideoStrip = false);
    }
  }

  Future<void> _processWithAi() async {
    final file = _file;
    final kind = _kind;
    final bytes = file?.bytes;
    final instruction = _aiPromptController.text.trim();
    if (file == null || kind == null || bytes == null) {
      _showMessage(_en ? 'Please select a file first.' : 'اختر ملفاً أولاً.');
      return;
    }
    if (instruction.isEmpty) {
      _showMessage(_en
          ? 'Write the AI edit you want.'
          : 'اكتب التعديل المطلوب بالذكاء الاصطناعي.');
      return;
    }

    setState(() {
      _busy = true;
      _result = null;
      _resultFileBytes = null;
      _resultFilename = null;
    });

    try {
      if (kind == _FileKind.image) {
        final response = await LocalApiClient.instance.uploadFile(
          '/images/ai-edit',
          filename: file.name,
          bytes: bytes,
          fields: {'instruction': instruction},
        );
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is! Map<String, dynamic> ||
            decoded['image_base64'] is! String) {
          throw LocalApiException(
            'invalid-response',
            _en
                ? 'Server returned an incomplete image result.'
                : 'أعاد الخادم نتيجة صورة غير مكتملة.',
          );
        }
        final outBytes = base64Decode(decoded['image_base64'] as String);
        final outName = decoded['filename'] as String? ?? 'image_ai.png';
        final summary = decoded['summary'] as String? ??
            (_en
                ? 'Image edited with AI!'
                : 'تم تعديل الصورة بالذكاء الاصطناعي!');
        if (mounted) {
          setState(() {
            _editedImageBytes = outBytes;
            _resultFileBytes = outBytes;
            _resultFilename = outName;
            _result = summary;
          });
          _showMessage(_en
              ? 'Image edited with AI!'
              : 'تم تعديل الصورة بالذكاء الاصطناعي!');
        }
      } else if (kind == _FileKind.video) {
        final response = await LocalApiClient.instance.uploadFile(
          '/video/ai-edit',
          filename: file.name,
          bytes: bytes,
          fields: {'instruction': instruction},
        );
        final outName = _resolveOutputName(response, file, kind, 'edit');
        final summaryB64 = response.headers['x-edit-summary-b64'];
        var summary = _en
            ? 'Video edited with AI and ready to download.'
            : 'تم مونتاج الفيديو بالذكاء الاصطناعي وتجهيزه للتنزيل.';
        if (summaryB64 != null && summaryB64.isNotEmpty) {
          try {
            summary = utf8.decode(base64Decode(summaryB64));
          } catch (_) {}
        }
        if (mounted) {
          setState(() {
            _resultFileBytes = response.bodyBytes;
            _resultFilename = outName;
            _result = summary;
          });
        }
        await FilePicker.platform.saveFile(
          fileName: outName,
          bytes: response.bodyBytes,
        );
        if (mounted) {
          _showMessage(_en
              ? 'AI-edited video is ready ($outName).'
              : 'الفيديو المعدّل بالـ AI جاهز ($outName).');
        }
      } else {
        final response = await LocalApiClient.instance.uploadFile(
          '/documents/ai-edit-preview',
          filename: file.name,
          bytes: bytes,
          fields: {'instruction': instruction},
        );
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is! Map<String, dynamic> ||
            decoded['file_base64'] is! String) {
          throw LocalApiException(
            'invalid-response',
            _en
                ? 'Server returned an incomplete document result.'
                : 'أعاد الخادم نتيجة ملف غير مكتملة.',
          );
        }
        final outBytes = base64Decode(decoded['file_base64'] as String);
        final outName = decoded['filename'] as String? ?? 'document_edited.pdf';
        final summary = decoded['summary'] as String? ??
            (_en ? 'Document edited.' : 'تم تعديل الملف.');
        final previewText = decoded['preview_text'] as String? ?? '';
        if (mounted) {
          setState(() {
            _resultFileBytes = outBytes;
            _resultFilename = outName;
            _result = previewText.isEmpty ? summary : '$summary\n\n$previewText';
          });
        }
        await FilePicker.platform.saveFile(fileName: outName, bytes: outBytes);
        if (mounted) {
          _showMessage(_en
              ? 'Edited and saved $outName with AI!'
              : 'تم تعديل وحفظ $outName بالذكاء الاصطناعي!');
        }
      }
    } on LocalApiException catch (error) {
      _showMessage(error.message);
    } on Exception catch (error) {
      _showMessage(_en
          ? 'Could not edit with AI: $error'
          : 'تعذر التعديل بالذكاء الاصطناعي: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _processFile() async {
    final file = _file;
    final kind = _kind;
    final operation = _operation;
    final bytes = file?.bytes;
    if (file == null || kind == null || operation == null || bytes == null) {
      _showMessage(_en
          ? 'Please select a file and operation first.'
          : 'اختر ملفاً وعملية أولاً.');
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
          _showMessage(_en
              ? 'Enter valid width and height.'
              : 'أدخل عرض وارتفاع صحيحين.');
          return;
        }
        fields.addAll({'width': '$width', 'height': '$height'});
      } else if (operation == 'crop') {
        final left = int.tryParse(_leftController.text.trim());
        final top = int.tryParse(_topController.text.trim());
        final right = int.tryParse(_rightController.text.trim());
        final bottom = int.tryParse(_bottomController.text.trim());
        if (left == null || top == null || right == null || bottom == null) {
          _showMessage(_en
              ? 'Enter all four crop bounds as whole numbers.'
              : 'أدخل أبعاد القص الأربعة كأرقام صحيحة.');
          return;
        }
        fields.addAll({
          'left': '$left',
          'top': '$top',
          'right': '$right',
          'bottom': '$bottom',
        });
      } else if (operation == 'edit') {
        fields.addAll({
          'rotate_degrees': '$_imageRotate',
          'flip_horizontal': '$_imageFlipH',
          'flip_vertical': '$_imageFlipV',
          'filter_name': _imageFilter,
          'brightness': _brightness.toStringAsFixed(2),
          'contrast': _contrast.toStringAsFixed(2),
          'saturation': _saturation.toStringAsFixed(2),
        });
        final overlay = _overlayTextController.text.trim();
        if (overlay.isNotEmpty) {
          fields['text_overlay'] = overlay;
        }
        final width = int.tryParse(_widthController.text.trim());
        final height = int.tryParse(_heightController.text.trim());
        if (width != null && height != null && width > 0 && height > 0) {
          fields['width'] = '$width';
          fields['height'] = '$height';
        }
      }
    } else if (kind == _FileKind.video) {
      switch (operation) {
        case 'edit':
          path = '/video/edit';
          final startVal = double.tryParse(_startController.text.trim());
          final durVal = double.tryParse(_durationController.text.trim());
          if (startVal != null && startVal > 0) {
            fields['start'] = '$startVal';
          }
          if (durVal != null && durVal > 0) {
            fields['duration'] = '$durVal';
          }
          fields.addAll({
            'speed': _videoSpeed.toStringAsFixed(2),
            'rotate': '$_videoRotate',
            'flip_horizontal': '$_videoFlipH',
            'flip_vertical': '$_videoFlipV',
            'filter_preset': _videoFilter,
            'mute': '$_videoMute',
            'crf': '${_videoCrf.round()}',
          });
          if (_videoScaleHeight != null) {
            fields['scale_height'] = '$_videoScaleHeight';
          }
          break;
        case 'compress':
          path = '/video/compress';
          fields['crf'] = '${_videoCrf.round()}';
          break;
        case 'trim':
          path = '/video/trim';
          final start = double.tryParse(_startController.text.trim());
          final duration = double.tryParse(_durationController.text.trim());
          if (start == null || duration == null || start < 0 || duration <= 0) {
            _showMessage(_en
                ? 'Enter valid start time and duration in seconds.'
                : 'أدخل وقت بداية ومدة صحيحين بالثواني.');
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
            _showMessage(_en
                ? 'Enter your question about the file.'
                : 'اكتب سؤالك حول الملف.');
            return;
          }
          fields['question'] = question;
          break;
        case 'edit':
          path = '/documents/edit';
          final instruction = _instructionController.text.trim();
          if (instruction.isEmpty) {
            _showMessage(_en
                ? 'Enter the requested edit for the file.'
                : 'اكتب التعديل المطلوب على الملف.');
            return;
          }
          fields['instruction'] = instruction;
          break;
      }
    }

    setState(() {
      _busy = true;
      _result = null;
      _resultFileBytes = null;
      _resultFilename = null;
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
          throw LocalApiException(
            'invalid-response',
            _en ? 'Server returned invalid data.' : 'أعاد الخادم بيانات غير صالحة.',
          );
        }
        final content = operation == 'ask' ? decoded['answer'] : decoded['text'];
        if (content is! String) {
          throw LocalApiException(
            'invalid-response',
            _en ? 'Server did not return file text.' : 'لم يُرجع الخادم نصاً للملف.',
          );
        }
        if (mounted) setState(() => _result = content);
      } else {
        final outName = _resolveOutputName(response, file, kind, operation);
        if (kind == _FileKind.image && mounted) {
          setState(() {
            _editedImageBytes = response.bodyBytes;
            _resultFileBytes = response.bodyBytes;
            _resultFilename = outName;
          });
          _showMessage(_en
              ? 'Image edited successfully! Preview or download below.'
              : 'تم تعديل الصورة بنجاح! يمكنك معاينتها أدناه أو تنزيلها.');
        } else {
          setState(() {
            _resultFileBytes = response.bodyBytes;
            _resultFilename = outName;
          });
          await FilePicker.platform.saveFile(
            fileName: outName,
            bytes: response.bodyBytes,
          );
          if (mounted) {
            _showMessage(_en
                ? 'Done! Edited file is ready to download ($outName).'
                : 'تم الأمر بنجاح! الملف المعدّل جاهز للتنزيل ($outName).');
          }
        }
      }
    } on LocalApiException catch (error) {
      _showMessage(error.message);
    } on FormatException catch (error) {
      _showMessage(_en
          ? 'Could not parse result: $error'
          : 'تعذر قراءة النتيجة: $error');
    } on Exception catch (error) {
      _showMessage(_en
          ? 'Could not process file: $error'
          : 'تعذرت معالجة الملف: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _resolveOutputName(
    http.Response response,
    PlatformFile file,
    _FileKind kind,
    String operation,
  ) {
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
    return match?.group(1) ??
        '${file.name.replaceFirst(RegExp(r'\.[^.]+$'), '')}_edited.$extension';
  }

  Future<void> _downloadSavedOutput() async {
    final bytes = _resultFileBytes;
    final name = _resultFilename;
    if (bytes == null || name == null) return;
    await FilePicker.platform.saveFile(fileName: name, bytes: bytes);
    if (mounted) {
      _showMessage(_en
          ? 'Downloaded $name successfully.'
          : 'تم تنزيل $name بنجاح.');
    }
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
        style: const TextStyle(color: Color(0xFFF8FAFC)),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: label),
      );

  Widget _buildImagePreviewSection() {
    final original = _file?.bytes;
    if (original == null) return const SizedBox.shrink();
    final edited = _editedImageBytes;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_imageMetaLabel != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF282A2C),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: const Color(0xFF3C4043),
                  ),
                ),
                child: Text(
                  _imageMetaLabel!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFFA8C7FA),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        if (edited != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  avatar: const Icon(Icons.compare_rounded, size: 16),
                  label: Text(_en ? 'Slider Compare' : 'مقارنة بالسحب'),
                  selected: _compareSliderMode,
                  onSelected: (_) => setState(() => _compareSliderMode = true),
                ),
                ChoiceChip(
                  avatar: const Icon(Icons.view_column_rounded, size: 16),
                  label: Text(_en ? 'Side by Side' : 'جنباً إلى جنب'),
                  selected: !_compareSliderMode,
                  onSelected: (_) => setState(() => _compareSliderMode = false),
                ),
              ],
            ),
          ),
        if (edited != null && _compareSliderMode)
          BeforeAfterImageSlider(
            beforeBytes: original,
            afterBytes: edited,
            height: 250,
          )
        else
          Row(
            children: [
              Expanded(
                child: _PreviewBox(
                  title: _en ? 'Original' : 'الأصلية',
                  bytes: original,
                ),
              ),
              if (edited != null) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: _PreviewBox(
                    title: _en ? 'Edited' : 'بعد التعديل',
                    bytes: edited,
                    highlighted: true,
                  ),
                ),
              ],
            ],
          ),
        if (edited != null) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.tonalIcon(
                onPressed: _downloadSavedOutput,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF19352B),
                  foregroundColor: const Color(0xFF4ADE80),
                ),
                icon: const Icon(Icons.download_rounded),
                label: Text(_en
                    ? 'Download edited image (${_resultFilename ?? "PNG"})'
                    : 'تحميل الصورة المعدّلة (${_resultFilename ?? "PNG"})'),
              ),
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () {
                        final cur = _file;
                        if (cur == null) return;
                        setState(() {
                          _file = PlatformFile(
                            name: _resultFilename ?? cur.name,
                            size: edited.length,
                            bytes: edited,
                          );
                          _editedImageBytes = null;
                        });
                        _showMessage(_en
                            ? 'Applied edit as the new working image!'
                            : 'تم اعتماد التعديل كصورة جديدة لمواصلة العمل عليها!');
                      },
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFA8C7FA),
                  side: const BorderSide(
                    color: Color(0xFF3C4043),
                  ),
                ),
                icon: const Icon(Icons.layers_rounded, size: 18),
                label: Text(_en
                    ? 'Apply & continue editing'
                    : 'تطبيق والعمل عليها مجدداً'),
              ),
              if (widget.onSendEditedToChat != null)
                FilledButton.tonalIcon(
                  onPressed: () {
                    widget.onSendEditedToChat!(
                      _resultFilename ?? 'edited_image.png',
                      edited,
                      true,
                      _result ??
                          (_en
                              ? 'Image edited successfully.'
                              : 'تم تعديل الصورة بنجاح.'),
                    );
                    Navigator.of(context).pop();
                  },
                  icon: const Icon(Icons.send_rounded, size: 17),
                  label: Text(_en ? 'Send to chat' : 'إرسال للمحادثة'),
                ),
            ],
          ),
        ],
        const SizedBox(height: 14),
      ],
    );
  }

  Widget _buildOperationOptions() {
    final en = _en;
    if (_kind == _FileKind.image) {
      if (_operation == 'edit') {
        final filters = en
            ? const [
                ('none', 'Normal'),
                ('hdr', 'HDR Quality'),
                ('cinematic', 'Cinematic'),
                ('cartoon', 'Cartoon / Anime'),
                ('sketch', 'Pencil Sketch'),
                ('oil_paint', 'Oil Paint'),
                ('neon', 'Cyber Neon'),
                ('grayscale', 'Black & White'),
                ('sepia', 'Sepia'),
                ('warm', 'Warm'),
                ('cool', 'Cool'),
                ('vintage', 'Vintage'),
                ('sharpen', 'Sharpen'),
                ('blur', 'Soft Blur'),
                ('edge', 'Edge Detect'),
                ('emboss', 'Emboss'),
                ('pixelate', 'Retro Pixel'),
                ('invert', 'Invert Colors'),
              ]
            : const [
                ('none', 'عادي'),
                ('hdr', 'جودة HDR'),
                ('cinematic', 'سينمائي فخم'),
                ('cartoon', 'كرتون / أنمي'),
                ('sketch', 'رسم بقلم رصاص'),
                ('oil_paint', 'لوحة زيتية'),
                ('neon', 'نيون سايبر'),
                ('grayscale', 'أبيض وأسود'),
                ('sepia', 'دافئ قديم'),
                ('warm', 'ألوان دافئة'),
                ('cool', 'درجات باردة'),
                ('vintage', 'تراثي قديم'),
                ('sharpen', 'حدة عالية'),
                ('blur', 'ضبابية ناعمة'),
                ('edge', 'حواف بارزة'),
                ('emboss', 'نقش بارز'),
                ('pixelate', 'بكسل ريترو'),
                ('invert', 'عكس الألوان'),
              ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              en ? 'Rotate & Flip:' : 'التدوير والقلب:',
              style: const TextStyle(
                color: Color(0xFFCBD5E1),
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final deg in const [0.0, 90.0, 180.0, 270.0])
                  ChoiceChip(
                    label: Text('${deg.round()}°'),
                    selected: _imageRotate == deg,
                    onSelected: (_) => setState(() => _imageRotate = deg),
                  ),
                FilterChip(
                  label: Text(en ? 'Flip Horizontal' : 'قلب أفقي'),
                  selected: _imageFlipH,
                  onSelected: (v) => setState(() => _imageFlipH = v),
                ),
                FilterChip(
                  label: Text(en ? 'Flip Vertical' : 'قلب عمودي'),
                  selected: _imageFlipV,
                  onSelected: (v) => setState(() => _imageFlipV = v),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              en ? 'Filters:' : 'الفلاتر:',
              style: const TextStyle(
                color: Color(0xFFCBD5E1),
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in filters)
                  ChoiceChip(
                    label: Text(item.$2),
                    selected: _imageFilter == item.$1,
                    onSelected: (_) => setState(() => _imageFilter = item.$1),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            _SliderTile(
              label: en ? 'Brightness' : 'السطوع',
              value: _brightness,
              min: 0.4,
              max: 1.8,
              onChanged: (v) => setState(() => _brightness = v),
            ),
            _SliderTile(
              label: en ? 'Contrast' : 'التباين',
              value: _contrast,
              min: 0.4,
              max: 1.8,
              onChanged: (v) => setState(() => _contrast = v),
            ),
            _SliderTile(
              label: en ? 'Saturation' : 'تشبع الألوان',
              value: _saturation,
              min: 0.0,
              max: 1.8,
              onChanged: (v) => setState(() => _saturation = v),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _overlayTextController,
              style: const TextStyle(color: Color(0xFFF8FAFC)),
              decoration: InputDecoration(
                labelText: en
                    ? 'Text banner overlay (optional)'
                    : 'كتابة شريط نص على الصورة (اختياري)',
                hintText: en ? 'e.g. Tobi 2026' : 'مثلاً: توبي 2026',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                    child: _numberField(
                        en ? 'Width (optional)' : 'العرض (اختياري)',
                        _widthController)),
                const SizedBox(width: 12),
                Expanded(
                    child: _numberField(
                        en ? 'Height (optional)' : 'الارتفاع (اختياري)',
                        _heightController)),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _imageFormat,
              isExpanded: true,
              dropdownColor: const Color(0xFF17233B),
              style: const TextStyle(color: Color(0xFFF8FAFC)),
              decoration:
                  InputDecoration(labelText: en ? 'Output format' : 'صيغة الحفظ'),
              items: const [
                DropdownMenuItem(value: 'PNG', child: Text('PNG')),
                DropdownMenuItem(value: 'JPEG', child: Text('JPEG')),
                DropdownMenuItem(value: 'WEBP', child: Text('WEBP')),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _imageFormat = value);
              },
            ),
          ],
        );
      }
      if (_operation == 'resize') {
        return Row(
          children: [
            Expanded(
                child: _numberField(
                    en ? 'Width (px)' : 'العرض بالبكسل', _widthController)),
            const SizedBox(width: 12),
            Expanded(
                child: _numberField(
                    en ? 'Height (px)' : 'الارتفاع بالبكسل', _heightController)),
          ],
        );
      }
      if (_operation == 'crop') {
        return Column(
          children: [
            Row(
              children: [
                Expanded(
                    child: _numberField(
                        en ? 'From left' : 'من اليسار', _leftController)),
                const SizedBox(width: 12),
                Expanded(
                    child: _numberField(
                        en ? 'From top' : 'من الأعلى', _topController)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                    child: _numberField(
                        en ? 'To right' : 'إلى اليمين', _rightController)),
                const SizedBox(width: 12),
                Expanded(
                    child: _numberField(
                        en ? 'To bottom' : 'إلى الأسفل', _bottomController)),
              ],
            ),
          ],
        );
      }
      if (_operation == 'convert') {
        return DropdownButtonFormField<String>(
          initialValue: _imageFormat,
          dropdownColor: const Color(0xFF17233B),
          style: const TextStyle(color: Color(0xFFF8FAFC)),
          decoration: InputDecoration(
              labelText: en ? 'Output image format' : 'صيغة الصورة الناتجة'),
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

    if (_kind == _FileKind.video) {
      if (_operation == 'edit') {
        final videoFilters = en
            ? const [
                ('none', 'Normal'),
                ('grayscale', 'Black & White'),
                ('warm', 'Warm'),
                ('vivid', 'Vivid'),
                ('blur', 'Blur'),
              ]
            : const [
                ('none', 'عادي'),
                ('grayscale', 'أبيض وأسود'),
                ('warm', 'دافئ'),
                ('vivid', 'ألوان قوية'),
                ('blur', 'ضبابي'),
              ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_videoMetaLabel != null) ...[
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A2742),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    _videoMetaLabel!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF2DD4BF),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                Expanded(
                    child: _numberField(
                        en ? 'Start (sec)' : 'من الثانية', _startController)),
                const SizedBox(width: 12),
                Expanded(
                    child: _numberField(
                        en ? 'Duration (s)' : 'المدة (ث)', _durationController)),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              en ? 'Video speed:' : 'سرعة الفيديو:',
              style: const TextStyle(color: Color(0xFFCBD5E1), fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final spd in const [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
                  ChoiceChip(
                    label: Text('${spd}x'),
                    selected: (_videoSpeed - spd).abs() < 0.01,
                    onSelected: (_) => setState(() => _videoSpeed = spd),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              en ? 'Rotate & resolution:' : 'التدوير والدقة:',
              style: const TextStyle(color: Color(0xFFCBD5E1), fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final rot in const [0, 90, 180, 270])
                  ChoiceChip(
                    label: Text('$rot°'),
                    selected: _videoRotate == rot,
                    onSelected: (_) => setState(() => _videoRotate = rot),
                  ),
                FilterChip(
                  label: Text(en ? 'Flip Horizontal' : 'قلب أفقي'),
                  selected: _videoFlipH,
                  onSelected: (v) => setState(() => _videoFlipH = v),
                ),
                FilterChip(
                  label: Text(en ? 'Flip Vertical' : 'قلب عمودي'),
                  selected: _videoFlipV,
                  onSelected: (v) => setState(() => _videoFlipV = v),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: Text(en ? 'Original res' : 'الدقة الأصلية'),
                  selected: _videoScaleHeight == null,
                  onSelected: (_) => setState(() => _videoScaleHeight = null),
                ),
                for (final h in const [1080, 720, 480, 360])
                  ChoiceChip(
                    label: Text('${h}p'),
                    selected: _videoScaleHeight == h,
                    onSelected: (_) => setState(() => _videoScaleHeight = h),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              en ? 'Filter & audio:' : 'الفلتر والصوت:',
              style: const TextStyle(color: Color(0xFFCBD5E1), fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final f in videoFilters)
                  ChoiceChip(
                    label: Text(f.$2),
                    selected: _videoFilter == f.$1,
                    onSelected: (_) => setState(() => _videoFilter = f.$1),
                  ),
                FilterChip(
                  label: Text(en ? 'Mute audio' : 'كتم الصوت'),
                  selected: _videoMute,
                  onSelected: (v) => setState(() => _videoMute = v),
                ),
              ],
            ),
          ],
        );
      }
      if (_operation == 'trim') {
        return Row(
          children: [
            Expanded(
                child: _numberField(
                    en ? 'Start (seconds)' : 'البداية بالثواني',
                    _startController)),
            const SizedBox(width: 12),
            Expanded(
                child: _numberField(
                    en ? 'Duration (seconds)' : 'المدة بالثواني',
                    _durationController)),
          ],
        );
      }
      if (_operation == 'compress') {
        return _SliderTile(
          label: en ? 'Compression (CRF)' : 'درجة الضغط (CRF)',
          value: _videoCrf,
          min: 18,
          max: 38,
          decimals: 0,
          onChanged: (v) => setState(() => _videoCrf = v),
        );
      }
    }

    if (_kind == _FileKind.document &&
        (_operation == 'ask' || _operation == 'edit')) {
      final quickQuestions = en
          ? const [
              'Summarize this file clearly',
              'What are the key points in this file?',
              'Explain the content simply',
            ]
          : const [
              'لخّص لي هذا الملف بالعربية الفصحى',
              'ما أبرز النقاط الواردة في الملف؟',
              'اشرح لي المحتوى ببساطة',
            ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_operation == 'ask')
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final q in quickQuestions)
                  ActionChip(
                    label: Text(q),
                    backgroundColor: const Color(0xFF1A2742),
                    onPressed: () =>
                        setState(() => _instructionController.text = q),
                  ),
              ],
            ),
          if (_operation == 'ask') const SizedBox(height: 10),
          TextField(
            controller: _instructionController,
            style: const TextStyle(color: Color(0xFFF8FAFC)),
            minLines: 2,
            maxLines: 4,
            decoration: InputDecoration(
              labelText: _operation == 'ask'
                  ? (en ? 'Your question about the file' : 'سؤالك عن الملف')
                  : (en ? 'Requested edit' : 'التعديل المطلوب على الملف'),
            ),
          ),
        ],
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildAiMagicEditCard() {
    final kind = _kind;
    if (kind == null) return const SizedBox.shrink();
    final en = _en;
    final suggestions = en
        ? switch (kind) {
            _FileKind.image => const [
                'Remove background and make transparent PNG',
                'Blur background (soft portrait)',
                'Enhance quality to HD & cinematic colors',
                'Convert to cartoon / anime style',
                'Draw as a professional pencil sketch',
                'Replace background with luxury dark studio',
                'Black & white with golden border',
              ],
            _FileKind.video => const [
                'Trim first 5 seconds & set speed 1.25x',
                'Apply warm filter and mute audio',
                'Convert to 720p with cinematic look',
              ],
            _FileKind.document => const [
                'Rewrite formally and concisely',
                'Summarize key points clearly',
                'Proofread and format the document',
              ],
          }
        : switch (kind) {
            _FileKind.image => const [
                'أزل الخلفية واجعلها شفافة PNG',
                'اعزل الخلفية (بورتريه ضبابي ناعم)',
                'حسّن الجودة إلى HD وألوان سينمائية',
                'حوّل الصورة إلى أسلوب كرتون وأنمي',
                'ارسم الصورة بقلم رصاص احترافي',
                'بدّل الخلفية لأستوديو داكن فاخر',
                'خليها أبيض وأسود مع إطار ذهبي',
              ],
            _FileKind.video => const [
                'قص أول 5 ثواني وزد السرعة 1.25',
                'حول الفيديو لألوان دافئة واكتم الصوت',
                'حوّله إلى 720p مع فلتر سينمائي',
              ],
            _FileKind.document => const [
                'عدّل الصياغة واجعلها رسمية ومختصرة',
                'لخّص المحتوى في نقاط واضحة بالعربية الفصحى',
                'صحح الأخطاء الإملائية ونسّق الملف',
              ],
          };

    final palette = TobiSurfaceColors.of(AppPreferencesController.instance.isLightMode);
    final accent = palette.resolveAccent(const Color(0xFF818CF8));
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: palette.isLight
              ? [
                  accent.withValues(alpha: 0.08),
                  palette.surface,
                ]
              : [
                  accent.withValues(alpha: 0.14),
                  palette.surface,
                ],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: accent.withValues(alpha: palette.isLight ? 0.32 : 0.38),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(11),
                  gradient: const LinearGradient(
                    colors: [Color(0xFF6366F1), Color(0xFF38BDF8)],
                  ),
                ),
                child: const Icon(Icons.auto_awesome_rounded,
                    color: Colors.white, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  en
                      ? 'Edit with AI (describe your request)'
                      : 'عدّل بالذكاء الاصطناعي (اكتب طلبك بالعربية الفصحى)',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in suggestions)
                ActionChip(
                  label: Text(s,
                      style:
                          TextStyle(fontSize: 12, color: palette.textPrimary)),
                  backgroundColor: palette.chipFill,
                  side: BorderSide(color: palette.hairline),
                  onPressed: _busy
                      ? null
                      : () {
                          setState(() => _aiPromptController.text = s);
                          if (kind == _FileKind.image) {
                            _processWithAi();
                          }
                        },
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _aiPromptController,
            style: TextStyle(color: palette.textPrimary),
            minLines: 2,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: en
                  ? 'Tell Tobi what edit to make...'
                  : 'اكتب لتوبي التعديل الذي تريده في هذا الملف...',
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : _processWithAi,
            style: FilledButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.auto_awesome_rounded),
            label: Text(
              _busy
                  ? (en ? 'AI is working...' : 'الذكاء الاصطناعي يعمل الآن...')
                  : (en ? 'Edit with AI' : 'تعديل بالذكاء الاصطناعي'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVideoPreviewSection() {
    return VideoTimelineTrimmer(
      videoName: _file?.name ?? 'video.mp4',
      totalDuration: _videoTotalDuration,
      trimStart: _trimStartSec,
      trimEnd: _trimEndSec,
      frames: _videoStripFrames,
      loading: _loadingVideoStrip,
      metaLabel: _videoMetaLabel,
      onRangeChanged: (start, end) {
        setState(() {
          _trimStartSec = start;
          _trimEndSec = end;
          _startController.text = start.toStringAsFixed(1);
          _durationController.text =
              math.max(0.5, end - start).toStringAsFixed(1);
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppPreferencesController.instance,
      builder: (context, _) {
        final prefs = AppPreferencesController.instance;
        final en = prefs.isEnglish;
        final palette = TobiSurfaceColors.of(prefs.isLightMode);
        final blue = palette.resolveAccent(const Color(0xFF38BDF8));

        final studioModes = [
          (
            icon: Icons.photo_filter_rounded,
            title: en ? 'Image Lab' : 'استوديو الصور',
            sub: en ? 'HD, filters, crop & AI' : 'فلاتر، عزل خلفية، HDR',
            color: const Color(0xFFA78BFA),
          ),
          (
            icon: Icons.movie_creation_rounded,
            title: en ? 'Video Montage' : 'مونتاج الفيديو',
            sub: en ? 'Visual trim, speed & MP3' : 'قص مرئي، سرعة، وضغط',
            color: const Color(0xFF2DD4BF),
          ),
          (
            icon: Icons.description_rounded,
            title: en ? 'Smart Docs' : 'المستندات والـ PDF',
            sub: en ? 'Read, summarize & edit' : 'قراءة، تلخيص، وتعديل',
            color: const Color(0xFFF59E0B),
          ),
        ];

        final content = SafeArea(
          top: !widget.embedded,
          bottom: !widget.embedded,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 840),
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  widget.embedded ? 14 : 20,
                  20,
                  widget.embedded ? 96 : 24,
                ),
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      gradient: LinearGradient(
                        begin: AlignmentDirectional.topStart,
                        end: AlignmentDirectional.bottomEnd,
                        colors: palette.isLight
                            ? [
                                blue.withValues(alpha: 0.14),
                                Colors.white,
                                const Color(0xFFF5F3FF),
                              ]
                            : [
                                blue.withValues(alpha: 0.18),
                                palette.surface,
                                const Color(0xFF1A1530),
                              ],
                      ),
                      border: Border.all(
                        color: blue.withValues(alpha: palette.isLight ? 0.30 : 0.35),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: palette.isLight ? 0.05 : 0.22),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(15),
                                gradient: const LinearGradient(
                                  colors: [Color(0xFF38BDF8), Color(0xFF818CF8)],
                                ),
                              ),
                              child: const Icon(
                                Icons.auto_fix_high_rounded,
                                color: Colors.white,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    widget.embedded
                                        ? (en ? 'File Tools' : 'أدوات الملفات')
                                        : (en
                                            ? 'Creative Media & Docs Studio'
                                            : 'استوديو الوسائط والمستندات الذكي'),
                                    style: TextStyle(
                                      color: palette.textPrimary,
                                      fontSize: widget.embedded ? 20 : 17.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    en
                                        ? 'Upload an image or video to edit, or a PDF / any file to read and ask questions about.'
                                        : 'ارفع صورة أو فيديو للتعديل والمونتاج، أو ملف PDF وأي صيغة لقراءته والأسئلة عليه.',
                                    style: TextStyle(
                                      color: palette.textMuted,
                                      fontSize: 12.8,
                                      height: 1.45,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        LayoutBuilder(
                          builder: (context, c) {
                            final narrow = c.maxWidth < 500;
                            return Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                for (final m in studioModes)
                                  SizedBox(
                                    width: narrow
                                        ? c.maxWidth
                                        : (c.maxWidth - 20) / 3,
                                    child: Container(
                                      padding: const EdgeInsets.all(11),
                                      decoration: BoxDecoration(
                                        color: palette.surface.withValues(
                                          alpha: palette.isLight ? 0.92 : 0.72,
                                        ),
                                        borderRadius: BorderRadius.circular(15),
                                        border: Border.all(
                                          color: palette.hairline,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(m.icon,
                                              color: palette.resolveAccent(m.color),
                                              size: 20),
                                          const SizedBox(width: 9),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  m.title,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: palette.textPrimary,
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                                Text(
                                                  m.sub,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: palette.textMuted,
                                                    fontSize: 11,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 16),
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: _busy ? null : _pickFile,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 18, vertical: 16),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(18),
                                color: blue.withValues(
                                    alpha: palette.isLight ? 0.08 : 0.12),
                                border: Border.all(
                                  color: blue.withValues(alpha: 0.55),
                                  width: 1.4,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.cloud_upload_rounded,
                                      color: blue, size: 22),
                                  const SizedBox(width: 10),
                                  Flexible(
                                    child: Text(
                                      _file?.name ??
                                          (en ? 'Choose File' : 'اختيار ملف'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: blue,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                    if (_file != null) ...[
                      const SizedBox(height: 16),
                      if (_kind == _FileKind.image) _buildImagePreviewSection(),
                      if (_kind == _FileKind.video) _buildVideoPreviewSection(),
                      _buildAiMagicEditCard(),
                      const SizedBox(height: 14),
                      if (_resultFileBytes != null &&
                          _resultFilename != null &&
                          _kind != _FileKind.image) ...[
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            FilledButton.tonalIcon(
                              onPressed: _downloadSavedOutput,
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF004A77),
                                foregroundColor: const Color(0xFFC2E7FF),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 13),
                              ),
                              icon: const Icon(Icons.download_rounded),
                              label: Text(en
                                  ? 'Download edited file ($_resultFilename)'
                                  : 'تنزيل الملف المعدّل ($_resultFilename)'),
                            ),
                            if (widget.onSendEditedToChat != null)
                              FilledButton.tonalIcon(
                                onPressed: () {
                                  widget.onSendEditedToChat!(
                                    _resultFilename!,
                                    _resultFileBytes!,
                                    false,
                                    _result ??
                                        (en
                                            ? 'File edited successfully.'
                                            : 'تم تعديل الملف بنجاح.'),
                                  );
                                  Navigator.of(context).pop();
                                },
                                icon: const Icon(Icons.send_rounded, size: 17),
                                label: Text(en ? 'Send to chat' : 'إرسال للمحادثة'),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                      ],
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: palette.hairline,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            DropdownButtonFormField<String>(
                              initialValue: _operation,
                              isExpanded: true,
                              dropdownColor: palette.surfaceHigh,
                              style: TextStyle(color: palette.textPrimary),
                              decoration:
                                  InputDecoration(labelText: en ? 'Operation' : 'العملية'),
                              items: _operations
                                  .map(
                                    (operation) => DropdownMenuItem(
                                      value: operation,
                                      child: Text(
                                        _labelFor(operation),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: _busy
                                  ? null
                                  : (value) => setState(() {
                                        _operation = value;
                                        _result = null;
                                      }),
                            ),
                            const SizedBox(height: 14),
                            _buildOperationOptions(),
                            const SizedBox(height: 18),
                            FilledButton.icon(
                              onPressed: _busy ? null : _processFile,
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFA8C7FA),
                                foregroundColor: const Color(0xFF062E6F),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                              ),
                              icon: _busy
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Color(0xFF062E6F),
                                      ),
                                    )
                                  : const Icon(Icons.auto_fix_high_rounded),
                              label: Text(_busy
                                  ? (en ? 'Processing...' : 'جارٍ المعالجة الآن...')
                                  : _operationLabel),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (_result != null) ...[
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Text(
                            en ? 'Result' : 'النتيجة',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                                  color: const Color(0xFFE3E3E3),
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const Spacer(),
                          TextButton.icon(
                            onPressed: () async {
                              await Clipboard.setData(
                                  ClipboardData(text: _result!));
                              _showMessage(en ? 'Text copied.' : 'تم نسخ النص.');
                            },
                            icon: const Icon(Icons.copy_rounded, size: 16),
                            label: Text(en ? 'Copy' : 'نسخ'),
                          ),
                          if (widget.onSendExtractedToChat != null &&
                              _file != null)
                            FilledButton.tonalIcon(
                              onPressed: () {
                                widget.onSendExtractedToChat!(
                                  _file!.name,
                                  (_file!.extension ?? 'file').toLowerCase(),
                                  _result!,
                                );
                                Navigator.of(context).pop();
                              },
                              icon: const Icon(Icons.chat_rounded, size: 16),
                              label: Text(en ? 'Ask Tobi about it' : 'اسأل توبي عنه'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E1F20),
                          border: Border.all(
                            color: const Color(0xFF3C4043),
                          ),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: SelectableText(
                          _result!,
                          style: const TextStyle(
                            color: Color(0xFFE3E3E3),
                            height: 1.6,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
    );
    if (widget.embedded) return content;
    return Directionality(
      textDirection: en ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        backgroundColor: palette.canvas,
        appBar: AppBar(
          backgroundColor: palette.canvas,
          surfaceTintColor: Colors.transparent,
          title: Text(
            widget.initialFile != null
                ? (_kind == _FileKind.video
                    ? (en ? 'Edit Video Directly' : 'تعديل الفيديو مباشرة')
                    : _kind == _FileKind.image
                        ? (en ? 'Edit Image Directly' : 'تعديل الصورة مباشرة')
                        : (en ? 'Edit File Directly' : 'تعديل الملف مباشرة'))
                : (en ? 'File Tools' : 'أدوات الملفات'),
          ),
        ),
        body: content,
      ),
    );
      },
    );
  }

  String _labelFor(String operation) {
    final en = _en;
    return switch (operation) {
      'edit' when _kind == _FileKind.image =>
        en ? 'Edit Image (rotate, filters, colors)' : 'تعديل الصورة (تدوير، فلاتر، ألوان)',
      'edit' when _kind == _FileKind.video =>
        en ? 'Edit Video (trim, speed, rotate, filter)' : 'مونتاج الفيديو (قص، سرعة، تدوير، فلتر)',
      'resize' => en ? 'Resize Image' : 'تغيير حجم الصورة',
      'crop' => en ? 'Crop Image' : 'قص الصورة',
      'convert' => en ? 'Convert Image Format' : 'تحويل صيغة الصورة',
      'compress' => en ? 'Compress Video' : 'ضغط الفيديو',
      'trim' => en ? 'Trim Video' : 'قص الفيديو',
      'extract-audio' => en ? 'Extract Audio (MP3)' : 'استخراج الصوت (MP3)',
      'extract-frames' => en ? 'Extract Frames (images)' : 'استخراج الإطارات (صور)',
      'read' => en ? 'Read / Extract Content' : 'قراءة / استخراج المحتوى',
      'ask' => en ? 'Ask about the file' : 'اسأل عن الملف بالعربية الفصحى',
      'edit' => en ? 'Edit & download file' : 'تعديل الملف وتنزيله',
      _ => en ? 'Choose operation' : 'اختر العملية',
    };
  }
}

class _PreviewBox extends StatelessWidget {
  const _PreviewBox({
    required this.title,
    required this.bytes,
    this.highlighted = false,
  });

  final String title;
  final Uint8List bytes;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 190,
      decoration: BoxDecoration(
        color: const Color(0xFF1E1F20),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: highlighted
              ? const Color(0xFF81C995)
              : const Color(0xFF3C4043),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.memory(
            bytes,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Center(
              child: Icon(Icons.broken_image_outlined, color: Color(0xFF64748B)),
            ),
          ),
          PositionedDirectional(
            top: 8,
            start: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.68),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: highlighted
                      ? const Color(0xFF4ADE80)
                      : const Color(0xFFF8FAFC),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SliderTile extends StatelessWidget {
  const _SliderTile({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.decimals = 2,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final int decimals;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 90,
          child: Text(
            '$label (${value.toStringAsFixed(decimals)})',
            style: const TextStyle(fontSize: 12, color: Color(0xFFCBD5E1)),
          ),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            activeColor: const Color(0xFFA8C7FA),
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}
