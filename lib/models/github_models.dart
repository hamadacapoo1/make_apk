class GitHubUser {
  final String login;
  final String name;
  final String avatarUrl;

  GitHubUser({
    required this.login,
    required this.name,
    required this.avatarUrl,
  });

  factory GitHubUser.fromJson(Map<String, dynamic> json) {
    return GitHubUser(
      login: json['login'] ?? '',
      name: json['name'] ?? json['login'] ?? '',
      avatarUrl: json['avatar_url'] ?? '',
    );
  }
}

class GitHubRepo {
  final String name;
  final String fullName;
  final bool isPrivate;
  final String defaultBranch;
  final DateTime updatedAt;
  final String htmlUrl;

  GitHubRepo({
    required this.name,
    required this.fullName,
    required this.isPrivate,
    required this.defaultBranch,
    required this.updatedAt,
    required this.htmlUrl,
  });

  factory GitHubRepo.fromJson(Map<String, dynamic> json) {
    return GitHubRepo(
      name: json['name'] ?? '',
      fullName: json['full_name'] ?? '',
      isPrivate: json['private'] ?? false,
      defaultBranch: json['default_branch'] ?? 'main',
      updatedAt: DateTime.tryParse(json['updated_at'] ?? '') ?? DateTime.now(),
      htmlUrl: json['html_url'] ?? '',
    );
  }
}

class WorkflowRun {
  final int id;
  final String name;
  final String status;
  final String? conclusion;
  final String headSha;
  final String htmlUrl;
  final DateTime createdAt;

  WorkflowRun({
    required this.id,
    required this.name,
    required this.status,
    this.conclusion,
    required this.headSha,
    required this.htmlUrl,
    required this.createdAt,
  });

  bool get isSuccess => status == 'completed' && conclusion == 'success';
  bool get isFailure => status == 'completed' && conclusion != 'success';
  bool get isRunning => status != 'completed';

  String get shortSha => headSha.length >= 6 ? headSha.substring(0, 6) : headSha;

  factory WorkflowRun.fromJson(Map<String, dynamic> json) {
    return WorkflowRun(
      id: json['id'] ?? 0,
      name: json['name'] ?? 'Build',
      status: json['status'] ?? '',
      conclusion: json['conclusion'],
      headSha: json['head_sha'] ?? '',
      htmlUrl: json['html_url'] ?? '',
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
    );
  }
}

class RepoContentItem {
  final String name;
  final String path;
  final String type; // 'dir' or 'file'
  final int size;
  final String sha;

  RepoContentItem({
    required this.name,
    required this.path,
    required this.type,
    required this.size,
    required this.sha,
  });

  bool get isDir => type == 'dir';

  factory RepoContentItem.fromJson(Map<String, dynamic> json) {
    return RepoContentItem(
      name: json['name'] ?? '',
      path: json['path'] ?? '',
      type: json['type'] ?? 'file',
      size: json['size'] ?? 0,
      sha: json['sha'] ?? '',
    );
  }
}

String timeAgoArabic(DateTime date, bool isArabic) {
  final diff = DateTime.now().difference(date);
  if (diff.inMinutes < 1) return isArabic ? 'الآن' : 'Just now';
  if (diff.inMinutes < 60) {
    return isArabic ? 'قبل ${diff.inMinutes} دقيقة' : '${diff.inMinutes}m ago';
  }
  if (diff.inHours < 24) {
    return isArabic ? 'قبل ${diff.inHours} ساعة' : '${diff.inHours}h ago';
  }
  return isArabic ? 'قبل ${diff.inDays} يوم' : '${diff.inDays}d ago';
}
