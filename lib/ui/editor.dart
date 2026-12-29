import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../github.dart';
import '../util.dart';

class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key, required this.repo, required this.path});
  final Repo repo;
  final String path;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  final _controller = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  bool _binary = false;
  bool _tooBig = false;
  bool _isImage = false;
  Uint8List? _bytes;
  bool _dirty = false;
  String? _sha;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final file = await app.api!.file(widget.repo, widget.path);
      final lower = widget.path.toLowerCase();
      final isImage = lower.endsWith('.png') ||
          lower.endsWith('.jpg') ||
          lower.endsWith('.jpeg') ||
          lower.endsWith('.webp') ||
          lower.endsWith('.gif') ||
          lower.endsWith('.bmp');
      final tooBig = file.bytes.length > 1024 * 1024;
      String text = '';
      var binary = false;
      if (tooBig) {
        binary = true;
      } else {
        try {
          text = utf8.decode(file.bytes);
          if (text.contains('\u0000')) binary = true;
        } catch (_) {
          binary = true;
          text = '';
        }
      }
      setState(() {
        _binary = binary;
        _tooBig = tooBig;
        _isImage = isImage;
        _bytes = file.bytes;
        _sha = file.sha;
        _controller.text = text;
        _dirty = false;
      });
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('GhException: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final bytes = Uint8List.fromList(utf8.encode(_controller.text));
      await app.api!.putFile(widget.repo, widget.path, bytes,
          message: 'تعديل ${widget.path} من تطبيق Build App', sha: _sha);
      if (!mounted) return;
      setState(() => _dirty = false);
      showInfo(context, 'اتحفظ على جيت هاب');
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('فيه تعديلات مش متحفظة'),
        content: const Text('عايز تسيب الملف من غير حفظ؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('أكمل')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('اسيب')),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(widget.path.split('/').last,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              if (_dirty)
                Text('مسودة غير محفوظة',
                    style: TextStyle(
                        fontSize: 10,
                        color: Theme.of(context).colorScheme.error,
                        fontFamily: 'Tajawal')),
            ],
          ),
          actions: [
            if (!_binary)
              IconButton(
                tooltip: 'حفظ',
                onPressed: _saving || _loading ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.save_outlined),
              ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(onPressed: _load, child: const Text('حاول تاني')),
                      ]),
                    ),
                  )
                : _isImage && _bytes != null
                    ? Center(
                        child: InteractiveViewer(
                          maxScale: 4,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Image.memory(_bytes!, fit: BoxFit.contain),
                          ),
                        ),
                      )
                    : _binary
                    ? EmptyState(
                        icon: Icons.lock_outline,
                        title: _tooBig
                            ? 'الملف أكبر من 1 ميجابايت'
                            : 'هذا الملف ثنائي (Binary)',
                        subtitle: 'لا يمكن تحريره نصيا من هنا.')
                    : Padding(
                        padding: const EdgeInsets.all(12),
                        child: TextField(
                          controller: _controller,
                          maxLines: null,
                          expands: true,
                          textAlignVertical: TextAlignVertical.top,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                              fontFamily: 'monospace', fontSize: 13, height: 1.45),
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.all(12),
                          ),
                          onChanged: (_) {
                            if (!_dirty) setState(() => _dirty = true);
                          },
                        ),
                      ),
      ),
    );
  }
}
