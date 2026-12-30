import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../github.dart';
import '../native.dart';
import '../util.dart';
import 'project.dart';
import 'projects.dart';
import 'run.dart';
import 'update.dart';

/// صفحة الرفع السريع اللي بتظهر بعد أول تسجيل دخول.
class QuickUploadScreen extends StatefulWidget {
  const QuickUploadScreen({super.key, this.initialPath, this.repo});
  final String? initialPath;
  final Repo? repo; // لو موجود: تحديث لنفس المشروع

  @override
  State<QuickUploadScreen> createState() => _QuickUploadState();
}

class _QuickUploadState extends State<QuickUploadScreen> {
  late String? _path = widget.initialPath;
  String _name = '';
  bool _private = true;
  String? _status;

  Future<void> _upload() async {
    final path = _path;
    if (path == null) return showInfo(context, 'اختار ملف ZIP الأول.');
    final existing = widget.repo;
    if (existing == null && !RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(_name)) {
      return showInfo(context, 'اكتب اسم المشروع بالإنجليزي من غير مسافات.');
    }
    setState(() => _status = 'بجهّز الملفات...');
    try {
      final files = readProjectZip(await File(path).readAsBytes());
      final signing = RegExp(r'\.(jks|keystore)$|(^|/)key\.properties$');
      if (existing == null && !_private && files.keys.any(signing.hasMatch)) {
        throw 'المشروع فيه مفتاح توقيع، اختار "خاص".';
      }
      if (existing == null && !files.keys.any((k) => k.startsWith('.github/workflows/'))) {
        files[kStarterWorkflowPath] = Uint8List.fromList(kStarterWorkflow.codeUnits);
      }
      final api = app.api!;
      final repo = existing ?? await api.createRepo(_name, private: _private);
      final sha = await api.replaceProject(repo, files, path.split('/').last, (s) {
        Native.updateWatch('Build App', '${repo.name}: $s');
        if (mounted) setState(() => _status = s);
      });
      if (!mounted) return;
      Navigator.of(context)
          .pushReplacement(MaterialPageRoute(builder: (_) => ProjectScreen(repo: repo)));
      final ctx = Navigator.of(context).context;
      await openNewRun(ctx, repo, (r) => r.raw['head_sha'] == sha);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _status = null);
    }
  }

  Widget _card(List<Widget> children) => Card(
        margin: const EdgeInsets.only(bottom: 14),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      );

  @override
  Widget build(BuildContext context) {
    const bold = TextStyle(fontWeight: FontWeight.w800);
    final login = app.login ?? '';
    final avatar = app.avatar ?? '';
    return Scaffold(
      appBar: AppBar(centerTitle: false, title: const Text('Build App')),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        _card([
          Row(children: [
            CircleAvatar(
              backgroundImage: avatar.isEmpty ? null : NetworkImage(avatar),
              child: avatar.isEmpty ? const Icon(Icons.person) : null,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text('@$login', style: bold, textDirection: TextDirection.ltr)),
            OutlinedButton.icon(
              onPressed: () async {
                Navigator.of(context).popUntil((r) => r.isFirst);
                await app.signOut();
              },
              icon: const Icon(Icons.logout),
              label: const Text('تسجيل خروج'),
            ),
          ]),
        ]),
        _card([
          const Text('ملف السورس (ZIP)', style: bold),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              final p = await Native.pickZipFile();
              if (p != null && mounted) setState(() => _path = p);
            },
            icon: const Icon(Icons.folder_zip_outlined),
            label: Text(_path == null ? 'اختيار ملف ZIP' : _path!.split('/').last),
          ),
        ]),
        if (widget.repo != null)
          _card([Text('تحديث مشروع: ${widget.repo!.name}', style: bold)])
        else
        _card([
          const Text('اسم المستودع', style: bold),
          const SizedBox(height: 12),
          TextField(
            decoration: const InputDecoration(hintText: 'أدخل اسم المشروع بالإنجليزية'),
            onChanged: (v) => _name = v.trim(),
          ),
          const SizedBox(height: 12),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('خاص')),
              ButtonSegment(value: false, label: Text('عام')),
            ],
            selected: {_private},
            onSelectionChanged: (v) => setState(() => _private = v.first),
          ),
        ]),
        FilledButton.icon(
          onPressed: _status == null ? _upload : null,
          icon: const Icon(Icons.cloud_upload_outlined),
          label: Text(_status ?? 'رفع'),
        ),
        if (_status != null) const LinearProgressIndicator(),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('عرض مشاريعي'),
        ),
      ]),
    );
  }
}
