import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/github_models.dart';
import '../providers/app_provider.dart';
import '../theme.dart';
import 'repo_detail_screen.dart';

class ProjectsScreen extends StatefulWidget {
  const ProjectsScreen({super.key});

  @override
  State<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends State<ProjectsScreen> {
  final _searchController = TextEditingController();
  List<GitHubRepo> _repos = [];
  bool _loading = true;
  String? _error;
  bool _onlyUploadedByApp = false;

  @override
  void initState() {
    super.initState();
    _loadRepos();
  }

  void _snack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: error ? AppColors.danger : AppColors.success,
        content: Text(msg),
      ),
    );
  }

  Future<void> _loadRepos() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await context.read<AppProvider>().service!.getUserRepos();
      setState(() => _repos = list);
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _renameRepoDialog(GitHubRepo repo) async {
    final p = context.read<AppProvider>();
    final isAr = p.isArabic;
    final ctrl = TextEditingController(text: repo.name);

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

    if (newName == null || newName.isEmpty || newName == repo.name) return;

    try {
      await p.service!.renameRepo(
        owner: p.user!.login,
        oldName: repo.name,
        newName: newName,
      );
      await p.renameUploadedRepo(repo.name, newName);
      if (mounted) {
        _snack(isAr ? 'تمت إعادة التسمية إلى $newName ✅' : 'Renamed to $newName ✅');
        _loadRepos();
      }
    } catch (e) {
      if (mounted) {
        _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
      }
    }
  }

  Future<void> _deleteRepoDialog(GitHubRepo repo) async {
    final p = context.read<AppProvider>();
    final isAr = p.isArabic;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(isAr ? 'حذف المشروع نهائياً؟' : 'Delete Repository?'),
        content: Text(
          isAr
              ? 'هل أنت متأكد من حذف مستودع "${repo.name}" من حسابك على GitHub؟ لا يمكن التراجع عن هذه الخطوة.'
              : 'Are you sure you want to permanently delete "${repo.name}" from GitHub? This cannot be undone.',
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
        repo: repo.name,
      );
      await p.removeUploadedRepo(repo.name);
      if (mounted) {
        _snack(isAr ? 'تم حذف ${repo.name} بنجاح' : 'Deleted ${repo.name}');
        _loadRepos();
      }
    } catch (e) {
      if (mounted) {
        _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final isAr = provider.isArabic;
    final query = _searchController.text.trim().toLowerCase();
    final filtered = _repos.where((r) {
      final matchesSearch = r.name.toLowerCase().contains(query);
      final matchesFilter = !_onlyUploadedByApp || provider.uploadedRepos.contains(r.name);
      return matchesSearch && matchesFilter;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(isAr ? 'مشاريعي' : 'My Projects'),
        actions: [
          PopupMenuButton<bool>(
            icon: const Icon(Icons.filter_list),
            color: AppColors.surface,
            onSelected: (val) => setState(() => _onlyUploadedByApp = val),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: false,
                child: Row(
                  children: [
                    Icon(
                      !_onlyUploadedByApp ? Icons.check_circle : Icons.circle_outlined,
                      color: !_onlyUploadedByApp ? AppColors.primary : AppColors.textSecondary,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(isAr ? 'كل المشاريع' : 'All Projects'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: true,
                child: Row(
                  children: [
                    Icon(
                      _onlyUploadedByApp ? Icons.check_circle : Icons.circle_outlined,
                      color: _onlyUploadedByApp ? AppColors.primary : AppColors.textSecondary,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(isAr ? 'المرفوعة عبر التطبيق فقط' : 'Uploaded via app only'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _loadRepos,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              TextField(
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: isAr ? 'ابحث باسم المشروع...' : 'Search by project name...',
                  prefixIcon: const Icon(Icons.search, color: AppColors.textSecondary),
                ),
              ),
              const SizedBox(height: 12),
              if (_loading)
                const Expanded(
                  child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
                )
              else if (_error != null)
                Expanded(
                  child: Center(
                    child: Text(_error!, style: const TextStyle(color: AppColors.danger)),
                  ),
                )
              else
                Expanded(
                  child: ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final repo = filtered[i];
                      return Card(
                        child: ListTile(
                          leading: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: AppColors.primary.withOpacity(0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              repo.isPrivate ? Icons.lock_outline : Icons.public,
                              color: AppColors.primaryLight,
                              size: 20,
                            ),
                          ),
                          title: Text(
                            repo.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '${isAr ? 'الفرع' : 'Branch'}: ${repo.defaultBranch} • ${timeAgoArabic(repo.updatedAt, isAr)}',
                            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                          ),
                          trailing: PopupMenuButton<String>(
                            icon: const Icon(Icons.more_vert, color: AppColors.textSecondary),
                            color: AppColors.surface,
                            onSelected: (action) {
                              if (action == 'rename') {
                                _renameRepoDialog(repo);
                              } else if (action == 'delete') {
                                _deleteRepoDialog(repo);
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
                          onTap: () async {
                            final changed = await Navigator.push<bool>(
                              context,
                              MaterialPageRoute(builder: (_) => RepoDetailScreen(repo: repo)),
                            );
                            if (changed == true) {
                              _loadRepos();
                            }
                          },
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
