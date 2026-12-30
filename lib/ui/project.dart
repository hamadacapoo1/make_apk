import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../github.dart';
import '../util.dart';
import 'editor.dart';
import 'run.dart';
import 'update.dart';

class ProjectScreen extends StatefulWidget {
  const ProjectScreen({super.key, required this.repo});
  final Repo repo;

  @override
  State<ProjectScreen> createState() => _ProjectScreenState();
}

class _ProjectScreenState extends State<ProjectScreen> with SingleTickerProviderStateMixin {
  int _revision = 0;
  late final TabController _tabs = TabController(length: 2, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.repo.name,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            const SizedBox(height: 2),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.call_split_rounded, size: 12, color: theme.colorScheme.outline),
                const SizedBox(width: 4),
                Text(
                  widget.repo.defaultBranch,
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: theme.colorScheme.outline, fontFamily: 'Tajawal'),
                ),
                const SizedBox(width: 8),
                Icon(widget.repo.private ? Icons.lock_outline : Icons.public,
                    size: 12, color: theme.colorScheme.outline),
              ],
            ),
          ],
        ),
        bottom: TabBar(
          controller: _tabs,
          indicatorSize: TabBarIndicatorSize.tab,
          tabs: const [
            Tab(icon: Icon(Icons.folder_outlined), text: 'الملفات'),
            Tab(icon: Icon(Icons.play_circle_outline), text: 'البناء'),
          ],
        ),
      ),
      body: Column(
        children: [
          UpdateCard(repo: widget.repo, onDone: () => setState(() => _revision++)),
          Expanded(
            child: TabBarView(
              key: ValueKey(_revision),
              controller: _tabs,
              children: [
                _FilesTab(repo: widget.repo),
                _BuildsTab(repo: widget.repo),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FilesTab extends StatefulWidget {
  const _FilesTab({required this.repo});
  final Repo repo;

  @override
  State<_FilesTab> createState() => _FilesTabState();
}

class _FilesTabState extends State<_FilesTab> {
  List<TreeEntry> _entries = [];
  bool _loading = true;
  bool _truncated = false;
  String? _error;
  String _path = '';
  String _query = '';
  bool _searching = false;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _entries.isEmpty;
      _error = null;
    });
    try {
      final api = app.api!;
      final entries = await api.tree(widget.repo);
      if (!mounted) return;
      setState(() {
        _entries = entries;
        _truncated = api.lastTreeTruncated;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('GhException: ', ''));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Entries of the folder currently open.
  List<TreeEntry> get _current {
    final prefix = _path.isEmpty ? '' : '$_path/';
    final items = <String, TreeEntry>{};
    for (final e in _entries) {
      if (!e.path.startsWith(prefix)) continue;
      final rest = e.path.substring(prefix.length);
      if (rest.isEmpty) continue;
      final slash = rest.indexOf('/');
      if (slash == -1) {
        if (e.type == 'tree') {
          items.putIfAbsent('$rest/', () => TreeEntry('$prefix$rest', 'tree', 0));
        } else {
          items[rest] = TreeEntry(e.path, e.type, e.size);
        }
      } else {
        final dir = rest.substring(0, slash);
        items.putIfAbsent('$dir/', () => TreeEntry('$prefix$dir', 'tree', 0));
      }
    }
    final list = items.values.toList()
      ..sort((a, b) {
        final at = a.type == 'tree' ? 0 : 1;
        final bt = b.type == 'tree' ? 0 : 1;
        if (at != bt) return at - bt;
        return a.path.toLowerCase().compareTo(b.path.toLowerCase());
      });
    return list;
  }

  /// Matches across the whole repo when the search field has text.
  List<TreeEntry> get _searchResults {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return _entries
        .where((e) => e.type != 'tree' && e.path.toLowerCase().contains(q))
        .take(120)
        .toList()
      ..sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
  }

  String _join(String name) => _path.isEmpty ? name : '$_path/$name';

  Future<String?> _askName({
    required String title,
    required String label,
    required String hint,
    String initial = '',
  }) async {
    final controller = TextEditingController(text: initial);
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          textDirection: TextDirection.ltr,
          autofocus: true,
          decoration: InputDecoration(labelText: label, hintText: hint),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: const Text('إنشاء')),
        ],
      ),
    );
    return (value == null || value.isEmpty) ? null : value;
  }

  Future<void> _newFile() async {
    final name = await _askName(
      title: 'ملف جديد',
      label: 'اسم الملف',
      hint: _path.isEmpty ? 'main.dart' : 'ملف.dart',
    );
    if (name == null) return;
    final full = _join(name);
    try {
      await app.api!.putFile(widget.repo, full, Uint8List(0),
          message: 'إضافة ملف $full');
      await _load();
      if (!mounted) return;
      showInfo(context, 'تم إنشاء الملف $full');
      await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => EditorScreen(repo: widget.repo, path: full)));
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _newFolder() async {
    final name = await _askName(
      title: 'مجلد جديد',
      label: 'اسم المجلد',
      hint: _path.isEmpty ? 'lib' : 'مجلد',
    );
    if (name == null) return;
    final full = _join(name);
    try {
      await app.api!.createFolder(widget.repo, full);
      await _load();
      if (mounted) showInfo(context, 'تم إنشاء المجلد $full');
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  List<TreeEntry> _filesUnder(String dir) {
    final prefix = dir.endsWith('/') ? dir : '$dir/';
    return _entries.where((e) => e.type != 'tree' && e.path.startsWith(prefix)).toList();
  }

  Future<bool> _confirm(String title, String body) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('تأكيد')),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _deleteEntry(TreeEntry entry) async {
    final api = app.api!;
    if (entry.type == 'tree') {
      final files = _filesUnder(entry.path);
      if (files.isEmpty) {
        if (mounted) showInfo(context, 'المجلد فاضي، مفيش ملفات تتحذف.');
        return;
      }
      if (files.length > 40) {
        if (mounted) showInfo(context, 'المجلد فيه ${files.length} ملف، امسحهم من الموقع.');
        return;
      }
      if (!await _confirm('حذف المجلد', 'هيتم حذف ${entry.path} وكل الملفات اللي جواه (${files.length}).')) {
        return;
      }
      setState(() => _loading = true);
      try {
        for (final f in files) {
          final file = await api.file(widget.repo, f.path);
          await api.deleteFile(widget.repo, f.path, file.sha, message: 'حذف ${f.path}');
        }
        await _load();
        if (mounted) showInfo(context, 'اتحذف المجلد');
      } catch (e) {
        if (mounted) showError(context, e);
      } finally {
        if (mounted) setState(() => _loading = false);
      }
      return;
    }
    if (!await _confirm('حذف الملف', 'متأكد إنك عايز تحذف ${entry.path}؟')) return;
    try {
      final file = await api.file(widget.repo, entry.path);
      await api.deleteFile(widget.repo, entry.path, file.sha, message: 'حذف ${entry.path}');
      await _load();
      if (mounted) showInfo(context, 'اتحذف');
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _renameEntry(TreeEntry entry) async {
    final api = app.api!;
    final isDir = entry.type == 'tree';
    final files = isDir ? _filesUnder(entry.path) : <TreeEntry>[];
    if (isDir && files.length > 40) {
      if (mounted) showInfo(context, 'المجلد كبير (${files.length} ملف)، مش هينفع يتغير اسمه من هنا.');
      return;
    }
    final controller = TextEditingController(text: entry.name.replaceAll('/', ''));
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isDir ? 'إعادة تسمية المجلد' : 'إعادة تسمية الملف'),
        content: TextField(
          controller: controller,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(labelText: 'الاسم الجديد'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: const Text('تم')),
        ],
      ),
    );
    if (newName == null || newName.isEmpty || newName == entry.name) return;
    final parent = entry.path.contains('/')
        ? entry.path.substring(0, entry.path.lastIndexOf('/'))
        : '';
    final target = parent.isEmpty ? newName : '$parent/$newName';
    setState(() => _loading = true);
    try {
      if (isDir) {
        for (final f in files) {
          final rel = f.path.substring(entry.path.length);
          final file = await api.file(widget.repo, f.path);
          await api.putFile(widget.repo, '$target$rel', file.bytes,
              message: 'إعادة تسمية ${entry.path} إلى $target');
          await api.deleteFile(widget.repo, f.path, file.sha,
              message: 'إعادة تسمية ${entry.path}');
        }
      } else {
        final file = await api.file(widget.repo, entry.path);
        await api.putFile(widget.repo, target, file.bytes,
            message: 'إعادة تسمية ${entry.path} إلى $target');
        await api.deleteFile(widget.repo, entry.path, file.sha,
            message: 'إعادة تسمية ${entry.path}');
      }
      await _load();
      if (mounted) showInfo(context, 'تم تعديل الاسم بنجاح');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _entryMenu(TreeEntry entry) async {
    final isDir = entry.type == 'tree';
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(entry.path,
                  textDirection: TextDirection.ltr,
                  style: Theme.of(ctx).textTheme.bodySmall),
            ),
            if (!isDir)
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('فتح وتعديل'),
                onTap: () => Navigator.pop(ctx, 'open'),
              ),
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline),
              title: const Text('تعديل الاسم'),
              onTap: () => Navigator.pop(ctx, 'rename'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Color(0xFFC62828)),
              title: const Text('حذف', style: TextStyle(color: Color(0xFFC62828))),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (action == null) return;
    if (action == 'open') {
      await Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => EditorScreen(repo: widget.repo, path: entry.path)));
      _load();
    } else if (action == 'rename') {
      await _renameEntry(entry);
    } else {
      await _deleteEntry(entry);
    }
  }

  Future<void> _openFile(String path) async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => EditorScreen(repo: widget.repo, path: path)));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _entries.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.error_outline, size: 48),
            const SizedBox(height: 12),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: _load, child: const Text('حاول تاني')),
          ]),
        ),
      );
    }
    final items = _current;
    final crumbs = _path.isEmpty ? <String>[] : _path.split('/');
    final searching = _searching && _query.trim().isNotEmpty;
    return Column(
      children: [
        Container(
          color: Theme.of(context).colorScheme.surface,
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
          child: Row(
            children: [
              Expanded(
                child: _searching
                    ? TextField(
                        controller: _searchController,
                        autofocus: true,
                        decoration: const InputDecoration(
                          hintText: 'ابحث في ملفات المشروع',
                          prefixIcon: Icon(Icons.search, size: 20),
                          isDense: true,
                        ),
                        onChanged: (v) => setState(() => _query = v),
                      )
                    : SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            TextButton(
                              onPressed: () => setState(() => _path = ''),
                              child: Text(widget.repo.name,
                                  style: const TextStyle(fontWeight: FontWeight.w700)),
                            ),
                            for (var i = 0; i < crumbs.length; i++) ...[
                              const Icon(Icons.chevron_left, size: 16),
                              TextButton(
                                onPressed: () => setState(
                                    () => _path = crumbs.sublist(0, i + 1).join('/')),
                                child: Text(crumbs[i]),
                              ),
                            ],
                          ],
                        ),
                      ),
              ),
              if (_searching)
                IconButton(
                  tooltip: 'إغلاق البحث',
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() {
                    _searching = false;
                    _query = '';
                    _searchController.clear();
                  }),
                )
              else ...[
                IconButton(
                  tooltip: 'بحث',
                  icon: const Icon(Icons.search),
                  onPressed: () => setState(() => _searching = true),
                ),
                IconButton(
                  tooltip: 'مجلد جديد',
                  icon: const Icon(Icons.create_new_folder_outlined),
                  onPressed: _newFolder,
                ),
                IconButton(
                  tooltip: 'ملف جديد',
                  icon: const Icon(Icons.note_add_outlined),
                  onPressed: _newFile,
                ),
                IconButton(
                  tooltip: 'تحديث',
                  icon: const Icon(Icons.refresh),
                  onPressed: _load,
                ),
              ],
            ],
          ),
        ),
        const Divider(height: 1),
        if (_truncated && !searching)
          Container(
            width: double.infinity,
            color: const Color(0xFFFFF3E0),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: const Text(
              'المشروع كبير جدا؛ قد لا تظهر بعض الملفات العميقة في القائمة.',
              style: TextStyle(fontSize: 12, color: Color(0xFF8D6E63)),
            ),
          ),
        Expanded(
          child: searching ? _buildSearchList() : _buildFolderList(items),
        ),
      ],
    );
  }

  Widget _buildSearchList() {
    final results = _searchResults;
    if (results.isEmpty) {
      return const EmptyState(icon: Icons.search_off, title: 'مفيش ملفات مطابقة');
    }
    return ListView.separated(
      itemCount: results.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final e = results[i];
        return ListTile(
          dense: true,
          leading: Icon(_fileIcon(e.name), color: Theme.of(context).colorScheme.primary),
          title: Text(e.name, textDirection: TextDirection.ltr, textAlign: TextAlign.right),
          subtitle: Text(e.path, textDirection: TextDirection.ltr, maxLines: 1),
          onTap: () => _openFile(e.path),
          onLongPress: () => _entryMenu(e),
        );
      },
    );
  }

  Widget _buildFolderList(List<TreeEntry> items) {
    if (items.isEmpty) {
      return const EmptyState(
        icon: Icons.folder_off_outlined,
        title: 'لا توجد ملفات في هذا المسار',
        subtitle: 'اضغط أيقونة الملف أو المجلد الجديد عشان تضيف هنا.',
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        itemCount: items.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, i) {
          final e = items[i];
          final isDir = e.type == 'tree';
          return ListTile(
            dense: true,
            leading: Icon(
              isDir ? Icons.folder_rounded : _fileIcon(e.name),
              color: isDir ? const Color(0xFFF9A825) : Theme.of(context).colorScheme.primary,
            ),
            title: Text(
              isDir ? e.name.replaceAll('/', '') : e.name,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.right,
            ),
            subtitle: isDir ? null : Text(sizeLabel(e.size), textDirection: TextDirection.ltr),
            trailing: IconButton(
              icon: const Icon(Icons.more_vert, size: 20),
              onPressed: () => _entryMenu(e),
            ),
            onTap: () {
              if (isDir) {
                setState(() => _path = e.path);
              } else {
                _openFile(e.path);
              }
            },
            onLongPress: () => _entryMenu(e),
          );
        },
      ),
    );
  }

  IconData _fileIcon(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.dart')) return Icons.code;
    if (lower.endsWith('.yml') || lower.endsWith('.yaml')) return Icons.settings_suggest_outlined;
    if (lower.endsWith('.md')) return Icons.article_outlined;
    if (lower.endsWith('.png') || lower.endsWith('.jpg') || lower.endsWith('.jpeg') ||
        lower.endsWith('.webp') || lower.endsWith('.gif')) {
      return Icons.image_outlined;
    }
    if (lower.endsWith('.gradle') || lower.endsWith('.kts')) return Icons.build_outlined;
    if (lower.endsWith('.json')) return Icons.data_object;
    return Icons.insert_drive_file_outlined;
  }
}

