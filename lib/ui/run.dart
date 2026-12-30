import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../github.dart';
import '../native.dart';
import '../util.dart';

/// يستنى التشغيلة الجديدة تظهر ويفتحها.
Future<void> openNewRun(BuildContext context, Repo repo, bool Function(GhRun) match) async {
  if (AppState.demoMode) return;
  showInfo(context, 'بفتح التشغيلة...');
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(const Duration(seconds: 3));
    if (!context.mounted) return;
    try {
      final found = (await app.api!.runs(repo)).where(match).toList()
        ..sort((a, b) => b.id.compareTo(a.id));
      if (found.isNotEmpty && context.mounted) {
        await Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => RunScreen(repo: repo, runId: found.first.id)));
        return;
      }
    } catch (_) {}
  }
  if (context.mounted) showInfo(context, 'التشغيلة لسه ما ظهرتش، بص في تبويب البناء.');
}

class RunScreen extends StatefulWidget {
  const RunScreen({super.key, required this.repo, required this.runId});
  final Repo repo;
  final int runId;

  @override
  State<RunScreen> createState() => _RunScreenState();
}

class _RunScreenState extends State<RunScreen> {
  GhRun? _run;
  List<GhJob> _jobs = [];
  bool _loading = true;
  String? _error;
  Timer? _timer;
  bool _watching = false;
  Timer? _ticker;
  double _percent = 0;
  int _expected = 360; // ثواني، بتتظبط من آخر بناء ناجح
  String? _apkPath;
  bool _busy = false;
  double _downloaded = 0;

