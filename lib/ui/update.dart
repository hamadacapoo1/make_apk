import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../github.dart';
import '../native.dart';
import 'run.dart';

/// بطاقة النسخة الحالية + زرار رفع تحديث ZIP.
class UpdateCard extends StatefulWidget {
  const UpdateCard({super.key, required this.repo, required this.onDone});
  final Repo repo;
  final VoidCallback onDone;

  @override
  State<UpdateCard> createState() => _UpdateCardState();
}

class _UpdateCardState extends State<UpdateCard> {
  String _version = '...';
  String _details = '';
  String? _status;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<String?> _text(String path) async {
    try {
      final f = await app.api!.file(widget.repo, path);
      return utf8.decode(f.bytes, allowMalformed: true);
    } on GhException catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  Future<void> _load() async {
    if (AppState.demoMode) return;
    var version = 'غير معروف';
    var details = '';
    try {
      // النسخة بتتقرا من ملفات المشروع نفسها عشان تفضل صح لو اتعدلت من المحرر.
      for (final p in _versionFiles) {
        final text = await _text(p);
        final v = text == null ? null : _parseVersion(p, text);
        if (v != null) {
          version = v;
          break;
        }
      }
      final meta = await _text('.buildapp.json');
      if (meta != null) {
        final j = jsonDecode(meta) as Map<String, dynamic>;
        details = 'آخر تحديث #${j['upload']} - ${j['date']}\n${j['zip']}';
      }
    } catch (_) {
      details = 'مش قادر أقرا النسخة دلوقتي.';
    }
    if (mounted) {
      setState(() {
        _version = version;
        _details = details;
      });
    }
  }

  void _say(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _update() async {
    if (AppState.demoMode) return _say('رفع الملفات متاح في نسخة أندرويد.');
    final path = await Native.pickZipFile();
    if (path == null || !mounted) return;
    setState(() => _status = 'بجهّز الملفات...');
    try {
      if (await File(path).length() > 100 * 1024 * 1024) throw 'الملف أكبر من 100 ميجا.';
      final files = readProjectZip(await File(path).readAsBytes());
      var next = 'غير معروف';
      for (final p in _versionFiles) {
        final data = files[p];
        final v = data == null ? null : _parseVersion(p, utf8.decode(data, allowMalformed: true));
        if (v != null) {
          next = v;
          break;
        }
      }
      await _load();
      if (!mounted) return;
      final older = _notNewer(next, _version);
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(older ? 'تنبيه: النسخة مش أحدث' : 'رفع تحديث'),
          content: Text('الحالية: $_version\nالجديدة: $next\n\n'
              'ملفات المشروع هتتبدل بمحتوى الـ ZIP، وأي ملف مش موجود فيه هيتمسح '
              '(ما عدا ملفات البناء والتوقيع).'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ارفع')),
          ],
        ),
      );
      if (ok != true) return;
      final sha = await app.api!.replaceProject(widget.repo, files, path.split('/').last, (s) {
        Native.updateWatch('Build App', '${widget.repo.name}: $s');
        if (mounted) setState(() => _status = s);
      });
      await _load();
      _say('التحديث اترفع. تابع البناء من تبويب البناء.');
      widget.onDone();
      if (mounted) await openNewRun(context, widget.repo, (r) => r.raw['head_sha'] == sha);
    } catch (e) {
      _say('$e');
    } finally {
      if (mounted) setState(() => _status = null);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Column(children: [
          ListTile(
            leading: const Icon(Icons.verified_outlined),
            title: Text('النسخة الحالية: $_version'),
            subtitle: _status != null
                ? Text(_status!)
                : (_details.isEmpty ? null : Text(_details)),
            trailing: FilledButton.icon(
              onPressed: _status == null ? _update : null,
              icon: const Icon(Icons.upload_file),
              label: const Text('تحديث ZIP'),
            ),
          ),
          if (_status != null) const LinearProgressIndicator(),
        ]),
      );
}

const _versionFiles = ['pubspec.yaml', 'app/build.gradle.kts', 'app/build.gradle'];

String? _parseVersion(String path, String text) {
  final re = path.endsWith('.yaml')
      ? RegExp(r'^version:\s*([^\s#]+)', multiLine: true)
      : RegExp('versionName\\s*=?\\s*["\']([^"\']+)');
  return re.firstMatch(text)?.group(1);
}

bool _notNewer(String next, String current) {
  List<int> n(String v) =>
      RegExp(r'\d+').allMatches(v).map((m) => int.parse(m[0]!)).toList();
  final a = n(next), b = n(current);
  if (a.isEmpty || b.isEmpty) return false;
  for (var i = 0; i < a.length && i < b.length; i++) {
    if (a[i] != b[i]) return a[i] < b[i];
  }
  return a.length <= b.length;
}

Map<String, Uint8List> readProjectZip(Uint8List bytes) {
  var files = <String, Uint8List>{
    for (final f in ZipDecoder().decodeBytes(bytes).files)
      if (f.isFile && !f.name.startsWith('__MACOSX'))
        f.name: Uint8List.fromList(f.content as List<int>)
  };
  if (files.isEmpty) throw 'الملف المضغوط مفيهوش ملفات.';
  // لو المشروع كله جوه فولدر واحد، شيل الفولدر ده.
  final top = files.keys.first.split('/').first;
  if (!['.github', 'app', 'lib', 'android', 'src'].contains(top) &&
      files.keys.every((k) => k.startsWith('$top/'))) {
    files = files.map((k, v) => MapEntry(k.substring(top.length + 1), v));
  }
  files.removeWhere((k, _) =>
      RegExp(r'(^|/)(\.git|\.dart_tool|\.gradle)/|^(android/)?(app/)?build/').hasMatch(k));
  if (files.length > 400) throw 'عدد الملفات أكبر من 400.';
  return files;
}
