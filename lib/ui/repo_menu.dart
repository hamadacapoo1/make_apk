import 'package:flutter/material.dart';

import '../app_state.dart';
import '../github.dart';

/// قائمة المشروع: إعادة تسمية / خاص-عام / مسح.
class RepoMenu extends StatelessWidget {
  const RepoMenu({super.key, required this.repo, required this.onChanged});
  final Repo repo;
  final Future<void> Function() onChanged;

  Future<String?> _ask(BuildContext context, String title, String message,
      {String initial = '', String? mustType}) {
    var value = initial;
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(message),
            TextFormField(
              initialValue: initial,
              textDirection: TextDirection.ltr,
              onChanged: (v) => value = v.trim(),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              if (mustType == null || value == mustType) Navigator.pop(ctx, value);
            },
            child: const Text('تأكيد'),
          ),
        ],
      ),
    );
  }

  Future<void> _run(BuildContext context, String action) async {
    final messenger = ScaffoldMessenger.of(context);
    void say(String m) => messenger.showSnackBar(SnackBar(content: Text(m)));
    if (AppState.demoMode) return say('متاح في نسخة أندرويد.');
    try {
      final api = app.api!;
      if (action == 'rename') {
        final name = await _ask(context, 'إعادة تسمية', 'الاسم الجديد (إنجليزي من غير مسافات)',
            initial: repo.name);
        if (name == null || name == repo.name) return;
        if (!RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(name)) return say('الاسم فيه حروف غير مسموحة.');
        await api.editRepo(repo, {'name': name});
        say('اتغير الاسم.');
      } else if (action == 'visibility') {
        final makePublic = repo.private;
        var message = makePublic
            ? 'المشروع هيبقى ظاهر لأي حد.'
            : 'المشروع هيبقى خاص ومحدش هيشوفه غيرك.';
        if (makePublic && await api.hasSigningFiles(repo)) {
          message = 'خطر: المشروع فيه مفتاح توقيع. لو بقى عام أي حد يقدر ياخده '
              'ويطلع تحديثات باسم برنامجك.';
        }
        if (!context.mounted) return;
        final typed = await _ask(context, makePublic ? 'تحويل لعام' : 'تحويل لخاص',
            '$message\n\nاكتب اسم المشروع للتأكيد: ${repo.name}',
            mustType: repo.name);
        if (typed == null) return;
        await api.editRepo(repo, {'private': !makePublic});
        say(makePublic ? 'المشروع بقى عام.' : 'المشروع بقى خاص.');
      } else if (action == 'tag') {
        await api.setAppTag(repo, !repo.fromApp);
        say(repo.fromApp ? 'اتشال من مشاريع البرنامج.' : 'اتضاف لمشاريع البرنامج.');
      } else {
        final typed = await _ask(context, 'مسح المشروع',
            'المشروع هيتمسح من جيت هاب نهائيا.\n\nاكتب اسمه للتأكيد: ${repo.name}',
            mustType: repo.name);
        if (typed == null) return;
        await api.deleteRepo(repo);
        say('اتمسح المشروع.');
      }
      await onChanged();
    } catch (e) {
      say(e is GhException && e.status == 403
          ? 'التوكن مفيهوش صلاحية. المسح محتاج delete_repo، والباقي محتاج repo.'
          : '$e');
    }
  }

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
        onSelected: (a) => _run(context, a),
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'rename', child: Text('إعادة تسمية')),
          PopupMenuItem(
              value: 'visibility', child: Text(repo.private ? 'تحويل لعام' : 'تحويل لخاص')),
          PopupMenuItem(
              value: 'tag',
              child: Text(repo.fromApp ? 'شيل من مشاريع البرنامج' : 'ضيف لمشاريع البرنامج')),
          const PopupMenuItem(value: 'delete', child: Text('مسح المشروع')),
        ],
      );
}
