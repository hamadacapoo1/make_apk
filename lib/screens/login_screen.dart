import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../providers/app_provider.dart';
import '../theme.dart';
import '../widgets/app_drawer.dart';
import 'home_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _tokenController = TextEditingController();
  bool _showTokenField = false;
  String? _error;

  static const String _githubTokenUrl =
      'https://github.com/settings/tokens/new?description=make_apk&scopes=repo,workflow,delete_repo';

  Future<void> _openGitHubInBrowser() async {
    setState(() {
      _showTokenField = true;
      _error = null;
    });
    final uri = Uri.parse(_githubTokenUrl);
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.warning,
            content: Text(
              context.read<AppProvider>().isArabic
                  ? 'تعذر فتح المتصفح تلقائياً، افتح الرابط يدوياً من GitHub.'
                  : 'Could not open browser automatically.',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.danger,
            content: Text(
              context.read<AppProvider>().isArabic
                  ? 'حدث خطأ أثناء فتح المتصفح.'
                  : 'Error opening browser.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _submitToken() async {
    final token = _tokenController.text.trim();
    if (token.isEmpty) {
      setState(() => _error = context.read<AppProvider>().isArabic
          ? 'من فضلك أدخل رمز GitHub Token'
          : 'Please enter a GitHub Token');
      return;
    }
    setState(() => _error = null);
    try {
      await context.read<AppProvider>().loginWithToken(token);
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const HomeScreen()),
        );
      }
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final isAr = provider.isArabic;

    return Scaffold(
      appBar: AppBar(title: const Text('make apk')),
      drawer: const AppDrawer(),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.android, size: 54, color: AppColors.primary),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'make apk',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isAr
                        ? 'سجّل الدخول بحسابك في GitHub لرفع مشاريعك ومتابعة البناء مباشرة من هاتفك.'
                        : 'Sign in with GitHub to upload projects and track builds from your phone.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.login),
                      label: Text(isAr ? 'تسجيل الدخول بجيت هاب' : 'Sign in with GitHub'),
                      onPressed: _openGitHubInBrowser,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.key),
                      label: Text(isAr ? 'الدخول بالكود (بديل)' : 'Sign in with Token'),
                      onPressed: () => setState(() => _showTokenField = !_showTokenField),
                    ),
                  ),
                  if (_showTokenField) ...[
                    const SizedBox(height: 20),
                    TextField(
                      controller: _tokenController,
                      obscureText: true,
                      decoration: InputDecoration(
                        hintText: isAr ? 'ghp_xxxxxxxxxxxx' : 'Enter GitHub PAT',
                        prefixIcon: const Icon(Icons.vpn_key_outlined, color: AppColors.primary),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
                    ],
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: provider.isLoading ? null : _submitToken,
                        child: provider.isLoading
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : Text(isAr ? 'تأكيد الدخول' : 'Confirm Login'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
