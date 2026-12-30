import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../github.dart';
import '../native.dart';
import '../store.dart';
import '../util.dart';
import 'about.dart';
import 'project.dart';
import 'gemini.dart';
import 'quick_upload.dart';
import 'repo_menu.dart';
import 'run.dart';

/// ملف بناء جاهز بيتضاف للمشروع الجديد عشان زرار "ابدأ بناء" يشتغل على طول.
const String kStarterWorkflow = '''name: Android Build
on:
  workflow_dispatch:
  push:
    branches: [ main ]
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: '17'
      - uses: subosito/flutter-action@v2
        with:
          channel: stable
      - run: flutter pub get
      - run: flutter build apk --release
      - uses: actions/upload-artifact@v4
        with:
          name: app-release
          path: build/app/outputs/flutter-apk/app-release.apk
''';

const String kStarterWorkflowPath = '.github/workflows/build.yml';

class ProjectsScreen extends StatefulWidget {
  const ProjectsScreen({super.key});

  @override
  State<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends State<ProjectsScreen> {
  final List<Repo> _repos = [];
  bool _loading = true;
  String? _error;
  String _query = '';
  String _scope = 'all'; // all | private | public
  String _sort = 'date'; // name | date
  bool _ascending = false;
  bool _grid = false;
  bool _appOnly = false;

  Future<void> _loadView() async {
    final sort = await Store.readPref('sort');
    final asc = await Store.readPref('asc');
    final grid = await Store.readPref('grid');
    final appOnly = await Store.readPref('appOnly');
    if (!mounted) return;
    setState(() {
      _sort = sort ?? _sort;
      _ascending = asc == '1';
      _grid = grid == '1';
      _appOnly = appOnly == '1';
    });
  }

  void _setView({String? sort, bool? ascending, bool? grid}) {
    setState(() {
      _sort = sort ?? _sort;
      _ascending = ascending ?? _ascending;
      _grid = grid ?? _grid;
    });
    Store.writePref('sort', _sort);
    Store.writePref('asc', _ascending ? '1' : '0');
    Store.writePref('grid', _grid ? '1' : '0');
  }

  @override
  void initState() {
    super.initState();
    _loadView();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (await Store.readPref('quick') != '1' || !mounted) return;
      await Store.writePref('quick', '0');
      if (!mounted) return;
      await Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const QuickUploadScreen()));
      if (mounted) _load();
    });
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = app.api!;
      final all = <Repo>[];
      for (var page = 1; page <= 3; page++) {
        final batch = await api.repos(page: page);
        all.addAll(batch);
        if (batch.length < 100) break;
      }
      setState(() => _repos
        ..clear()
        ..addAll(all));
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('GhException: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Repo> get _filtered {
    var list = List<Repo>.of(_repos)
      ..sort((a, b) {
        final c = _sort == 'name'
            ? a.name.toLowerCase().compareTo(b.name.toLowerCase())
            : a.updatedAt.compareTo(b.updatedAt);
        return _ascending ? c : -c;
      });
    if (_appOnly) list = list.where((r) => r.fromApp).toList();
    if (_scope == 'private') list = list.where((r) => r.private).toList();
    if (_scope == 'public') list = list.where((r) => !r.private).toList();
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return list;
    return list
        .where((r) =>
            r.name.toLowerCase().contains(q) ||
            r.description.toLowerCase().contains(q))
        .toList();
  }

  Future<void> _createProject() async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _NewProjectDialog(),
    );
    if (result == null) return;
    setState(() => _loading = true);
    try {
      final repo = await app.api!.createRepo(
        result['name'] as String,
        description: result['description'] as String? ?? '',
        private: result['private'] as bool? ?? true,
      );
      if (result['workflow'] == true) {
        await app.api!.putFile(repo, kStarterWorkflowPath,
            Uint8List.fromList(kStarterWorkflow.codeUnits),
            message: 'إضافة ملف بناء أندرويد');
      }
      await _load();
      if (!mounted) return;
      Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => ProjectScreen(repo: repo)));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _uploadZip() async {
    if (AppState.demoMode) {
      showInfo(context, 'رفع الملفات متاح في نسخة أندرويد.');
      return;
    }
    final pickedPath = await Native.pickZipFile();
    if (pickedPath == null) return;
    final Uint8List bytes;
    try {
      bytes = await File(pickedPath).readAsBytes();
    } catch (_) {
      if (mounted) showInfo(context, 'مش قادر أقرا الملف.');
      return;
    }
    if (bytes.length > 100 * 1024 * 1024) {
      if (mounted) showInfo(context, 'الملف أكبر من 100 ميجا.');
      return;
    }
    if (!mounted) return;
    final meta = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _NewProjectDialog(suggestedName: _suggestName(pickedPath.split('/').last)),
    );
    if (meta == null) return;
    await _doUpload(bytes, meta['name'] as String, meta['description'] as String? ?? '',
        meta['private'] as bool? ?? true,
        withWorkflow: meta['workflow'] as bool? ?? true);
  }

  String _suggestName(String fileName) {
    var base = fileName.replaceAll(RegExp(r'\.zip$', caseSensitive: false), '');
    base = base.toLowerCase().replaceAll(RegExp(r'[^a-z0-9._-]+'), '-');
    base = base.replaceAll(RegExp(r'^[-.]+|[-.]+$'), '');
    if (base.isEmpty) base = 'my-app';
    return base.length > 60 ? base.substring(0, 60) : base;
  }

  Future<void> _doUpload(Uint8List bytes, String name, String description, bool private,
      {bool withWorkflow = true}) async {
    final progress = ValueNotifier<double>(0);
    final status = ValueNotifier<String>('بجهّز الملفات...');
    if (!mounted) return;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ProgressDialog(progress: progress, status: status),
    );
    try {
      final api = app.api!;
      Archive archive;
      try {
        archive = ZipDecoder().decodeBytes(bytes);
      } catch (_) {
        throw 'الملف مش ZIP صالح.';
      }
      final files = archive.files
          .where((f) => f.isFile && !f.name.startsWith('__MACOSX'))
          .where((f) => !f.name.split('/').contains('.git'))
          .toList();
      if (files.isEmpty) throw 'الملف المضغوط مفيهوش ملفات.';
      if (files.length > 400) throw 'عدد الملفات أكبر من 400.';
      status.value = 'بصّنع المشروع على جيت هاب...';
      final hasWorkflow = files.any((f) => f.name.startsWith('.github/workflows/'));
      final repo = await api.createRepo(name, description: description, private: private);
      if (withWorkflow && !hasWorkflow) {
        await api.putFile(repo, kStarterWorkflowPath,
            Uint8List.fromList(kStarterWorkflow.codeUnits),
            message: 'إضافة ملف بناء أندرويد');
      }
      var done = 0;
      for (final f in files) {
        final data = f.content as List<int>;
        if (data.length > 8 * 1024 * 1024) {
          done++;
          continue;
        }
        status.value = 'برفع ${f.name}';
        await api.putFile(repo, f.name, Uint8List.fromList(data),
            message: 'رفع المشروع من تطبيق Build App');
        done++;
        progress.value = done / files.length;
      }
      if (mounted) Navigator.of(context).pop();
      await _load();
      if (!mounted) return;
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => ProjectScreen(repo: repo)));
      await openNewRun(context, repo, (_) => true);
    } catch (e) {
      if (mounted) {
        Navigator.of(context).pop();
        showError(context, e);
      }
    }
  }

  void _openMenu() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.add_box_outlined),
              title: const Text('مشروع جديد فاضي'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _createProject();
              },
            ),
            ListTile(
              leading: const Icon(Icons.folder_zip_outlined),
              title: const Text('رفع مشروع من ملف ZIP'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _uploadZip();
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openAccountMenu() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: Text(app.login ?? 'حسابي'),
              subtitle: const Text('حساب جيت هاب المتوصل'),
            ),
            ListTile(
              leading: const Icon(Icons.key_outlined),
              title: const Text('تغيير التوكن'),
              subtitle: const Text('استبدل توكن جيت هاب المحفوظ'),
              onTap: () async {
                Navigator.of(sheetContext).pop();
                final controller = TextEditingController();
                final value = await showDialog<String>(
                  context: context,
                  builder: (dctx) => AlertDialog(
                    title: const Text('تغيير التوكن'),
                    content: TextField(
                      controller: controller,
                      textDirection: TextDirection.ltr,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'توكن جيت هاب الجديد',
                        hintText: 'github_pat_...',
                      ),
                    ),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(dctx),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(dctx, controller.text.trim()),
                          child: const Text('حفظ')),
                    ],
                  ),
                );
                if (value == null || value.isEmpty) return;
                try {
                  await app.useToken(value);
                  if (context.mounted) showInfo(context, 'اتحفظ التوكن الجديد');
                } catch (e) {
                  if (context.mounted) showError(context, e);
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('عن التطبيق'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const AboutScreen()));
              },
            ),
            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('تسجيل الخروج'),
              onTap: () async {
                Navigator.of(sheetContext).pop();
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (_) => AlertDialog(
                    title: const Text('تسجيل الخروج'),
                    content: const Text('هتحتاج تدخل التوكن تاني عشان تكمل.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('خروج')),
                    ],
                  ),
                );
                if (ok == true) await app.signOut();
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: const Text('Build App', style: TextStyle(fontWeight: FontWeight.w800)),
        leading: IconButton(
          icon: CircleAvatar(
            radius: 14,
            backgroundColor: theme.colorScheme.primaryContainer,
            backgroundImage:
                (app.avatar != null && app.avatar!.isNotEmpty) ? NetworkImage(app.avatar!) : null,
            child: (app.avatar == null || app.avatar!.isEmpty)
                ? const Icon(Icons.person, size: 16)
                : null,
          ),
          onPressed: _openAccountMenu,
        ),
        actions: [
          IconButton(
            tooltip: 'مساعد Gemini',
            icon: const Icon(Icons.auto_awesome),
            onPressed: () async {
              await Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const GeminiScreen()));
              if (mounted) _load();
            },
          ),

          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _load,
            tooltip: 'تحديث',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openMenu,
        icon: const Icon(Icons.add),
        label: const Text('مشروع جديد'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'تصفية المشاريع',
                prefixIcon: Icon(Icons.search),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                _scopeChip('all', 'الكل'),
                const SizedBox(width: 8),
                _scopeChip('private', 'خاصة'),
                const SizedBox(width: 8),
                _scopeChip('public', 'عامة'),
                const Spacer(),
                Text('${_filtered.length}',
                    style: Theme.of(context).textTheme.labelMedium),
                PopupMenuButton<String>(
                  tooltip: 'فرز',
                  icon: const Icon(Icons.sort),
                  onSelected: (v) => v == 'name' || v == 'date'
                      ? _setView(sort: v)
                      : _setView(ascending: v == 'asc'),
                  itemBuilder: (_) => [
                    CheckedPopupMenuItem(
                        value: 'name', checked: _sort == 'name', child: const Text('بالاسم')),
                    CheckedPopupMenuItem(
                        value: 'date', checked: _sort == 'date', child: const Text('بالتاريخ')),
                    const PopupMenuDivider(),
                    CheckedPopupMenuItem(
                        value: 'asc', checked: _ascending, child: const Text('تصاعدي')),
                    CheckedPopupMenuItem(
                        value: 'desc', checked: !_ascending, child: const Text('تنازلي')),
                  ],
                ),
                IconButton(
                  tooltip: _grid ? 'عرض قائمة' : 'عرض شبكة',
                  icon: Icon(_grid ? Icons.view_list : Icons.grid_view),
                  onPressed: () => _setView(grid: !_grid),
                ),
              ],
            ),
          ),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('كل المشاريع')),
              ButtonSegment(value: true, label: Text('من البرنامج')),
            ],
            selected: {_appOnly},
            onSelectionChanged: (v) {
              setState(() => _appOnly = v.first);
              Store.writePref('appOnly', _appOnly ? '1' : '0');
            },
          ),
          const SizedBox(height: 8),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _scopeChip(String value, String label) {
    final selected = _scope == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _scope = value),
      labelStyle: TextStyle(
        fontFamily: 'Tajawal',
        fontWeight: FontWeight.w700,
        color: selected ? Theme.of(context).colorScheme.onPrimary : null,
      ),
      selectedColor: Theme.of(context).colorScheme.primary,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _tile(Repo r) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => ProjectScreen(repo: r))),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Column(
            children: [
              CircleAvatar(
                backgroundColor: scheme.primaryContainer,
                child: Text(r.name.isEmpty ? '#' : r.name.characters.first.toUpperCase()),
              ),
              const SizedBox(height: 4),
              Expanded(
                child: Text(r.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
              ),
              Icon(r.private ? Icons.lock_outline : Icons.public, size: 12, color: scheme.primary),
              SizedBox(height: 40, child: RepoMenu(repo: r, onChanged: _load)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading && _repos.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 56),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: _load, child: const Text('حاول تاني')),
            ],
          ),
        ),
      );
    }
    if (_repos.isEmpty) {
      return const EmptyState(
        icon: Icons.folder_open,
        title: 'مفيش مشاريع لسه',
        subtitle: 'اضغط "مشروع جديد" واصنع أول مشروع، أو ارفع مشروعك كملف ZIP.',
      );
    }
    final list = _filtered;
    if (list.isEmpty) {
      return const EmptyState(icon: Icons.search_off, title: 'مفيش مشاريع بالاختيار ده');
    }
    if (_grid) {
      return RefreshIndicator(
        onRefresh: _load,
        child: GridView.builder(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 96),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4, mainAxisExtent: 148, mainAxisSpacing: 4, crossAxisSpacing: 4),
          itemCount: list.length,
          itemBuilder: (context, i) => _tile(list[i]),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, i) {
          final r = list[i];
          final scheme = Theme.of(context).colorScheme;
          return Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () async {
                await Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => ProjectScreen(repo: r)));
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        r.name.isEmpty ? '#' : r.name.characters.first.toUpperCase(),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(r.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800, fontSize: 15)),
                              ),
                              const SizedBox(width: 6),
                              Icon(r.private ? Icons.lock_outline : Icons.public,
                                  size: 13, color: scheme.primary),
                            ],
                          ),
                          if (r.description.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(r.description,
                                maxLines: 1,
                                textAlign: TextAlign.right,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall),
                          ],
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              if (r.language.isNotEmpty) ...[
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                      color: scheme.primary, shape: BoxShape.circle),
                                ),
                                const SizedBox(width: 5),
                                Text(r.language,
                                    style: Theme.of(context).textTheme.labelSmall),
                                const SizedBox(width: 10),
                              ],
                              Text('آخر تحديث ${timeAgo(r.updatedAt)}',
                                  style: Theme.of(context).textTheme.labelSmall),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    RepoMenu(repo: r, onChanged: _load),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _NewProjectDialog extends StatefulWidget {
  const _NewProjectDialog({this.suggestedName});
  final String? suggestedName;

  @override
  State<_NewProjectDialog> createState() => _NewProjectDialogState();
}

