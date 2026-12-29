import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../util.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _controller = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    final token = _controller.text.trim();
    if (token.isEmpty) {
      setState(() => _error = 'الصق التوكن الأول.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await app.signIn(token);
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('GhException: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openTokenPage() async {
    final uri = Uri.parse(
        'https://github.com/settings/tokens/new?scopes=repo,workflow&description=Build%20App');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) showError(context, 'مش قادر أفتح المتصفح.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 8),
                  Center(
                    child: Container(
                      width: 88,
                      height: 88,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: const Icon(Icons.build_circle_outlined,
                          color: Colors.white, size: 52),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Center(
                    child: Text('Build App',
                        style: theme.textTheme.headlineMedium
                            ?.copyWith(fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: Text(
                      'اربط حسابك على جيت هاب وابني تطبيقات أندرويد من موبايلك',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: theme.colorScheme.outline),
                    ),
                  ),
                  const SizedBox(height: 28),
                  TextField(
                    controller: _controller,
                    obscureText: _obscure,
                    enableSuggestions: false,
                    autocorrect: false,
                    maxLines: 1,
                    decoration: InputDecoration(
                      labelText: 'توكن جيت هاب الشخصي',
                      hintText: 'ghp_...',
                      prefixIcon: const Icon(Icons.key_outlined),
                      suffixIcon: IconButton(
                        icon: Icon(
                            _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                    onSubmitted: (_) => _signIn(),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!,
                        style: TextStyle(color: theme.colorScheme.error, fontSize: 13)),
                  ],
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _busy ? null : _signIn,
                    icon: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.login),
                    label: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Text(_busy ? 'بجرّب الدخول...' : 'تسجيل الدخول'),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Card(
                    child: ExpansionTile(
                      leading: const Icon(Icons.help_outline),
                      title: const Text('إزاي أجيب التوكن؟'),
                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      children: [
                        const _Step('1', 'افتح صفحة التوكنات من الزرار اللي تحت.'),
                        const _Step('2',
                            'اختار Generate new token (classic)، واكتب أي اسم، وحدد مدة الصلاحية.'),
                        const _Step('3',
                            'علّم على الصلاحيتين: repo و workflow، وبعدين اضغط Generate token.'),
                        const _Step('4', 'انسخ التوكن والصقه في الخانة اللي فوق.'),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _openTokenPage,
                          icon: const Icon(Icons.open_in_new),
                          label: const Text('افتح صفحة التوكنات'),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'التوكن بيتخزن مشفّر على جهازك بس، ومش بيتبعت لأي مكان غير جيت هاب.',
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: theme.colorScheme.outline),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step(this.number, this.text);
  final String number;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 12,
            backgroundColor: Theme.of(context).colorScheme.primaryContainer,
            child: Text(number, style: const TextStyle(fontSize: 12)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(height: 1.5))),
        ],
      ),
    );
  }
}
