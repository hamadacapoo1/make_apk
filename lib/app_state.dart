import 'package:flutter/foundation.dart';

import 'demo.dart';
import 'embedded_token.dart';
import 'github.dart';
import 'store.dart';

class AppState extends ChangeNotifier {
  static const bool demoMode = bool.fromEnvironment('DEMO');

  String? login;
  String? avatar;
  GithubApi? api;
  bool booting = true;

  bool get signedIn => api != null;

  Future<void> init() async {
    if (demoMode) {
      api = DemoGithubApi();
      login = 'hamadacapoo1';
      avatar = '';
      booting = false;
      notifyListeners();
      return;
    }
    final cleared = await Store.readPref('token_cleared');
    var token = await Store.readToken();
    if ((token == null || token.isEmpty) && cleared != '1' && kEmbeddedToken.isNotEmpty) {
      token = kEmbeddedToken;
    }
    if (token != null && token.isNotEmpty) {
      api = GithubApi(token);
      login = await Store.readPref('login');
      avatar = await Store.readPref('avatar');
      // Validate in the background so the app opens fast even offline.
      unawaitedRefresh();
    }
    booting = false;
    notifyListeners();
  }

  void unawaitedRefresh() {
    final a = api;
    if (a == null) return;
    a.me().then((u) async {
      login = u.login;
      avatar = u.avatarUrl;
      await Store.writePref('login', u.login);
      await Store.writePref('avatar', u.avatarUrl);
      notifyListeners();
    }).catchError((_) {});
  }

  Future<void> useToken(String token) async {
    await Store.writePref('token_cleared', '0');
    await signIn(token);
  }

  Future<void> signIn(String token) async {
    final a = GithubApi(token.trim());
    final user = await a.me();
    api = a;
    login = user.login;
    avatar = user.avatarUrl;
    await Store.writeToken(token.trim());
    await Store.writePref('quick', '1');
    await Store.writePref('login', user.login);
    await Store.writePref('avatar', user.avatarUrl);
    notifyListeners();
  }

  Future<void> signOut() async {
    await Store.clearToken();
    await Store.writePref('token_cleared', '1');
    api = null;
    login = null;
    avatar = null;
    notifyListeners();
  }
}

final AppState app = AppState();