class _BuildsTab extends StatefulWidget {
  const _BuildsTab({required this.repo});
  final Repo repo;

  @override
  State<_BuildsTab> createState() => _BuildsTabState();
}

class _BuildsTabState extends State<_BuildsTab> {
  List<Workflow> _workflows = [];
  List<GhRun> _runs = [];
  bool _loading = true;
  String? _error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _runs.isEmpty && _workflows.isEmpty;
      _error = null;
    });
    try {
      final api = app.api!;
      final results = await Future.wait([
        api.workflows(widget.repo),
        api.runs(widget.repo),
      ]);
      if (!mounted) return;
      setState(() {
        _workflows = results[0] as List<Workflow>;
        _runs = results[1] as List<GhRun>;
      });
      _timer?.cancel();
      if (_runs.any((r) => !r.done)) {
        _timer = Timer(const Duration(seconds: 8), _load);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('GhException: ', ''));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _runWorkflow(Workflow w) async {
    try {
      final before = await app.api!.runs(widget.repo);
      final last = before.fold<int>(0, (m, r) => r.id > m ? r.id : m);
      await app.api!.dispatch(widget.repo, w.id);
      if (mounted) showInfo(context, 'طلب التشغيل اتبعت، استنى ثواني وهيظهر في القائمة.');
      if (mounted) await openNewRun(context, widget.repo, (r) => r.id > last);
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading && _runs.isEmpty && _workflows.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _runs.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.error_outline, size: 48),
            const SizedBox(height: 12),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: _load, child: const Text('حاول تاني')),
          ]),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: [
          if (_workflows.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  const Icon(Icons.info_outline),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'المشروع مفيهوش ملف بناء (workflow). ضيف ملف في .github/workflows عشان تقدر تبني.',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ]),
              ),
            )
          else
            for (final w in _workflows)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(Icons.settings_suggest_outlined,
                              size: 20, color: theme.colorScheme.onPrimaryContainer),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(w.name,
                                  style: const TextStyle(fontWeight: FontWeight.w700)),
                              Text(w.path,
                                  textDirection: TextDirection.ltr,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall),
                            ],
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: () => _runWorkflow(w),
                          icon: const Icon(Icons.play_arrow, size: 18),
                          label: const Text('ابدأ بناء'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
            child: Text('سجل التشغيلات',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800, fontSize: 16)),
          ),
          if (_runs.isEmpty)
            const EmptyState(
                icon: Icons.history,
                title: 'لا توجد تشغيلات بعد',
                subtitle: 'اضغط "ابدأ بناء" عشان تبدأ أول بناء.')
          else
            for (final r in _runs)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                    title: Text('${r.name} #${r.runNumber}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${r.branch} • ${timeAgo(r.createdAt)}'),
                    leading: Icon(
                      r.status == 'in_progress'
                          ? Icons.sync
                          : (r.conclusion == 'success'
                              ? Icons.check_circle_outline
                              : Icons.error_outline),
                      color: statusColor(r.status, r.conclusion),
                    ),
                    trailing: StatusChip(status: r.status, conclusion: r.conclusion),
                    onTap: () async {
                      await Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => RunScreen(repo: widget.repo, runId: r.id)));
                      _load();
                    },
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