class _NewProjectDialogState extends State<_NewProjectDialog> {
  late final TextEditingController _name =
      TextEditingController(text: widget.suggestedName ?? '');
  final _description = TextEditingController();
  bool _private = true;
  bool _workflow = true;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'اكتب اسم المشروع.');
      return;
    }
    if (!RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(name)) {
      setState(() => _error = 'الاسم بحروف إنجليزي وأرقام و - _ . بس، من غير مسافات.');
      return;
    }
    Navigator.pop(context, {
      'name': name,
      'description': _description.text.trim(),
      'private': _private,
      'workflow': _workflow,
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('مشروع جديد'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(labelText: 'اسم المشروع (إنجليزي)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _description,
            decoration: const InputDecoration(labelText: 'وصف قصير (اختياري)'),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _private,
            onChanged: (v) => setState(() => _private = v),
            title: const Text('مشروع خاص'),
            subtitle: const Text('محدش يشوفه غيرك'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _workflow,
            onChanged: (v) => setState(() => _workflow = v),
            title: const Text('إضافة ملف بناء أندرويد'),
            subtitle: const Text('ملف جاهز (Flutter) عشان زرار ابدأ بناء يشتغل'),
          ),
          if (_error != null)
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(onPressed: _submit, child: const Text('إنشاء')),
      ],
    );
  }
}

class _ProgressDialog extends StatelessWidget {
  const _ProgressDialog({required this.progress, required this.status});
  final ValueNotifier<double> progress;
  final ValueNotifier<String> status;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('برفع المشروع'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ValueListenableBuilder<double>(
            valueListenable: progress,
            builder: (_, v, __) => LinearProgressIndicator(value: v),
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder<String>(
            valueListenable: status,
            builder: (_, v, __) => Text(v,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }
}
