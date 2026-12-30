import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:http/http.dart' as http;

class GhException implements Exception {
  GhException(this.status, this.message);
  final int status;
  final String message;

  @override
  String toString() => message;
}

class GhUser {
  GhUser(this.login, this.name, this.avatarUrl);
  final String login;
  final String name;
  final String avatarUrl;
}

/// علامة على جيت هاب للمشاريع المعمولة من البرنامج.
const kAppTopic = 'build-app';

class Repo {
  Repo({
    required this.owner,
    required this.name,
    required this.fullName,
    required this.private,
    required this.defaultBranch,
    required this.updatedAt,
    this.description = '',
    this.language = '',
    this.topics = const [],
  });

  final String owner;
  final String name;
  final String fullName;
  final bool private;
  final String defaultBranch;
  final String updatedAt;
  final String description;
  final String language;
  final List<String> topics;
  bool get fromApp => topics.contains(kAppTopic);

  factory Repo.fromJson(Map<String, dynamic> j) {
    final owner = (j['owner'] as Map?)?['login'] as String? ?? '';
    return Repo(
      owner: owner,
      name: j['name'] as String? ?? '',
      fullName: j['full_name'] as String? ?? '',
      private: j['private'] as bool? ?? false,
      defaultBranch: j['default_branch'] as String? ?? 'main',
      updatedAt: j['updated_at'] as String? ?? '',
      description: j['description'] as String? ?? '',
      language: j['language'] as String? ?? '',
      topics: (j['topics'] as List?)?.cast<String>() ?? const [],
    );
  }
}

class TreeEntry {
  TreeEntry(this.path, this.type, this.size);
  final String path;
  final String type; // blob | tree
  final int size;

  String get name => path.split('/').last;
}

class FileContent {
  FileContent(this.path, this.sha, this.bytes);
  final String path;
  final String sha;
  final Uint8List bytes;
}

class Workflow {
  Workflow(this.id, this.name, this.path, this.state);
  final int id;
  final String name;
  final String path;
  final String state;
}

class GhRun {
  GhRun.fromJson(this.raw);
  final Map<String, dynamic> raw;

  int get id => raw['id'] as int? ?? 0;
  String get name => raw['name'] as String? ?? '';
  String get status => raw['status'] as String? ?? '';
  String get conclusion => raw['conclusion'] as String? ?? '';
  int get runNumber => raw['run_number'] as int? ?? 0;
  String get branch => raw['head_branch'] as String? ?? '';
  String get event => raw['event'] as String? ?? '';
  String get createdAt => raw['created_at'] as String? ?? '';
  String get htmlUrl => raw['html_url'] as String? ?? '';
  bool get done => status == 'completed';
}

class GhStep {
  GhStep(this.name, this.status, this.conclusion, this.number);
  final String name;
  final String status;
  final String conclusion;
  final int number;
}

class GhJob {
  GhJob(this.name, this.status, this.conclusion, this.steps);
  final String name;
  final String status;
  final String conclusion;
  final List<GhStep> steps;
}

class GhArtifact {
  GhArtifact(this.id, this.name, this.sizeInBytes, this.expired, this.archiveUrl);
  final int id;
  final String name;
  final int sizeInBytes;
  final bool expired;
  final String archiveUrl;

