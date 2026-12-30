import 'dart:async';

import 'app_state.dart';
import 'github.dart';
import 'native.dart';
import 'util.dart';

/// متابعة كل عمليات البناء طول ما المستخدم مسجل دخول.
class Monitor {
  Timer? _timer;
  bool _on = false;
  bool _busy = false;
  final Map<int, String> _active = {};
  final Map<String, Repo> _extra = {};

  /// مشروع اتفتح له تشغيلة: تابعه حتى لو مش من أحدث المشاريع.
  void watch(Repo repo) {
    _extra[repo.fullName] = repo;
    _check();
  }

  void sync() {
    final want = app.signedIn && !AppState.demoMode && Native.supported;
    if (want == _on) return;
    _on = want;
    _timer?.cancel();
    _active.clear();
    if (!want) {
      Native.stopWatch();
      return;
    }
    Native.startWatch('Build App', 'شغال في الخلفية');
    Native.prepareBackground();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _check());
    _check();
  }

  Future<void> _check() async {
    final api = app.api;
    if (api == null || _busy) return;
    _busy = true;
    try {
      final repos = await api.repos(page: 1)
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      final running = <String>[];
      final watched = <String, Repo>{
        for (final r in repos.take(5)) r.fullName: r,
        ..._extra,
      };
      for (final repo in watched.values) {
        for (final run in await api.runs(repo)) {
          final label = '${repo.name} #${run.runNumber}';
          if (!run.done) {
            _active[run.id] = label;
            running.add(label);
          } else if (_active.remove(run.id) != null) {
            Native.alert(label, 'البناء خلص: ${statusLabel(run.status, run.conclusion)}');
          }
        }
      }
      if (!_on) return;
      Native.updateWatch(
          'Build App', running.isEmpty ? 'مفيش بناء شغال دلوقتي' : 'بيتبني: ${running.join('، ')}');
    } catch (_) {
      if (_on) Native.updateWatch('Build App', 'مستني الاتصال بالإنترنت...');
    } finally {
      _busy = false;
    }
  }
}

final Monitor monitor = Monitor();
