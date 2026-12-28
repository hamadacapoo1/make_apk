import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/github_models.dart';
import '../services/github_service.dart';

class AppProvider extends ChangeNotifier {
  static const String appVersion = '1.0.5';

  String? _token;
  GitHubUser? _user;
  GitHubService? _service;
  bool _isLoading = false;
  bool _isArabic = true;
  List<String> _uploadedRepos = [];
  String _selfUpdateRepo = 'make_apk';

  String? get token => _token;
  GitHubUser? get user => _user;
  GitHubService? get service => _service;
  bool get isLoading => _isLoading;
  bool get isArabic => _isArabic;
  bool get isLoggedIn => _token != null && _user != null;
  List<String> get uploadedRepos => _uploadedRepos;
  String get selfUpdateRepo => _selfUpdateRepo;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _isArabic = prefs.getBool('isArabic') ?? true;
    _uploadedRepos = prefs.getStringList('uploadedRepos') ?? [];
    _selfUpdateRepo = prefs.getString('selfUpdateRepo') ?? 'make_apk';
    final savedToken = prefs.getString('github_token');
    if (savedToken != null && savedToken.isNotEmpty) {
      try {
        await loginWithToken(savedToken);
      } catch (_) {
        await logout();
      }
    }
    notifyListeners();
  }

  Future<void> setLanguage(bool arabic) async {
    _isArabic = arabic;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isArabic', arabic);
    notifyListeners();
  }

  Future<void> setSelfUpdateRepo(String repoName) async {
    _selfUpdateRepo = repoName.trim().isEmpty ? 'make_apk' : repoName.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('selfUpdateRepo', _selfUpdateRepo);
    notifyListeners();
  }

  Future<void> loginWithToken(String token) async {
    _isLoading = true;
    notifyListeners();
    try {
      final svc = GitHubService(token.trim());
      final user = await svc.getCurrentUser();
      _token = token.trim();
      _service = svc;
      _user = user;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('github_token', _token!);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> markRepoUploaded(String repoName) async {
    if (!_uploadedRepos.contains(repoName)) {
      _uploadedRepos.add(repoName);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('uploadedRepos', _uploadedRepos);
      notifyListeners();
    }
  }

  Future<void> renameUploadedRepo(String oldName, String newName) async {
    final idx = _uploadedRepos.indexOf(oldName);
    if (idx != -1) {
      _uploadedRepos[idx] = newName;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('uploadedRepos', _uploadedRepos);
    }
    if (_selfUpdateRepo == oldName) {
      await setSelfUpdateRepo(newName);
    }
    notifyListeners();
  }

  Future<void> removeUploadedRepo(String repoName) async {
    if (_uploadedRepos.remove(repoName)) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('uploadedRepos', _uploadedRepos);
      notifyListeners();
    }
  }

  Future<void> logout() async {
    _token = null;
    _user = null;
    _service = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('github_token');
    notifyListeners();
  }
}
