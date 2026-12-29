import 'dart:typed_data';

import 'package:archive/archive.dart' as arc;

import 'github.dart';

/// Canned data used only for the web preview build (screenshots), never in
/// the Android app: the Android app always talks to the real GitHub API.
class DemoGithubApi extends GithubApi {
  DemoGithubApi() : super('demo-token');

  @override
  Future<GhUser> me() async =>
      GhUser('hamadacapoo1', 'Mohamed Glal', '');

  @override
  Future<List<Repo>> repos({int page = 1}) async {
    if (page > 1) return [];
    return [
      Repo(
        owner: 'hamadacapoo1',
        name: 'al-hasba-calculator',
        fullName: 'hamadacapoo1/al-hasba-calculator',
        private: true,
        defaultBranch: 'main',
        updatedAt: '2026-12-22T18:10:00Z',
        description: 'آلة حاسبة عربية',
        language: 'Dart',
      ),
      Repo(
        owner: 'hamadacapoo1',
        name: 'my-notes-app',
        fullName: 'hamadacapoo1/my-notes-app',
        private: true,
        defaultBranch: 'main',
        updatedAt: '2026-12-20T09:30:00Z',
        description: 'تطبيق ملاحظات',
        language: 'Dart',
      ),
      Repo(
        owner: 'hamadacapoo1',
        name: 'tasks',
        fullName: 'hamadacapoo1/tasks',
        private: false,
        defaultBranch: 'main',
        updatedAt: '2026-12-11T12:00:00Z',
        description: '',
        language: 'Kotlin',
      ),
    ];
  }

  @override
  Future<List<TreeEntry>> tree(Repo repo, {String? ref}) async => [
        TreeEntry('lib', 'tree', 0),
        TreeEntry('lib/main.dart', 'blob', 4210),
        TreeEntry('lib/screens', 'tree', 0),
        TreeEntry('lib/screens/home.dart', 'blob', 8100),
        TreeEntry('android', 'tree', 0),
        TreeEntry('.github/workflows', 'tree', 0),
        TreeEntry('.github/workflows/build.yml', 'blob', 940),
        TreeEntry('pubspec.yaml', 'blob', 620),
        TreeEntry('README.md', 'blob', 310),
      ];

  @override
  Future<FileContent> file(Repo repo, String path, {String? ref}) async => FileContent(
        path,
        'demo-sha',
        Uint8List.fromList(
          'name: build\non:\n  workflow_dispatch:\njobs:\n  build:\n    runs-on: ubuntu-latest\n'
                  '    steps:\n      - uses: actions/checkout@v4\n'
                  '      - uses: actions/setup-java@v4\n      - run: ./gradlew assembleRelease\n'
          .codeUnits,
        ),
      );

  @override
  Future<List<Workflow>> workflows(Repo repo) async => [
        Workflow(1, 'Android Build', '.github/workflows/build.yml', 'active'),
      ];

  @override
  Future<List<GhRun>> runs(Repo repo) async => [
        GhRun.fromJson({
          'id': 901,
          'name': 'Android Build',
          'status': 'in_progress',
          'conclusion': '',
          'run_number': 14,
          'head_branch': 'main',
          'event': 'workflow_dispatch',
          'created_at': '2026-12-24T00:40:00Z',
        }),
        GhRun.fromJson({
          'id': 900,
          'name': 'Android Build',
          'status': 'completed',
          'conclusion': 'success',
          'run_number': 13,
          'head_branch': 'main',
          'event': 'workflow_dispatch',
          'created_at': '2026-12-23T21:05:00Z',
        }),
        GhRun.fromJson({
          'id': 899,
          'name': 'Android Build',
          'status': 'completed',
          'conclusion': 'failure',
          'run_number': 12,
          'head_branch': 'main',
          'event': 'workflow_dispatch',
          'created_at': '2026-12-23T19:22:00Z',
        }),
      ];

  @override
  Future<GhRun> run(Repo repo, int id) async => GhRun.fromJson({
        'id': id,
        'name': 'Android Build',
        'status': 'in_progress',
        'conclusion': '',
        'run_number': 14,
        'head_branch': 'main',
        'created_at': '2026-12-24T00:40:00Z',
      });

  @override
  Future<List<GhJob>> jobs(Repo repo, int runId) async => [
        GhJob('build', 'in_progress', '', [
          GhStep('Set up job', 'completed', 'success', 1),
          GhStep('Checkout', 'completed', 'success', 2),
          GhStep('Set up Java', 'completed', 'success', 3),
          GhStep('Build APK', 'in_progress', '', 4),
          GhStep('Upload artifact', 'queued', '', 5),
        ]),
      ];

  @override
  Future<List<GhArtifact>> artifacts(Repo repo, int runId) async => [
        GhArtifact(1, 'app-release', 18400000, false, ''),
      ];

  @override
  Future<List<String>> branches(Repo repo) async => ['main', 'dev'];

  @override
  Future<void> cancelRun(Repo repo, int runId) async {}

  @override
  Future<void> deleteRun(Repo repo, int runId) async {}

  @override
  Future<void> createFolder(Repo repo, String path) async {}

  @override
  Future<String> runLog(Repo repo, int runId) async =>
      '== build ==\n> Task :app:assembleRelease\nerror: cannot find symbol class Home\nBUILD FAILED\n';

  @override
  Future<Uint8List> downloadArtifact(Repo repo, GhArtifact artifact) async {
    final archive = arc.Archive();
    final bytes = Uint8List.fromList(List<int>.filled(2048, 0));
    archive.addFile(arc.ArchiveFile('app-release.apk', bytes.length, bytes));
    final data = arc.ZipEncoder().encode(archive);
    return Uint8List.fromList(data);
  }
}