  @override
  void initState() {
    super.initState();
    _load(initial: true);
    _estimate();
    _findDownloaded();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  Future<void> _estimate() async {
    try {
      for (final r in await app.api!.runs(widget.repo)) {
        if (r.id == widget.runId || r.conclusion != 'success') continue;
        final a = DateTime.tryParse(r.raw['run_started_at'] as String? ?? '');
        final b = DateTime.tryParse(r.raw['updated_at'] as String? ?? '');
        if (a != null && b != null && b.difference(a).inSeconds > 30) {
          _expected = b.difference(a).inSeconds;
          return;
        }
      }
    } catch (_) {}
  }

  // جيت هاب مش بيدي نسبة حقيقية، فدي تقدير بالوقت وبتقف عند 95% لحد ما يخلص.
  void _tick() {
    final run = _run;
    if (!mounted || run == null || run.done) return;
    final start = DateTime.tryParse(run.createdAt);
    if (start == null) return;
    final p = (DateTime.now().difference(start).inSeconds / _expected).clamp(0.0, 0.95);
    if (p > _percent) setState(() => _percent = p);
  }

  Future<String> _cachePath() async =>
      '${(await getTemporaryDirectory()).path}/run_${widget.runId}.apk';

  Future<void> _findDownloaded() async {
    if (AppState.demoMode || !Native.supported) return;
    final path = await _cachePath();
    if (await File(path).exists() && mounted) setState(() => _apkPath = path);
  }

  Future<void> _download({required bool install}) async {
    if (_busy) return;
    if (AppState.demoMode || !Native.supported) {
      showInfo(context, 'التحميل متاح في نسخة أندرويد.');
      return;
    }
    setState(() {
      _busy = true;
      _downloaded = 0;
    });
    try {
      final list = (await app.api!.artifacts(widget.repo, widget.runId))
          .where((a) => !a.expired);
      List<ArchiveFile> apks = [];
      for (final a in list) {
        apks = _extractApks(await app.api!.downloadArtifactWithProgress(widget.repo, a, (p) {
          // نحدّث الشاشة بس لما النسبة تتغير.
          if (mounted && (p * 100).floor() != (_downloaded * 100).floor()) {
            setState(() => _downloaded = p);
          }
        }));
        if (apks.isNotEmpty) break;
      }
      if (apks.isEmpty) throw 'مفيش ملف APK في التشغيلة دي.';
      final path = await _cachePath();
      await File('$path.part').writeAsBytes(apks.first.content as List<int>, flush: true);
      await File('$path.part').rename(path);
      final saved = await Native.saveToDownloads(
          path, '${widget.repo.name}-${widget.runId}.apk');
      if (!mounted) return;
      setState(() => _apkPath = path);
      showInfo(context, saved.isEmpty ? 'الملف اتحمل وجاهز للتثبيت.' : 'اتحفظ في $saved');
      if (install) await _installPath(path);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ticker?.cancel();
    if (_watching) Native.stopWatch();
    super.dispose();
  }

  Future<void> _load({bool initial = false}) async {
    try {
      final api = app.api!;
      final run = await api.run(widget.repo, widget.runId);
      final jobs = await api.jobs(widget.repo, widget.runId);
      if (!mounted) return;
      setState(() {
        _run = run;
        _jobs = jobs;
        _error = null;
      });
      _timer?.cancel();
      if (!run.done) {
        _watching = true;
        final label = '${run.name} #${run.runNumber}';
        if (initial) {
          Native.startWatch('Build App', 'بتتابع البناء: $label');
        } else {
          Native.updateWatch('Build App', 'بتتابع البناء: $label');
        }
        _timer = Timer(const Duration(seconds: 5), _load);
      } else if (_watching) {
        _watching = false;
        Native.updateWatch(
            'Build App', 'البناء خلص: ${statusLabel(run.status, run.conclusion)}');
        Native.stopWatch();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('GhException: ', ''));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showLog() async {
    final messenger = ScaffoldMessenger.of(context);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(children: [
          CircularProgressIndicator(),
          SizedBox(width: 20),
          Expanded(child: Text('بجيب سجل البناء...')),
        ]),
      ),
    );
    String log;
    try {
      log = await app.api!.runLog(widget.repo, widget.runId);
    } catch (e) {
      if (mounted) Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(content: Text('مش قادر أجيب السجل: $e')));
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    final analysis = analyzeLog(log);
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        maxChildSize: 0.95,
        builder: (ctx, scroll) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                const Icon(Icons.terminal),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('سجل البناء',
                      style: Theme.of(ctx)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700)),
                ),
                IconButton(
                  tooltip: 'نسخ الكل',
                  icon: const Icon(Icons.copy_all),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: log));
                    showInfo(ctx, 'اتنسخ');
                  },
                ),
              ]),
              Card(
                color: Theme.of(ctx).colorScheme.errorContainer.withValues(alpha: 0.35),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(analysis.summary,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      if (analysis.lines.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        for (final line in analysis.lines.take(6))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(line,
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(
                                    fontFamily: 'monospace', fontSize: 11)),
                          ),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: TextButton.icon(
                            onPressed: () {
                              Clipboard.setData(
                                  ClipboardData(text: analysis.lines.join('\n')));
                              showInfo(ctx, 'اتنسخ');
                            },
                            icon: const Icon(Icons.copy, size: 16),
                            label: const Text('نسخ الأخطاء'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: SingleChildScrollView(
                  controller: scroll,
                  child: SelectableText(
                    log,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 11, height: 1.4),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showArtifacts() async {
    List<GhArtifact> artifacts;
    try {
      artifacts = await app.api!.artifacts(widget.repo, widget.runId);
    } catch (e) {
      if (mounted) showError(context, e);
      return;
    }
    if (!mounted) return;
    if (artifacts.isEmpty) {
      showInfo(context, 'مفيش ملفات ناتجة عن البناء ده.');
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text('ملفات البناء',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            ),
            for (final a in artifacts)
              ListTile(
                leading: const Icon(Icons.folder_zip_outlined),
                title: Text(a.name),
                subtitle: Text(a.expired ? 'انتهت صلاحيتها' : a.sizeLabel),
                trailing: const Icon(Icons.download),
                enabled: !a.expired,
                onTap: a.expired ? null : () => _downloadArtifact(a),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _downloadArtifact(GhArtifact artifact) async {
    Navigator.of(context).pop();
    final progress = ValueNotifier<double?>(null);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ValueListenableBuilder<double?>(
              valueListenable: progress,
              builder: (_, v, __) => LinearProgressIndicator(value: v),
            ),
            const SizedBox(height: 16),
            const Text('بنزّل حزمة البناء...'),
          ],
        ),
      ),
    );
    try {
      final bytes = await app.api!.downloadArtifact(widget.repo, artifact);
      final apks = _extractApks(bytes);
      if (!mounted) return;
      Navigator.of(context).pop();
      if (apks.isEmpty) {
        showInfo(context, 'مفيش ملف APK جوه الحزمة.');
        return;
      }
      final file = apks.first;
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.android, color: Color(0xFF2E7D32)),
                title: Text(file.name.split('/').last),
                subtitle: Text(sizeLabel(file.content.length)),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.install_mobile),
                title: const Text('تثبيت على الجهاز'),
                onTap: () {
                  Navigator.pop(ctx);
                  _install(file);
                },
              ),
              ListTile(
                leading: const Icon(Icons.download_outlined),
                title: const Text('حفظ في التنزيلات'),
                onTap: () {
                  Navigator.pop(ctx);
                  _save(file);
                },
              ),
              ListTile(
                leading: const Icon(Icons.share_outlined),
                title: const Text('مشاركة الملف'),
                onTap: () {
                  Navigator.pop(ctx);
                  _share(file);
                },
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        Navigator.of(context).pop();
        showError(context, e);
      }
    }
  }

  List<ArchiveFile> _extractApks(Uint8List zipBytes) {
    final archive = ZipDecoder().decodeBytes(zipBytes);
    return archive.files
        .where((f) => f.isFile && f.name.toLowerCase().endsWith('.apk'))
        .toList();
  }

  Future<String?> _writeTemp(ArchiveFile file) async {
    if (AppState.demoMode || !Native.supported) return null;
    final dir = await getTemporaryDirectory();
    final name = file.name.split('/').last;
    final out = File('${dir.path}/$name');
    await out.writeAsBytes(file.content as List<int>, flush: true);
    return out.path;
  }

  Future<void> _install(ArchiveFile file) async {
    final path = await _writeTemp(file);
    if (path == null) {
      showInfo(context, 'التثبيت متاح في نسخة أندرويد.');
      return;
    }
    await _installPath(path);
  }

  Future<void> _installPath(String path) async {
    final allowed = await Native.canInstallPackages();
    if (!allowed) {
      if (!mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('محتاج إذن التثبيت'),
          content: const Text(
              'افتح الإعدادات واسمح لتطبيق Build App إنه يثبّت تطبيقات، وبعدين ارجع واضغط تثبيت تاني.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('افتح الإعدادات')),
          ],
        ),
      );
      if (ok == true) await Native.openInstallSettings();
      return;
    }
    final message = await Native.installApk(path);
    if (!mounted) return;
    showInfo(context, message.isEmpty ? 'بنجهّز التثبيت...' : message);
  }

  Future<void> _save(ArchiveFile file) async {
    final path = await _writeTemp(file);
    if (path == null) {
      showInfo(context, 'الحفظ متاح في نسخة أندرويد.');
      return;
    }
    final name = file.name.split('/').last;
    final saved = await Native.saveToDownloads(path, name);
    if (!mounted) return;
    showInfo(context, saved.isEmpty ? 'مش قادر أحفظ الملف.' : 'اتحفظ في $saved');
  }

  Future<void> _share(ArchiveFile file) async {
    final path = await _writeTemp(file);
    if (path == null) {
      showInfo(context, 'المشاركة متاحة في نسخة أندرويد.');
      return;
    }
    await Native.shareFile(path, file.name.split('/').last);
  }

  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('إيقاف البناء'),
        content: const Text('إيقاف هذا البناء الآن؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('إيقاف')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await app.api!.cancelRun(widget.repo, widget.runId);
      if (!mounted) return;
      showInfo(context, 'إرسال أمر إيقاف البناء...');
      await Future<void>.delayed(const Duration(seconds: 3));
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('حذف التشغيلة'),
        content: const Text('هيتم حذف التشغيلة وسجلها من جيت هاب.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await app.api!.deleteRun(widget.repo, widget.runId);
      if (!mounted) return;
      showInfo(context, 'اتحذفت التشغيلة');
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final run = _run;
    return Scaffold(
      appBar: AppBar(
        title: Text(run == null ? 'البناء' : '${run.name} #${run.runNumber}',
            style: const TextStyle(fontSize: 16)),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'cancel') _cancel();
              if (v == 'delete') _delete();
              if (v == 'open' && run != null && run.htmlUrl.isNotEmpty) {
                launchUrl(Uri.parse(run.htmlUrl), mode: LaunchMode.externalApplication);
              }
            },
            itemBuilder: (_) => [
              if (run != null && !run.done)
                const PopupMenuItem(
                  value: 'cancel',
                  child: Text('إيقاف البناء'),
                ),
              if (run != null && run.done)
                const PopupMenuItem(
                  value: 'delete',
                  child: Text('حذف التشغيلة'),
                ),
              const PopupMenuItem(value: 'open', child: Text('فتح على جيت هاب')),
            ],
          ),
        ],
      ),
      body: _loading && run == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && run == null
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
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                Expanded(
                                  child: Text(run == null ? '' : run.branch, textDirection: TextDirection.ltr),
                                ),
                                if (run != null)
                                  StatusChip(
                                      status: run.status, conclusion: run.conclusion),
                              ]),
                              const SizedBox(height: 8),
                              Text(run == null ? '' : timeAgo(run.createdAt),
                                  style: Theme.of(context).textTheme.bodySmall),
                              if (run != null && !run.done) ...[
                                const SizedBox(height: 12),
                                LinearProgressIndicator(value: _percent, minHeight: 10),
                                Text('${(_percent * 100).floor()}% (تقريبي)'),
                                const SizedBox(height: 10),
                                Row(children: [
                                  const Expanded(
                                    child: Text('بيتابع البناء في الخلفية، هتلاقي إشعار فوق.',
                                        style: TextStyle(fontSize: 12)),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _cancel,
                                    icon: const Icon(Icons.stop_circle_outlined, size: 18),
                                    label: const Text('إيقاف'),
                                  ),
                                ]),
                              ],
                            ],
                          ),
                        ),
                      ),
                      if (run != null && run.done && run.conclusion == 'success') ...[
                        const SizedBox(height: 8),
                        const LinearProgressIndicator(value: 1, minHeight: 10),
                        const Text('100% البناء نجح'),
                        const SizedBox(height: 8),
                        if (_busy) ...[
                          LinearProgressIndicator(value: _downloaded, minHeight: 10),
                          Text(_downloaded < 1
                              ? 'بيحمل ${(_downloaded * 100).floor()}%'
                              : '100% بيجهز الملف...'),
                          const SizedBox(height: 8),
                        ],
                        if (_apkPath == null) ...[
                          FilledButton.icon(
                            onPressed: _busy ? null : () => _download(install: true),
                            icon: const Icon(Icons.install_mobile),
                            label: const Text('تحميل وتثبيت'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _busy ? null : () => _download(install: false),
                            icon: const Icon(Icons.download),
                            label: const Text('تحميل فقط'),
                          ),
                        ] else
                          FilledButton.icon(
                            onPressed: () => _installPath(_apkPath!),
                            icon: const Icon(Icons.install_mobile),
                            label: const Text('تثبيت'),
                          ),
                      ],
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _showLog,
                            icon: const Icon(Icons.terminal, size: 18),
                            label: const Text('السجل'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _showArtifacts,
                            icon: const Icon(Icons.download, size: 18),
                            label: const Text('الملفات'),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 12),
                      if (_jobs.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                          child: Text('خطوات البناء',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700)),
                        ),
                      for (final job in _jobs)
                        Card(
                          child: Column(
                            children: [
                              ListTile(
                                title: Text(job.name, textDirection: TextDirection.ltr),
                                trailing: StatusChip(
                                    status: job.status, conclusion: job.conclusion),
                              ),
                              const Divider(height: 1),
                              for (final step in job.steps)
                                ListTile(
                                  dense: true,
                                  leading: _stepIcon(step),
                                  title: Text(step.name,
                                      textDirection: TextDirection.ltr,
                                      style: const TextStyle(fontSize: 13)),
                                  trailing: step.status == 'in_progress'
                                      ? const SizedBox(
                                          width: 14,
                                          height: 14,
                                          child:
                                              CircularProgressIndicator(strokeWidth: 2))
                                      : null,
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
    );
  }

  Widget _stepIcon(GhStep step) {
    if (step.status == 'in_progress') {
      return const Icon(Icons.sync, size: 18, color: Color(0xFF1565C0));
    }
    switch (step.conclusion) {
      case 'success':
        return const Icon(Icons.check_circle, size: 18, color: Color(0xFF2E7D32));
      case 'failure':
        return const Icon(Icons.cancel, size: 18, color: Color(0xFFC62828));
      case 'skipped':
        return const Icon(Icons.remove_circle_outline, size: 18, color: Color(0xFF757575));
      default:
        return const Icon(Icons.radio_button_unchecked, size: 18, color: Color(0xFF9E9E9E));
    }
  }
}