  String get sizeLabel {
    if (sizeInBytes < 1024) return '$sizeInBytes B';
    if (sizeInBytes < 1024 * 1024) {
      return '${(sizeInBytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(sizeInBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class GithubApi {
  GithubApi(this.token);
  final String token;
  final http.Client _client = http.Client();

  static const String base = 'https://api.github.com';

  Map<String, String> get _headers => {
        'Authorization': 'Bearer $token',
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
        'User-Agent': 'BuildApp-Android',
      };

  Future<http.Response> _send(String method, String path,
      {Object? body, Map<String, String>? extraHeaders}) async {
    final uri = path.startsWith('http') ? Uri.parse(path) : Uri.parse('$base$path');
    final req = http.Request(method, uri);
    req.headers.addAll(_headers);
    if (extraHeaders != null) req.headers.addAll(extraHeaders);
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(body);
    }
    final streamed = await _client.send(req).timeout(const Duration(seconds: 45));
    return http.Response.fromStream(streamed);
  }

  Never _fail(http.Response r) {
    String message = 'GitHub error (${r.statusCode})';
    try {
      final body = jsonDecode(r.body);
      if (body is Map && body['message'] is String) {
        message = body['message'] as String;
      }
    } catch (_) {}
    throw GhException(r.statusCode, message);
  }

  Future<dynamic> _json(String method, String path, {Object? body}) async {
    final r = await _send(method, path, body: body);
    if (r.statusCode >= 200 && r.statusCode < 300) {
      if (r.body.isEmpty) return null;
      return jsonDecode(utf8.decode(r.bodyBytes));
    }
    if (r.statusCode == 401) {
      throw GhException(401, 'التوكن غير صحيح أو منتهي. سجّل الخروج وادخل توكن جديد.');
    }
    if (r.statusCode == 403) {
      throw GhException(403, 'مفيش صلاحية كافية، أو وصلت لحد الطلبات. جرّب بعد شوية.');
    }
    _fail(r);
  }

  Future<GhUser> me() async {
    final j = await _json('GET', '/user') as Map<String, dynamic>;
    return GhUser(
      j['login'] as String? ?? '',
      j['name'] as String? ?? (j['login'] as String? ?? ''),
      j['avatar_url'] as String? ?? '',
    );
  }

  Future<List<Repo>> repos({int page = 1}) async {
    final j = await _json('GET',
        '/user/repos?per_page=100&sort=updated&direction=desc&page=$page');
    final list = (j as List).map((e) => Repo.fromJson(e as Map<String, dynamic>)).toList();
    return list;
  }

  Future<Repo> createRepo(String name,
      {String description = '', bool private = true, bool autoInit = true}) async {
    final j = await _json('POST', '/user/repos', body: {
      'name': name,
      'description': description,
      'private': private,
      'auto_init': autoInit,
    }) as Map<String, dynamic>;
    final created = Repo.fromJson(j as Map<String, dynamic>);
    try {
      await setAppTag(created, true);
    } catch (_) {}
    return Repo.fromJson({...j, 'topics': [kAppTopic]});
  }

  /// True when the last [tree] call was cut short by GitHub's size limit.
  bool lastTreeTruncated = false;

  Future<List<TreeEntry>> tree(Repo repo, {String? ref}) async {
    lastTreeTruncated = false;
    final branch = ref ?? repo.defaultBranch;
    final j = await _json(
        'GET',
        '/repos/${repo.owner}/${repo.name}/git/trees/${Uri.encodeComponent(branch)}?recursive=1');
    if (j is Map && j['truncated'] == true) lastTreeTruncated = true;
    final entries = (j['tree'] as List? ?? [])
        .map((e) => TreeEntry(
              e['path'] as String? ?? '',
              e['type'] as String? ?? 'blob',
              (e['size'] as num?)?.toInt() ?? 0,
            ))
        .toList();
    return entries;
  }

  Future<FileContent> file(Repo repo, String path, {String? ref}) async {
    final suffix = ref == null ? '' : '?ref=${Uri.encodeComponent(ref)}';
    final j = await _json('GET',
            '/repos/${repo.owner}/${repo.name}/contents/${Uri.encodeComponent(path).replaceAll('%2F', '/')}$suffix')
        as Map<String, dynamic>;
    final content = (j['content'] as String? ?? '').replaceAll('\n', '');
    return FileContent(
        path, j['sha'] as String? ?? '', Uint8List.fromList(base64Decode(content)));
  }

  Future<void> putFile(Repo repo, String path, Uint8List bytes,
      {required String message, String? sha}) async {
    await _json('PUT',
        '/repos/${repo.owner}/${repo.name}/contents/${Uri.encodeComponent(path).replaceAll('%2F', '/')}',
        body: {
          'message': message,
          'content': base64Encode(bytes),
          if (sha != null) 'sha': sha,
        });
  }

  /// يبدّل ملفات المشروع كلها في commit واحد (يعني بناء واحد بس).
  Future<String> replaceProject(Repo repo, Map<String, Uint8List> files, String zipName,
      void Function(String) onStep) async {
    final base = '/repos/${repo.owner}/${repo.name}';
    final ref = await _json('GET', '$base/git/ref/heads/${repo.defaultBranch}');
    final head = ref['object']['sha'] as String;
    final current = await _json('GET', '$base/git/trees/$head?recursive=1');
    if (current['truncated'] == true) throw GhException(0, 'المشروع كبير جدا على التحديث.');
    var upload = 1;
    try {
      final old = await file(repo, '.buildapp.json');
      upload = ((jsonDecode(utf8.decode(old.bytes))['upload'] as num?)?.toInt() ?? 0) + 1;
    } on GhException catch (e) {
      if (e.status != 404) rethrow;
    }
    final all = Map<String, Uint8List>.of(files);
    all['.buildapp.json'] = Uint8List.fromList(utf8.encode(jsonEncode({
      'upload': upload,
      'date': DateTime.now().toString().substring(0, 16),
      'zip': zipName,
    })));
    final hasWorkflow = all.keys.any((k) => k.startsWith('.github/workflows/'));
    final keep = RegExp(r'\.(jks|keystore)$|(^|/)key\.properties$');
    final tree = <Map<String, dynamic>>[
      for (final e in current['tree'] as List)
        if (e['type'] == 'blob' &&
            !all.containsKey(e['path']) &&
            (keep.hasMatch(e['path'] as String) ||
                (!hasWorkflow && (e['path'] as String).startsWith('.github/'))))
          {'path': e['path'], 'mode': e['mode'], 'type': 'blob', 'sha': e['sha']}
    ];
    var done = 0;
    for (final f in all.entries) {
      onStep('برفع ${++done} من ${all.length}');
      final blob = await _json('POST', '$base/git/blobs',
          body: {'content': base64Encode(f.value), 'encoding': 'base64'});
      tree.add({
        'path': f.key,
        'mode': f.key.endsWith('gradlew') ? '100755' : '100644',
        'type': 'blob',
        'sha': blob['sha'],
      });
    }
    final newTree = await _json('POST', '$base/git/trees', body: {'tree': tree});
    final commit = await _json('POST', '$base/git/commits', body: {
      'message': 'تحديث المشروع #$upload من تطبيق Build App',
      'tree': newTree['sha'],
      'parents': [head],
    });
    await _json('PATCH', '$base/git/refs/heads/${repo.defaultBranch}',
        body: {'sha': commit['sha']});
    try {
      await setAppTag(repo, true);
    } catch (_) {}
    return commit['sha'] as String;
  }

  Future<void> editRepo(Repo repo, Map<String, dynamic> changes) async {
    await _json('PATCH', '/repos/${repo.owner}/${repo.name}', body: changes);
  }

  Future<void> setAppTag(Repo repo, bool on) async {
    final path = '/repos/${repo.owner}/${repo.name}/topics';
    final j = await _json('GET', path);
    final names = {...(j['names'] as List).cast<String>()};
    on ? names.add(kAppTopic) : names.remove(kAppTopic);
    await _json('PUT', path, body: {'names': names.toList()});
  }

  Future<void> deleteRepo(Repo repo) async {
    await _json('DELETE', '/repos/${repo.owner}/${repo.name}');
  }

  Future<bool> hasSigningFiles(Repo repo) async {
    try {
      final t = await _json('GET',
          '/repos/${repo.owner}/${repo.name}/git/trees/${repo.defaultBranch}?recursive=1');
      final re = RegExp(r'\.(jks|keystore)$|(^|/)key\.properties$');
      return (t['tree'] as List).any((e) => re.hasMatch(e['path'] as String));
    } on GhException catch (e) {
      if (e.status == 409 || e.status == 404) return false; // مشروع فاضي
      rethrow;
    }
  }

  Future<void> deleteFile(Repo repo, String path, String sha,
      {required String message}) async {
    await _json('DELETE',
        '/repos/${repo.owner}/${repo.name}/contents/${Uri.encodeComponent(path).replaceAll('%2F', '/')}',
        body: {'message': message, 'sha': sha});
  }

  Future<List<Workflow>> workflows(Repo repo) async {
    final j = await _json(
        'GET', '/repos/${repo.owner}/${repo.name}/actions/workflows') as Map<String, dynamic>;
    return (j['workflows'] as List? ?? [])
        .map((e) => Workflow(
              (e['id'] as num?)?.toInt() ?? 0,
              e['name'] as String? ?? '',
              e['path'] as String? ?? '',
              e['state'] as String? ?? '',
            ))
        .toList();
  }

  Future<void> dispatch(Repo repo, int workflowId) async {
    final r = await _send(
        'POST', '/repos/${repo.owner}/${repo.name}/actions/workflows/$workflowId/dispatches',
        body: {'ref': repo.defaultBranch});
    if (r.statusCode != 204 && r.statusCode != 201 && r.statusCode != 200) {
      if (r.statusCode == 422) {
        throw GhException(422, 'ملف البناء مش بيدعم التشغيل اليدوي (workflow_dispatch).');
      }
      _fail(r);
    }
  }

  Future<List<GhRun>> runs(Repo repo) async {
    final j = await _json('GET',
            '/repos/${repo.owner}/${repo.name}/actions/runs?per_page=20') as Map<String, dynamic>;
    return (j['workflow_runs'] as List? ?? [])
        .map((e) => GhRun.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<GhRun> run(Repo repo, int id) async {
    final j = await _json('GET', '/repos/${repo.owner}/${repo.name}/actions/runs/$id')
        as Map<String, dynamic>;
    return GhRun.fromJson(j);
  }

  Future<List<GhJob>> jobs(Repo repo, int runId) async {
    final j = await _json(
            'GET', '/repos/${repo.owner}/${repo.name}/actions/runs/$runId/jobs')
        as Map<String, dynamic>;
    return (j['jobs'] as List? ?? []).map((e) {
      final steps = (e['steps'] as List? ?? [])
          .map((s) => GhStep(
                s['name'] as String? ?? '',
                s['status'] as String? ?? '',
                s['conclusion'] as String? ?? '',
                (s['number'] as num?)?.toInt() ?? 0,
              ))
          .toList();
      return GhJob(
        e['name'] as String? ?? '',
        e['status'] as String? ?? '',
        e['conclusion'] as String? ?? '',
        steps,
      );
    }).toList();
  }

  Future<List<GhArtifact>> artifacts(Repo repo, int runId) async {
    final j = await _json(
            'GET', '/repos/${repo.owner}/${repo.name}/actions/runs/$runId/artifacts')
        as Map<String, dynamic>;
    return (j['artifacts'] as List? ?? [])
        .map((e) => GhArtifact(
              (e['id'] as num?)?.toInt() ?? 0,
              e['name'] as String? ?? '',
              (e['size_in_bytes'] as num?)?.toInt() ?? 0,
              e['expired'] as bool? ?? false,
              e['archive_download_url'] as String? ?? '',
            ))
        .toList();
  }

  Future<List<String>> branches(Repo repo) async {
    final j = await _json(
        'GET', '/repos/${repo.owner}/${repo.name}/branches?per_page=100') as List;
    return j.map((e) => (e as Map)['name'] as String? ?? '').where((n) => n.isNotEmpty).toList();
  }

  Future<void> cancelRun(Repo repo, int runId) async {
    final r = await _send(
        'POST', '/repos/${repo.owner}/${repo.name}/actions/runs/$runId/cancel');
    if (r.statusCode != 202 && r.statusCode != 200 && r.statusCode != 204) _fail(r);
  }

  Future<void> deleteRun(Repo repo, int runId) async {
    final r = await _send(
        'DELETE', '/repos/${repo.owner}/${repo.name}/actions/runs/$runId');
    if (r.statusCode != 204 && r.statusCode != 200) _fail(r);
  }

  /// GitHub has no empty folders, so a folder is created by writing a
  /// hidden placeholder file inside it.
  Future<void> createFolder(Repo repo, String path) async {
    final clean = path.replaceAll(RegExp(r'^/+|/+$'), '');
    await putFile(repo, '$clean/.gitkeep', Uint8List(0),
        message: 'إنشاء مجلد $clean');
  }

  /// Downloads a GitHub API URL that redirects to a signed storage URL.
  /// The Authorization header must not be sent to the redirect target.
  Future<Uint8List> _downloadRedirect(String url) async {
    final first = await _send('GET', url);
    if (first.statusCode >= 200 && first.statusCode < 300) {
      return first.bodyBytes;
    }
    if (first.statusCode == 302 || first.statusCode == 301 || first.statusCode == 307) {
      final loc = first.headers['location'];
      if (loc == null) throw GhException(500, 'رابط التنزيل مش موجود.');
      final plain = await http.get(Uri.parse(loc)).timeout(const Duration(minutes: 3));
      if (plain.statusCode >= 200 && plain.statusCode < 300) {
        return plain.bodyBytes;
      }
      throw GhException(plain.statusCode, 'فشل تنزيل الملف (${plain.statusCode}).');
    }
    _fail(first);
  }

  Future<Uint8List> downloadArtifact(Repo repo, GhArtifact artifact) async {
    final url = artifact.archiveUrl.isNotEmpty
        ? artifact.archiveUrl
        : '$base/repos/${repo.owner}/${repo.name}/actions/artifacts/${artifact.id}/zip';
    return _downloadRedirect(url);
  }

  /// تنزيل مع نسبة التقدم الحقيقية.
  Future<Uint8List> downloadArtifactWithProgress(
      Repo repo, GhArtifact artifact, void Function(double) onProgress) async {
    final url = artifact.archiveUrl.isNotEmpty
        ? artifact.archiveUrl
        : '$base/repos/${repo.owner}/${repo.name}/actions/artifacts/${artifact.id}/zip';
    final client = http.Client();
    try {
      final first = http.Request('GET', Uri.parse(url))
        ..followRedirects = false
        ..headers.addAll({
          'Authorization': 'Bearer $token',
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'BuildApp',
        });
      final redirect = await client.send(first).timeout(const Duration(seconds: 60));
      final location = redirect.headers['location'];
      if (location == null) throw GhException(redirect.statusCode, 'فشل التنزيل.');
      // من غير توكن: الرابط ده على سيرفر تخزين تاني.
      final res = await client
          .send(http.Request('GET', Uri.parse(location)))
          .timeout(const Duration(seconds: 60));
      if (res.statusCode != 200) throw GhException(res.statusCode, 'فشل التنزيل.');
      final total = res.contentLength ?? artifact.sizeInBytes;
      final out = BytesBuilder(copy: false);
      await for (final chunk in res.stream.timeout(const Duration(seconds: 60))) {
        out.add(chunk);
        if (total > 0) onProgress((out.length / total).clamp(0.0, 1.0));
      }
      return out.takeBytes();
    } finally {
      client.close();
    }
  }

  Future<Uint8List> downloadSource(Repo repo) => _downloadRedirect(
      '$base/repos/${repo.owner}/${repo.name}/zipball/${repo.defaultBranch}');

  /// Returns the plain text log of a run (GitHub serves a zip of one file per job).
  Future<String> runLog(Repo repo, int runId) async {
    final bytes = await _downloadRedirect(
        '$base/repos/${repo.owner}/${repo.name}/actions/runs/$runId/logs');
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      final buffer = StringBuffer();
      for (final f in archive.files) {
        if (!f.isFile) continue;
        buffer.writeln('== ${f.name} ==');
        final data = f.content as List<int>;
        buffer.writeln(utf8.decode(data, allowMalformed: true));
        buffer.writeln();
      }
      return buffer.toString();
    } catch (_) {
      return utf8.decode(bytes, allowMalformed: true);
    }
  }
}

/// Finds the useful error lines in a GitHub Actions log.
class LogAnalysis {
  LogAnalysis(this.lines, this.summary);
  final List<String> lines;
  final String summary;
}

LogAnalysis analyzeLog(String log) {
  final errorPattern = RegExp(
      r'(error:|error\b|failed|failure|exception|fatal:|exit code [1-9]|cannot find|undefined|unresolved|missing|syntaxerror|compilation failed|build failed|##\[error\])',
      caseSensitive: false);
  final out = <String>[];
  for (final raw in log.split('\n')) {
    final line = raw.replaceAll(RegExp(r'^\S+\s'), '').trimRight();
    if (line.isEmpty) continue;
    if (errorPattern.hasMatch(line) && line.length > 8) {
      if (!out.contains(line)) out.add(line);
      if (out.length >= 25) break;
    }
  }
  if (out.isEmpty) {
    return LogAnalysis(const [], 'مفيش تفاصيل خطأ واضحة في السجل.');
  }
  return LogAnalysis(out, 'أهم ${out.length} سطر فيه خطأ');
}
