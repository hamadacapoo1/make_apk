import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// بيانات المطور. سيب التليجرام فاضي لحد ما محمد يبعت اسم المستخدم.
const String kDeveloperName = 'محمد';
const String kWhatsApp = '201552525709';
const String kTelegramHandle = 'mohamed_glgl';
const String kYouTubeHandle = 'success_road1';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  Future<void> _open(BuildContext context, String url) async {
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('مش قادر أفتح الرابط.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('عن التطبيق')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary,
                borderRadius: BorderRadius.circular(22),
              ),
              child: const Icon(Icons.build_circle_outlined, color: Colors.white, size: 48),
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Text('Build App',
                style: theme.textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text('الإصدار 2.1.0',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.outline)),
          ),
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'ابني تطبيقات أندرويد من موبايلك. ارفع كود مشروعك على جيت هاب، '
                'والتطبيق يشغّل البناء على السيرفر وينزّل لك ملف APK جاهز للتثبيت، '
                'من غير كمبيوتر ولا إعدادات معقدة.',
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.6),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text('تواصل معايا',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: const Text('المطوّر'),
                  subtitle: const Text(kDeveloperName),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.chat_outlined, color: Color(0xFF2E7D32)),
                  title: const Text('واتساب'),
                  subtitle: const Text('+201552525709', textDirection: TextDirection.ltr),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => _open(context, 'https://wa.me/$kWhatsApp'),
                ),
                if (kTelegramHandle.isNotEmpty) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.send_outlined, color: Color(0xFF1565C0)),
                    title: const Text('تليجرام'),
                    subtitle: Text('@$kTelegramHandle', textDirection: TextDirection.ltr),
                    trailing: const Icon(Icons.open_in_new, size: 18),
                    onTap: () => _open(context, 'https://t.me/$kTelegramHandle'),
                  ),
                ],
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.play_circle_outline, color: Color(0xFFC62828)),
                  title: const Text('قناة يوتيوب'),
                  subtitle: Text('@$kYouTubeHandle', textDirection: TextDirection.ltr),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => _open(context, 'https://www.youtube.com/@$kYouTubeHandle'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Text('Build App 1.0.1',
                textDirection: TextDirection.ltr,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.outline)),
          ),
        ],
      ),
    );
  }
}
