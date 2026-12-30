import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../app_state.dart';
import '../github.dart';
import '../store.dart';
import '../util.dart';
import 'quick_upload.dart';
import 'update.dart';

const _model = 'gemini-flash-latest';
final _secret = RegExp(r'\.(jks|keystore)$|(^|/)(key|local)\.properties$|embedded_token|\.env$');
final _textFile = RegExp(r'\.(dart|kt|kts|java|xml|yaml|yml|gradle|properties|json|md|txt|pro)$');
final _block = RegExp(r'^=== FILE: (.+?) ===\r?\n([\s\S]*?)\r?\n=== END ===', multiLine: true);

/// شات Gemini لبناء مشروع جديد أو تحديث مشروع موجود.
class GeminiScreen extends StatefulWidget {
  const GeminiScreen({super.key});
  @override
  State<GeminiScreen> createState() => _GeminiState();
}

class _GeminiState extends State<GeminiScreen> {
  final _input = TextEditingController();
  final _history = <Map<String, dynamic>>[];
  final _chat = <(bool, String)>[];
  final _files = <String, Uint8List>{};
  Repo? _repo;
  bool? _isNew;
  String _context = '';
  bool _busy = false;
  bool _generated = false;

  Future<String?> _key({bool change = false}) async {
    var key = await Store.readSecret('gemini_key');
    if (!change && key != null && key.isNotEmpty) return key;
    if (!mounted) return null;
    var value = '';
    key = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('مفتاح Gemini API'),
        content: TextField(
          obscureText: true,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(hintText: 'من aistudio.google.com'),
          onChanged: (v) => value = v.trim(),
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx, value), child: const Text('حفظ')),
        ],
      ),
    );
    if (key == null || key.isEmpty) return null;
    await Store.writeSecret('gemini_key', key);
    return key;
  }

  Future<void> _pickExisting() async {
    setState(() => _busy = true);
    try {
      final repos = await app.api!.repos();
      if (!mounted) return;
      final repo = await showModalBottomSheet<Repo>(
        context: context,
        builder: (ctx) => ListView(children: [
          for (final r in repos)
            ListTile(title: Text(r.name), onTap: () => Navigator.pop(ctx, r)),
        ]),
      );
      if (repo == null) return;
      final files = readProjectZip(await app.api!.downloadSource(repo));
      final out = StringBuffer();
      for (final f in files.entries) {
        if (!_textFile.hasMatch(f.key) || _secret.hasMatch(f.key)) continue;
        if (out.length + f.value.length > 600000) continue;
        out.writeln('=== FILE: ${f.key} ===\n'
            '${utf8.decode(f.value, allowMalformed: true)}\n=== END ===');
      }
      _files
        ..clear()
        ..addAll(files);
      _context = 'ملفات المشروع الحالي ${repo.name}:\n$out';
      setState(() {
        _repo = repo;
        _isNew = false;
        _chat.add((false, 'حملت مشروع ${repo.name}. اكتبلي التعديل اللي عاوزه.'));
      });
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _busy) return;
    final key = await _key();
    if (key == null || !mounted) return;
    final turn = {
      'role': 'user',
      'parts': [{'text': text}]
    };
    setState(() {
      _busy = true;
      _chat.add((true, text));
      _input.clear();
    });
    try {
      final skill = await rootBundle.loadString('assets/skill.md');
      final system = '$skill\n\nأنت داخل تطبيق على الموبايل، مفيش أدوات ولا ملفات غير اللي في الرسالة. '
          'لما تكتب ملفات استخدم الشكل ده لكل ملف وبمحتواه الكامل:\n'
          '=== FILE: path ===\ncontent\n=== END ===\n'
          'متكتبش ملفات ثنائية ولا مفاتيح أو توكنات. ملف البناء لازم يشغل flutter create لو مجلد android ناقص. '
          'في التعديل ابعت الملفات المتغيرة بس.\n$_context';
      final res = await http
          .post(
            Uri.parse(
                'https://generativelanguage.googleapis.com/v1beta/models/$_model:generateContent'),
            headers: {'x-goog-api-key': key, 'Content-Type': 'application/json'},
            body: jsonEncode({
              'systemInstruction': {
                'parts': [{'text': system}]
              },
              'contents': [..._history, turn],
            }),
          )
          .timeout(const Duration(minutes: 5));
      final json = jsonDecode(utf8.decode(res.bodyBytes));
      if (res.statusCode != 200) throw '${json['error']?['message'] ?? res.statusCode}';
      final candidate = (json['candidates'] as List?)?.first;
      final parts = candidate?['content']?['parts'] as List?;
      if (parts == null) throw 'Gemini مرجعش رد.';
      final reply = parts.map((p) => p['text'] ?? '').join();
      final complete = candidate['finishReason'] == 'STOP';
      final found = _block.allMatches(reply).toList();
      // رد مقطوع = مشروع ناقص، فمنضيفش ملفاته.
      if (complete) {
        for (final m in found) {
          final path = m[1]!.trim();
          if (path.startsWith('/') || path.contains('..') || _secret.hasMatch(path)) continue;
          _files[path] = Uint8List.fromList(utf8.encode('${m[2]}\n'));
          _generated = true;
        }
      }
      _history
        ..add(turn)
        ..add({'role': 'model', 'parts': parts});
      var shown = reply.replaceAll(_block, '').trim();
      if (found.isNotEmpty) shown += '\n\n📄 ${found.map((m) => m[1]).join('\n📄 ')}';
      if (!complete) shown += '\n\n⚠️ الرد اتقطع، اطلب منه يكمل على أجزاء أصغر.';
      if (mounted) setState(() => _chat.add((false, shown.trim())));
    } catch (e) {
      if (mounted) {
        _input.text = text;
        showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _upload() async {
    final archive = Archive();
    for (final f in _files.entries) {
      archive.addFile(ArchiveFile(f.key, f.value.length, f.value));
    }
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/gemini_project.zip');
    await file.writeAsBytes(ZipEncoder().encode(archive)!, flush: true);
    if (!mounted) return;
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => QuickUploadScreen(initialPath: file.path, repo: _repo)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('مساعد Gemini'), actions: [
        IconButton(onPressed: () => _key(change: true), icon: const Icon(Icons.key)),
      ]),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: ListView(padding: const EdgeInsets.all(12), children: [
              const Text('عاوز تعمل مشروع جديد ولا تحدث مشروع موجود؟'),
              const SizedBox(height: 8),
              if (_isNew == null)
                Wrap(spacing: 8, children: [
                  FilledButton(
                      onPressed: _busy ? null : () => setState(() => _isNew = true),
                      child: const Text('مشروع جديد')),
                  OutlinedButton(
                      onPressed: _busy ? null : _pickExisting,
                      child: const Text('تحديث مشروع موجود')),
                ]),
              for (final (mine, text) in _chat)
                Card(
                  color: mine ? scheme.primaryContainer : null,
                  child: Padding(
                      padding: const EdgeInsets.all(12), child: SelectableText(text)),
                ),
            ]),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_generated)
            FilledButton.icon(
              onPressed: _busy ? null : _upload,
              icon: const Icon(Icons.rocket_launch),
              label: const Text('رفع المشروع وبناؤه'),
            ),
          if (_isNew != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(children: [
                Expanded(
                  child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 5,
                      decoration: const InputDecoration(hintText: 'اكتب هنا...')),
                ),
                IconButton(onPressed: _busy ? null : _send, icon: const Icon(Icons.send)),
              ]),
            ),
        ]),
      ),
    );
  }
}
