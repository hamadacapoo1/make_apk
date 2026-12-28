import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import '../models/github_models.dart';

class GitHubService {
  static const String _baseUrl = 'https://api.github.com';
  final String token;

  GitHubService(this.token);

  Map<String, String> get _headers => {
        'Authorization': 'Bearer $token',
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
      };

  Future<GitHubUser> getCurrentUser() async {
    final res = await http.get(Uri.parse('$_baseUrl/user'), headers: _headers);
    if (res.statusCode != 200) {
      throw Exception('فشل التحقق من التوكن (${res.statusCode})');
    }
    return GitHubUser.fromJson(jsonDecode(res.body));
  }

  Future<List<GitHubRepo>> getUserRepos() async {
    final res = await http.get(
      Uri.parse('$_baseUrl/user/repos?sort=updated&per_page=100'),
      headers: _headers,
    );
    if (res.statusCode != 200) {
      throw Exception('تعذر جلب المشاريع (${res.statusCode})');
    }
    final List data = jsonDecode(res.body);
    return data.map((e) => GitHubRepo.fromJson(e)).toList();
  }

  Future<GitHubRepo> createRepo(String name, bool isPrivate) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/user/repos'),
      headers: _headers,
      body: jsonEncode({
        'name': name,
        'private': isPrivate,
        'auto_init': true,
      }),
    );
    if (res.statusCode != 201 && res.statusCode != 200) {
      throw Exception('تعذر إنشاء المستودع: ${res.body}');
    }
    return GitHubRepo.fromJson(jsonDecode(res.body));
  }

  Future<GitHubRepo> updateRepo({
    required String owner,
    required String currentName,
    String? newName,
    bool? isPrivate,
  }) async {
    final Map<String, dynamic> body = {};
    if (newName != null && newName.trim().isNotEmpty && newName.trim() != currentName) {
      body['name'] = newName.trim();
    }
    if (isPrivate != null) {
      body['private'] = isPrivate;
    }
    final res = await http.patch(
      Uri.parse('$_baseUrl/repos/$owner/$currentName'),
      headers: _headers,
      body: jsonEncode(body),
    );
    if (res.statusCode != 200) {
      throw Exception('فشل تعديل المشروع (${res.statusCode}): تأكد من صلاحيات التوكن والاسم');
    }
    return GitHubRepo.fromJson(jsonDecode(res.body));
  }

  Future<GitHubRepo> renameRepo({
    required String owner,
    required String oldName,
    required String newName,
  }) async {
    return updateRepo(owner: owner, currentName: oldName, newName: newName);
  }

  Future<void> deleteRepo({
    required String owner,
    required String repo,
  }) async {
    final res = await http.delete(
      Uri.parse('$_baseUrl/repos/$owner/$repo'),
      headers: _headers,
    );
    if (res.statusCode != 204 && res.statusCode != 200) {
      if (res.statusCode == 403 || res.statusCode == 404) {
        throw Exception(
          'تعذر الحذف (${res.statusCode}): تأكد أن التوكن يملك صلاحية delete_repo',
        );
      }
      throw Exception('فشل حذف المستودع (${res.statusCode})');
    }
  }

  Future<void> uploadOrUpdateFile({
    required String owner,
    required String repo,
    required String path,
    required List<int> bytes,
    required String message,
    String branch = 'main',
  }) async {
    final cleanPath = path.startsWith('/') ? path.substring(1) : path;
    final putUrl = Uri.parse('$_baseUrl/repos/$owner/$repo/contents/$cleanPath');
    final getUrl = Uri.parse(
      '$_baseUrl/repos/$owner/$repo/contents/$cleanPath?ref=$branch',
    );
    final noCacheHeaders = {
      ..._headers,
      'Cache-Control': 'no-cache, no-store, must-revalidate',
      'Pragma': 'no-cache',
    };

    for (int attempt = 0; attempt < 3; attempt++) {
      String? sha;
      final checkRes = await http.get(getUrl, headers: noCacheHeaders);
      if (checkRes.statusCode == 200) {
        final decoded = jsonDecode(checkRes.body);
        if (decoded is Map && decoded.containsKey('sha')) {
          sha = decoded['sha']?.toString();
        }
      }

      final body = <String, dynamic>{
        'message': message,
        'content': base64Encode(bytes),
        'branch': branch,
      };
      if (sha != null && sha.isNotEmpty) {
        body['sha'] = sha;
      }

      final res = await http.put(putUrl, headers: _headers, body: jsonEncode(body));
      if (res.statusCode == 200 || res.statusCode == 201) {
        return;
      }
      if (res.statusCode == 409 && attempt < 2) {
        await Future.delayed(Duration(milliseconds: 500 * (attempt + 1)));
        continue;
      }
      throw Exception('فشل رفع الملف $cleanPath (${res.statusCode})');
    }
  }

  Future<void> uploadZipToRepo({
    required String owner,
    required String repo,
    required File zipFile,
    String branch = 'main',
    String targetPrefix = '',
    void Function(int current, int total)? onProgress,
  }) async {
    final bytes = await zipFile.readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);
    final files = archive.where((f) => f.isFile && !f.name.endsWith('/')).toList();

    String rootPrefix = '';
    if (files.isNotEmpty && files.first.name.contains('/')) {
      final firstFolder = '${files.first.name.split('/').first}/';
      if (files.every((f) => f.name.startsWith(firstFolder))) {
        rootPrefix = firstFolder;
      }
    }

    for (int i = 0; i < files.length; i++) {
      final f = files[i];
      String relPath = f.name;
      if (rootPrefix.isNotEmpty && relPath.startsWith(rootPrefix)) {
        relPath = relPath.substring(rootPrefix.length);
      }
      if (targetPrefix.isNotEmpty) {
        relPath = '$targetPrefix/$relPath';
      }
      final content = f.content as List<int>;
      await uploadOrUpdateFile(
        owner: owner,
        repo: repo,
        path: relPath,
        bytes: content,
        message: 'Upload $relPath via make apk',
        branch: branch,
      );
      onProgress?.call(i + 1, files.length);
    }
  }

  Future<List<RepoContentItem>> getRepoContents({
    required String owner,
    required String repo,
    String path = '',
  }) async {
    final cleanPath = path.startsWith('/') ? path.substring(1) : path;
    final url = cleanPath.isEmpty
        ? '$_baseUrl/repos/$owner/$repo/contents'
        : '$_baseUrl/repos/$owner/$repo/contents/$cleanPath';
    final res = await http.get(Uri.parse(url), headers: _headers);
    if (res.statusCode != 200) {
      throw Exception('تعذر تحميل الملفات (${res.statusCode})');
    }
    final List data = jsonDecode(res.body);
    final items = data.map((e) => RepoContentItem.fromJson(e)).toList();
    items.sort((a, b) {
      if (a.isDir && !b.isDir) return -1;
      if (!a.isDir && b.isDir) return 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return items;
  }

  Future<List<WorkflowRun>> getWorkflowRuns({
    required String owner,
    required String repo,
  }) async {
    final res = await http.get(
      Uri.parse('$_baseUrl/repos/$owner/$repo/actions/runs?per_page=20'),
      headers: _headers,
    );
    if (res.statusCode != 200) {
      throw Exception('تعذر تحميل التشغيلات (${res.statusCode})');
    }
    final decoded = jsonDecode(res.body);
    final List runs = decoded['workflow_runs'] ?? [];
    return runs.map((e) => WorkflowRun.fromJson(e)).toList();
  }

  Future<void> triggerWorkflow({
    required String owner,
    required String repo,
    String branch = 'main',
  }) async {
    final listRes = await http.get(
      Uri.parse('$_baseUrl/repos/$owner/$repo/actions/workflows'),
      headers: _headers,
    );
    if (listRes.statusCode != 200) {
      throw Exception('لم يتم العثور على Workflows');
    }
    final List workflows = jsonDecode(listRes.body)['workflows'] ?? [];
    if (workflows.isEmpty) {
      throw Exception('لا يوجد ملف workflow في .github/workflows');
    }
    final wfId = workflows.first['id'];
    final res = await http.post(
      Uri.parse('$_baseUrl/repos/$owner/$repo/actions/workflows/$wfId/dispatches'),
      headers: _headers,
      body: jsonEncode({'ref': branch}),
    );
    if (res.statusCode != 204 && res.statusCode != 200) {
      throw Exception('فشل بدء البناء (${res.statusCode})');
    }
  }

  Future<void> rerunWorkflow({
    required String owner,
    required String repo,
    required int runId,
  }) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/repos/$owner/$repo/actions/runs/$runId/rerun'),
      headers: _headers,
    );
    if (res.statusCode != 201 && res.statusCode != 200) {
      throw Exception('فشل إعادة التشغيل (${res.statusCode})');
    }
  }

  Future<void> deleteWorkflowRun({
    required String owner,
    required String repo,
    required int runId,
  }) async {
    final res = await http.delete(
      Uri.parse('$_baseUrl/repos/$owner/$repo/actions/runs/$runId'),
      headers: _headers,
    );
    if (res.statusCode != 204 && res.statusCode != 200) {
      throw Exception('فشل حذف التشغيلة (${res.statusCode})');
    }
  }

  Future<File> downloadApkFromRun({
    required String owner,
    required String repo,
    required int runId,
    bool saveToDownloads = false,
  }) async {
    final artRes = await http.get(
      Uri.parse('$_baseUrl/repos/$owner/$repo/actions/runs/$runId/artifacts'),
      headers: _headers,
    );
    if (artRes.statusCode != 200) {
      throw Exception('تعذر جلب ملفات الـ Artifact');
    }
    final List artifacts = jsonDecode(artRes.body)['artifacts'] ?? [];
    if (artifacts.isEmpty) {
      throw Exception('لا يوجد APK مرفوع في هذه التشغيلة');
    }
    final downloadUrl = artifacts.first['archive_download_url'];
    final zipRes = await http.get(Uri.parse(downloadUrl), headers: _headers);
    if (zipRes.statusCode != 200) {
      throw Exception('فشل تحميل ملف الـ APK (${zipRes.statusCode})');
    }

    final archive = ZipDecoder().decodeBytes(zipRes.bodyBytes);
    final apkEntry = archive.firstWhere(
      (f) => f.name.toLowerCase().endsWith('.apk'),
      orElse: () => throw Exception('الأرشيف لا يحتوي على ملف APK'),
    );

    Directory targetDir;
    if (saveToDownloads) {
      final dl = Directory('/storage/emulated/0/Download');
      if (await dl.exists()) {
        targetDir = dl;
      } else {
        targetDir = (await getExternalStorageDirectory()) ?? await getTemporaryDirectory();
      }
    } else {
      targetDir = await getTemporaryDirectory();
    }

    final fileName = '${repo}_$runId.apk';
    final apkFile = File('${targetDir.path}/$fileName');
    try {
      await apkFile.writeAsBytes(apkEntry.content as List<int>);
      return apkFile;
    } catch (_) {
      final fallbackDir = (await getExternalStorageDirectory()) ?? await getTemporaryDirectory();
      final fallbackFile = File('${fallbackDir.path}/$fileName');
      await fallbackFile.writeAsBytes(apkEntry.content as List<int>);
      return fallbackFile;
    }
  }

  Future<File> downloadLatestSuccessfulApk({
    required String owner,
    required String repo,
  }) async {
    final runs = await getWorkflowRuns(owner: owner, repo: repo);
    final latestSuccess = runs.where((r) => r.isSuccess).toList();
    if (latestSuccess.isEmpty) {
      throw Exception('لا توجد تشغيلة بناء ناجحة لمستودع $repo حتى الآن');
    }
    return downloadApkFromRun(
      owner: owner,
      repo: repo,
      runId: latestSuccess.first.id,
    );
  }
}
