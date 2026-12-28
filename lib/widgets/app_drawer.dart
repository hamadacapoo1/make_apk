import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';
import '../screens/home_screen.dart';
import '../screens/projects_screen.dart';
import '../theme.dart';

class AppDrawer extends StatefulWidget {
  const AppDrawer({super.key});

  @override
  State<AppDrawer> createState() => _AppDrawerState();
}

class _AppDrawerState extends State<AppDrawer> {
  bool _updating = false;

  Future<void> _updateAndInstallApp() async {
    final provider = context.read<AppProvider>();
    final isAr = provider.isArabic;

    if (!provider.isLoggedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.warning,
          content: Text(isAr ? 'سجّل الدخول أولاً لفحص التحديثات' : 'Sign in first to check updates'),
        ),
      );
      return;
    }

    setState(() => _updating = true);
    try {
      final apk = await provider.service!.downloadLatestSuccessfulApk(
        owner: provider.user!.login,
        repo: provider.selfUpdateRepo,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.success,
            content: Text(isAr ? 'تم تحميل التحديث، جاري التثبيت...' : 'Update downloaded, installing...'),
          ),
        );
      }
      await OpenFilex.open(apk.path);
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
      if (mounted) setState(() => _updating = false);
    }
  }

  Future<void> _editUpdateRepo() async {
    final provider = context.read<AppProvider>();
    final isAr = provider.isArabic;
    final ctrl = TextEditingController(text: provider.selfUpdateRepo);

    final newName = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(isAr ? 'مستودع تحديث التطبيق' : 'App Update Repository'),
        content: TextField(
          controller: ctrl,
          decoration: InputDecoration(
            hintText: isAr ? 'مثال: make_apk' : 'e.g. make_apk',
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

    if (newName != null && newName.isNotEmpty) {
      await provider.setSelfUpdateRepo(newName);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final isAr = provider.isArabic;

    return Drawer(
      backgroundColor: AppColors.surface,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.android, color: AppColors.primary, size: 28),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'make apk',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              if (provider.isLoggedIn) ...[
                ListTile(
                  leading: const Icon(Icons.home_outlined),
                  title: Text(isAr ? 'القائمة الرئيسية' : 'Home'),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(builder: (_) => const HomeScreen()),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.folder_outlined),
                  title: Text(isAr ? 'مشاريعي' : 'My Projects'),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const ProjectsScreen()),
                    );
                  },
                ),
                const Divider(color: AppColors.border, height: 32),
              ],
              Row(
                children: [
                  const Icon(Icons.language, size: 20, color: AppColors.textSecondary),
                  const SizedBox(width: 8),
                  Text(isAr ? 'اللغة' : 'Language', style: const TextStyle(color: AppColors.textSecondary)),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                decoration: BoxDecoration(
                  color: AppColors.bg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    ListTile(
                      title: const Text('العربية'),
                      trailing: isAr
                          ? const Icon(Icons.check_circle, color: AppColors.primary)
                          : null,
                      onTap: () => provider.setLanguage(true),
                    ),
                    const Divider(height: 1, color: AppColors.border),
                    ListTile(
                      title: const Text('English'),
                      trailing: !isAr
                          ? const Icon(Icons.check_circle, color: AppColors.primary)
                          : null,
                      onTap: () => provider.setLanguage(false),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              // Self Update & Install Card
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.bg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'make apk v${AppProvider.appVersion}',
                          style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary),
                        ),
                        IconButton(
                          icon: const Icon(Icons.settings_outlined, size: 18, color: AppColors.textSecondary),
                          tooltip: isAr ? 'تغيير مستودع التحديث' : 'Change update repo',
                          onPressed: _editUpdateRepo,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isAr
                          ? 'مستودع التحديث: ${provider.selfUpdateRepo}'
                          : 'Update repo: ${provider.selfUpdateRepo}',
                      style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 10),
                    ElevatedButton.icon(
                      icon: _updating
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.system_update, size: 18),
                      label: Text(
                        _updating
                            ? (isAr ? 'جاري التحميل...' : 'Downloading...')
                            : (isAr ? 'تحديث وتثبيت التطبيق' : 'Update & Install App'),
                      ),
                      onPressed: _updating ? null : _updateAndInstallApp,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
