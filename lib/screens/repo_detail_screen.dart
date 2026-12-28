import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/github_models.dart';
import '../providers/app_provider.dart';
import '../theme.dart';

class RepoDetailScreen extends StatefulWidget {
  final GitHubRepo repo;
  const RepoDetailScreen({super.key, required this.repo});

  @override
  State<RepoDetailScreen> createState() => _RepoDetailScreenState();
}

class _RepoDetailScreenState extends State<RepoDetailScreen> {
  late GitHubRepo _repo;
  int _tabIndex = 0;
  List<WorkflowRun> _runs = [];
  WorkflowRun? _selectedRun;
  bool _loadingRuns = true;
  bool _actionBusy = false;

  String _currentPath = '';
  List<RepoContentItem> _items = [];
  bool _loadingFiles = true;
  final _fileSearchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _repo = widget.repo;
    _loadRuns();
    _loadFiles();
  }

  Future<void> _loadRuns() async {
    setState(() => _loadingRuns = true);
    try {
      final p = context.read<AppProvider>();
      final runs = await p.service!.getWorkflowRuns(
        owner: p.user!.login,
        repo: _repo.name,
      );
      setState(() {
        _runs = runs;
        if (runs.isNotEmpty) {
          _selectedRun = runs.first;
        }
      });
    } catch (_) {} finally {
      if (mounted) setState(() => _loadingRuns = false);
    }
  }

  Future<void> _loadFiles([String? path]) async {
    if (path != null) _currentPath = path;
    setState(() => _loadingFiles = true);
    try {
      final p = context.read<AppProvider>();
      final items = await p.service!.getRepoContents(
        owner: p.user!.login,
        repo: _repo.name,
        path: _currentPath,
      );
      setState(() => _items = items);
    } catch (_) {} finally {
      if (mounted) setState(() => _loadingFiles = false);
    }
  }

  void _snack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: error ? AppColors.danger : AppColors.success,
        content: Text(msg),
      ),
    );
  }

  Future<void> _renameCurrentRepo() async {
    final p = context.read<AppProvider>();
    final isAr = p.isArabic;
    final ctrl = TextEditingController(text: _repo.name);

    final newName = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(isAr ? 'إعادة تسمية المشروع' : 'Rename Repository'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            hintText: isAr ? 'الاسم الجديد بالإنجليزية' : 'New repository name',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(isAr ? 'إلغاء' : 'Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, ctrl.text.trim()),
            child: Text(isAr ? 'حفظ' : 'Save'),
          ),
        ],
      ),
    );

    if (newName == null || newName.isEmpty || newName == _repo.name) return;

    try {
      final oldName = _repo.name;
      final updated = await p.service!.renameRepo(
        owner: p.user!.login,
        oldName: oldName,
        newName: newName,
      );
      await p.renameUploadedRepo(oldName, newName);
      if (mounted) {
        setState(() => _repo = updated);
        _snack(isAr ? 'تمت إعادة التسمية إلى $newName ✅' : 'Renamed to $newName ✅');
      }
    } catch (e) {
      if (mounted) {
        _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
      }
    }
  }

  Future<void> _deleteCurrentRepo() async {
    final p = context.read<AppProvider>();
    final isAr = p.isArabic;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(isAr ? 'حذف المشروع نهائياً؟' : 'Delete Repository?'),
        content: Text(
          isAr
              ? 'هل أنت متأكد من حذف مستودع "${_repo.name}" من حسابك على GitHub؟ لا يمكن التراجع عن هذه الخطوة.'
              : 'Are you sure you want to permanently delete "${_repo.name}" from GitHub? This cannot be undone.',
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(isAr ? 'إلغاء' : 'Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(context, true),
            child: Text(isAr ? 'حذف نهائي' : 'Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await p.service!.deleteRepo(
        owner: p.user!.login,
        repo: _repo.name,
      );
      await p.removeUploadedRepo(_repo.name);
      if (mounted) {
        _snack(isAr ? 'تم حذف ${_repo.name} بنجاح' : 'Deleted ${_repo.name}');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
      }
    }
  }

  Future<void> _downloadAndInstall() async {
    if (_selectedRun == null) return;
    setState(() => _actionBusy = true);
    try {
      final p = context.read<AppProvider>();
      final apk = await p.service!.downloadApkFromRun(
        owner: p.user!.login,
        repo: _repo.name,
        runId: _selectedRun!.id,
      );
      await OpenFilex.open(apk.path);
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _actionBusy = false);
    }
  }

  Future<void> _downloadOnlyRun(WorkflowRun run) async {
    final p = context.read<AppProvider>();
    final isAr = p.isArabic;
    setState(() => _actionBusy = true);
    try {
      final apk = await p.service!.downloadApkFromRun(
        owner: p.user!.login,
        repo: _repo.name,
        runId: run.id,
        saveToDownloads: true,
      );
      if (mounted) {
        _snack(isAr ? 'تم الحفظ في: ${apk.path}' : 'Saved to: ${apk.path}');
      }
    } catch (e) {
      if (mounted) {
        _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
      }
    } finally {
      if (mounted) setState(() => _actionBusy = false);
    }
  }

  Future<void> _showAddMenu() async {
    final isAr = context.read<AppProvider>().isArabic;
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                isAr ? 'إضافة إلى المسار الحالي' : 'Add to current path',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.note_add_outlined, color: AppColors.primaryLight),
              title: Text(isAr ? 'ملف جديد' : 'New File'),
              onTap: () {
                Navigator.pop(context);
                _createNewItem(isFolder: false);
              },
            ),
            ListTile(
              leading: const Icon(Icons.create_new_folder_outlined, color: AppColors.primaryLight),
              title: Text(isAr ? 'مجلد جديد' : 'New Folder'),
              onTap: () {
                Navigator.pop(context);
                _createNewItem(isFolder: true);
              },
            ),
            ListTile(
              leading: const Icon(Icons.upload_file_outlined, color: AppColors.primaryLight),
              title: Text(isAr ? 'رفع ملف من الهاتف' : 'Upload File'),
              onTap: () {
                Navigator.pop(context);
                _uploadSingleFile();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _createNewItem({required bool isFolder}) async {
    final isAr = context.read<AppProvider>().isArabic;
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(isFolder ? (isAr ? 'مجلد جديد' : 'New Folder') : (isAr ? 'ملف جديد' : 'New File')),
        content: TextField(controller: ctrl, decoration: InputDecoration(hintText: isAr ? 'الاسم' : 'Name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(isAr ? 'إلغاء' : 'Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(context, ctrl.text.trim()), child: Text(isAr ? 'إنشاء' : 'Create')),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    try {
      final p = context.read<AppProvider>();
      final target = isFolder ? '$name/.gitkeep' : name;
      final fullPath = _currentPath.isEmpty ? target : '$_currentPath/$target';
      await p.service!.uploadOrUpdateFile(
        owner: p.user!.login,
        repo: _repo.name,
        path: fullPath,
        bytes: utf8.encode(''),
        message: 'Create $name via make apk',
        branch: _repo.defaultBranch,
      );
      _loadFiles();
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _uploadSingleFile() async {
    final res = await FilePicker.platform.pickFiles();
    if (res == null || res.files.single.path == null) return;
    final file = File(res.files.single.path!);
    final name = res.files.single.name;
    final fullPath = _currentPath.isEmpty ? name : '$_currentPath/$name';
    try {
      final p = context.read<AppProvider>();
      await p.service!.uploadOrUpdateFile(
        owner: p.user!.login,
        repo: _repo.name,
        path: fullPath,
        bytes: await file.readAsBytes(),
        message: 'Upload $name via make apk',
        branch: _repo.defaultBranch,
      );
      _loadFiles();
      _snack('تم رفع $name');
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _uploadZipHere() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['zip']);
    if (res == null || res.files.single.path == null) return;
    try {
      final p = context.read<AppProvider>();
      await p.service!.uploadZipToRepo(
        owner: p.user!.login,
        repo: _repo.name,
        zipFile: File(res.files.single.path!),
        branch: _repo.defaultBranch,
        targetPrefix: _currentPath,
      );
      _loadFiles();
      _snack('تم رفع ملف ZIP');
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAr = context.watch<AppProvider>().isArabic;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          Navigator.pop(context, _repo.name != widget.repo.name);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_repo.name),
          actions: [
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert),
              color: AppColors.surface,
              onSelected: (action) {
                if (action == 'rename') {
                  _renameCurrentRepo();
                } else if (action == 'delete') {
                  _deleteCurrentRepo();
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'rename',
                  child: Row(
                    children: [
                      const Icon(Icons.edit_outlined, size: 18, color: AppColors.primaryLight),
                      const SizedBox(width: 8),
                      Text(isAr ? 'إعادة تسمية' : 'Rename'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: Row(
                    children: [
                      const Icon(Icons.delete_outline, size: 18, color: AppColors.danger),
                      const SizedBox(width: 8),
                      Text(
                        isAr ? 'حذف المشروع' : 'Delete Project',
                        style: const TextStyle(color: AppColors.danger),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: _TabPill(
                      label: isAr ? 'البناء' : 'Build',
                      selected: _tabIndex == 0,
                      onTap: () => setState(() => _tabIndex = 0),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _TabPill(
                      label: isAr ? 'الملفات' : 'Files',
                      selected: _tabIndex == 1,
                      onTap: () => setState(() => _tabIndex = 1),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _tabIndex == 0 ? _buildTabView(isAr) : _filesTabView(isAr),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabView(bool isAr) {
    final p = context.read<AppProvider>();
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _loadRuns,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _selectedRun != null ? timeAgoArabic(_selectedRun!.createdAt, isAr) : '--',
                        style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                      ),
                      Row(
                        children: [
                          Text(
                            _selectedRun == null
                                ? (isAr ? 'لا توجد تشغيلات' : 'No runs')
                                : _selectedRun!.isSuccess
                                    ? (isAr ? 'نجح' : 'Success')
                                    : _selectedRun!.isRunning
                                        ? (isAr ? 'قيد البناء' : 'Running')
                                        : (isAr ? 'فشل' : 'Failed'),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: _selectedRun?.isSuccess == true
                                  ? AppColors.success
                                  : _selectedRun?.isRunning == true
                                      ? AppColors.warning
                                      : AppColors.danger,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            _selectedRun?.isSuccess == true ? Icons.check_circle : Icons.info_outline,
                            color: _selectedRun?.isSuccess == true ? AppColors.success : AppColors.warning,
                            size: 18,
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      icon: _actionBusy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.download_for_offline_outlined),
                      label: Text(isAr ? 'تنزيل وتثبيت التطبيق' : 'Download & Install APK'),
                      onPressed: (_selectedRun?.isSuccess == true && !_actionBusy) ? _downloadAndInstall : null,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.file_download_outlined, color: AppColors.primaryLight),
                      label: Text(isAr ? 'تنزيل APK فقط (بدون تثبيت)' : 'Download APK Only'),
                      onPressed: (_selectedRun?.isSuccess == true && !_actionBusy)
                          ? () => _downloadOnlyRun(_selectedRun!)
                          : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(isAr ? 'الإجراءات' : 'Actions', style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.play_arrow, color: AppColors.primaryLight),
                          label: Text(isAr ? 'ابدأ بناء' : 'Start Build'),
                          onPressed: () async {
                            try {
                              await p.service!.triggerWorkflow(
                                owner: p.user!.login,
                                repo: _repo.name,
                                branch: _repo.defaultBranch,
                              );
                              _snack(isAr ? 'تم بدء البناء' : 'Build started');
                              _loadRuns();
                            } catch (e) {
                              _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.refresh, color: AppColors.primaryLight),
                          label: Text(isAr ? 'إعادة التشغيل' : 'Re-run'),
                          onPressed: _selectedRun == null
                              ? null
                              : () async {
                                  try {
                                    await p.service!.rerunWorkflow(
                                      owner: p.user!.login,
                                      repo: _repo.name,
                                      runId: _selectedRun!.id,
                                    );
                                    _snack(isAr ? 'تمت إعادة التشغيل' : 'Re-run triggered');
                                    _loadRuns();
                                  } catch (e) {
                                    _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
                                  }
                                },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.danger),
                      foregroundColor: AppColors.danger,
                    ),
                    icon: const Icon(Icons.delete_outline),
                    label: Text(isAr ? 'حذف التشغيلة' : 'Delete Run'),
                    onPressed: _selectedRun == null
                        ? null
                        : () async {
                            try {
                              await p.service!.deleteWorkflowRun(
                                owner: p.user!.login,
                                repo: _repo.name,
                                runId: _selectedRun!.id,
                              );
                              _snack(isAr ? 'تم الحذف' : 'Deleted');
                              _loadRuns();
                            } catch (e) {
                              _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
                            }
                          },
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.open_in_new),
                    label: Text(isAr ? 'فتح في GitHub' : 'Open in GitHub'),
                    onPressed: () => launchUrl(
                      Uri.parse(_repo.htmlUrl),
                      mode: LaunchMode.externalApplication,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(isAr ? 'سجل التشغيلات' : 'Workflow History', style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  if (_loadingRuns)
                    const Center(child: CircularProgressIndicator(color: AppColors.primary))
                  else
                    ..._runs.map((run) {
                      final isSelected = _selectedRun?.id == run.id;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        decoration: BoxDecoration(
                          color: isSelected ? AppColors.primary.withOpacity(0.14) : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: ListTile(
                          dense: true,
                          leading: Icon(
                            run.isSuccess ? Icons.check_circle : Icons.error_outline,
                            color: run.isSuccess ? AppColors.success : AppColors.danger,
                            size: 18,
                          ),
                          title: Text('${run.isSuccess ? (isAr ? "نجح" : "Success") : (isAr ? "فشل" : "Failed")} • ${run.shortSha}'),
                          subtitle: Text(timeAgoArabic(run.createdAt, isAr), style: const TextStyle(fontSize: 11)),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (run.isSuccess)
                                IconButton(
                                  icon: const Icon(Icons.download_outlined, color: AppColors.primaryLight, size: 20),
                                  tooltip: isAr ? 'تنزيل فقط' : 'Download only',
                                  onPressed: _actionBusy ? null : () => _downloadOnlyRun(run),
                                ),
                              if (isSelected)
                                const Icon(Icons.check_circle, color: AppColors.primary, size: 18),
                            ],
                          ),
                          onTap: () => setState(() => _selectedRun = run),
                        ),
                      );
                    }),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filesTabView(bool isAr) {
    final q = _fileSearchController.text.trim().toLowerCase();
    final filtered = _items.where((i) => i.name.toLowerCase().contains(q)).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.add, color: AppColors.primaryLight),
                  label: Text(isAr ? 'إضافة' : 'Add'),
                  onPressed: _showAddMenu,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.folder_zip_outlined),
                  label: Text(isAr ? 'رفع ZIP' : 'Upload ZIP'),
                  onPressed: _uploadZipHere,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: TextField(
            controller: _fileSearchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: isAr ? 'ابحث عن ملف أو مجلد...' : 'Search file or folder...',
              prefixIcon: const Icon(Icons.search, color: AppColors.textSecondary),
            ),
          ),
        ),
        if (_currentPath.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Row(
              children: [
                TextButton.icon(
                  icon: const Icon(Icons.arrow_back, size: 16, color: AppColors.primaryLight),
                  label: Text('/$_currentPath', style: const TextStyle(color: AppColors.primaryLight)),
                  onPressed: () {
                    final parts = _currentPath.split('/');
                    parts.removeLast();
                    _loadFiles(parts.join('/'));
                  },
                ),
              ],
            ),
          ),
        Expanded(
          child: _loadingFiles
              ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
              : ListView.separated(
                  padding: const EdgeInsets.all(14),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (_, i) {
                    final item = filtered[i];
                    return Card(
                      child: ListTile(
                        leading: Icon(
                          item.isDir ? Icons.folder : Icons.insert_drive_file_outlined,
                          color: item.isDir ? const Color(0xFFF59E0B) : AppColors.primaryLight,
                        ),
                        title: Text(item.name),
                        subtitle: Text(
                          item.isDir ? (isAr ? 'مجلد' : 'Folder') : '${item.size} bytes',
                          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                        ),
                        trailing: item.isDir ? const Icon(Icons.chevron_right) : null,
                        onTap: item.isDir ? () => _loadFiles(item.path) : null,
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _TabPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TabPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? AppColors.primary : AppColors.border),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : AppColors.textSecondary,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
