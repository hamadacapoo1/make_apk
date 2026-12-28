import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';
import '../theme.dart';
import '../widgets/app_drawer.dart';
import 'login_screen.dart';
import 'projects_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _repoNameController = TextEditingController();
  File? _selectedZip;
  bool _isPrivate = true;
  bool _isUploading = false;
  String _statusText = '';

  Future<void> _pickZip() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    if (res != null && res.files.single.path != null) {
      setState(() {
        _selectedZip = File(res.files.single.path!);
      });
    }
  }

  Future<void> _upload() async {
    final provider = context.read<AppProvider>();
    final isAr = provider.isArabic;
    final repoName = _repoNameController.text.trim();

    if (_selectedZip == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isAr ? 'اختر ملف ZIP أولاً' : 'Please pick a ZIP file first')),
      );
      return;
    }
    if (repoName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isAr ? 'أدخل اسم المشروع بالإنجليزية' : 'Enter repo name')),
      );
      return;
    }

    setState(() {
      _isUploading = true;
      _statusText = isAr ? 'جاري تجهيز المستودع...' : 'Preparing repository...';
    });

    try {
      final svc = provider.service!;
      final owner = provider.user!.login;
      String branch = 'main';

      try {
        final created = await svc.createRepo(repoName, _isPrivate);
        branch = created.defaultBranch;
      } catch (_) {}

      await svc.uploadZipToRepo(
        owner: owner,
        repo: repoName,
        zipFile: _selectedZip!,
        branch: branch,
        onProgress: (cur, total) {
          setState(() {
            _statusText = isAr ? 'جاري الرفع: $cur / $total' : 'Uploading: $cur / $total';
          });
        },
      );

      await provider.markRepoUploaded(repoName);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.success,
            content: Text(isAr ? 'تم رفع المشروع بنجاح ✅' : 'Project uploaded successfully ✅'),
          ),
        );
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ProjectsScreen()),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.danger,
            content: Text(e.toString().replaceFirst('Exception: ', '')),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploading = false;
          _statusText = '';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final isAr = provider.isArabic;
    final user = provider.user;

    return Scaffold(
      appBar: AppBar(title: const Text('make apk')),
      drawer: const AppDrawer(),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: AppColors.primary.withOpacity(0.2),
                      backgroundImage: user?.avatarUrl.isNotEmpty == true
                          ? NetworkImage(user!.avatarUrl)
                          : null,
                      child: user?.avatarUrl.isEmpty != false
                          ? const Icon(Icons.person, color: AppColors.primary)
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user?.name ?? '',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                          Text(
                            '@${user?.login ?? ''}',
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.logout, size: 16),
                      label: Text(isAr ? 'تسجيل خروج' : 'Logout'),
                      onPressed: () async {
                        await provider.logout();
                        if (mounted) {
                          Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(builder: (_) => const LoginScreen()),
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isAr ? 'ملف السورس (ZIP)' : 'Source File (ZIP)',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.primary),
                          foregroundColor: AppColors.primaryLight,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                        ),
                        icon: const Icon(Icons.folder_zip_outlined),
                        label: Text(
                          _selectedZip != null
                              ? _selectedZip!.path.split('/').last
                              : (isAr ? 'اختيار ملف ZIP' : 'Choose ZIP File'),
                        ),
                        onPressed: _isUploading ? null : _pickZip,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isAr ? 'اسم المستودع' : 'Repository Name',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _repoNameController,
                      decoration: InputDecoration(
                        hintText: isAr ? 'أدخل اسم المشروع بالإنجليزية' : 'Enter project name in English',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _VisibilityButton(
                            label: isAr ? 'خاص' : 'Private',
                            selected: _isPrivate,
                            onTap: () => setState(() => _isPrivate = true),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _VisibilityButton(
                            label: isAr ? 'عام' : 'Public',
                            selected: !_isPrivate,
                            onTap: () => setState(() => _isPrivate = false),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
              icon: _isUploading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.cloud_upload_outlined),
              label: Text(_isUploading ? _statusText : (isAr ? 'رفع' : 'Upload')),
              onPressed: _isUploading ? null : _upload,
            ),
          ],
        ),
      ),
    );
  }
}

class _VisibilityButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _VisibilityButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary.withOpacity(0.16) : AppColors.bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            color: selected ? AppColors.primaryLight : AppColors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
