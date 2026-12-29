import 'package:flutter/material.dart';

String statusLabel(String status, String conclusion) {
  if (status == 'queued' || status == 'waiting' || status == 'pending') {
    return 'في الانتظار';
  }
  if (status == 'in_progress' || status == 'requested') {
    return 'جاري التنفيذ';
  }
  switch (conclusion) {
    case 'success':
      return 'نجح';
    case 'failure':
    case 'timed_out':
      return 'فشل';
    case 'cancelled':
      return 'اتلغى';
    case 'skipped':
      return 'اتخطى';
    case 'action_required':
      return 'محتاج تدخل';
    case '':
      return status.isEmpty ? 'غير معروف' : status;
    default:
      return conclusion;
  }
}

Color statusColor(String status, String conclusion) {
  if (status == 'in_progress') return const Color(0xFF1565C0);
  if (status == 'queued' || status == 'waiting') return const Color(0xFF6D4C41);
  switch (conclusion) {
    case 'success':
      return const Color(0xFF2E7D32);
    case 'failure':
    case 'timed_out':
      return const Color(0xFFC62828);
    case 'cancelled':
    case 'skipped':
      return const Color(0xFF616161);
    default:
      return const Color(0xFF6D4C41);
  }
}

String timeAgo(String iso) {
  if (iso.isEmpty) return '';
  final d = DateTime.tryParse(iso);
  if (d == null) return '';
  final diff = DateTime.now().toUtc().difference(d.toUtc());
  if (diff.inMinutes < 1) return 'الآن';
  if (diff.inMinutes < 60) return 'من ${diff.inMinutes} دقيقة';
  if (diff.inHours < 24) return 'من ${diff.inHours} ساعة';
  if (diff.inDays < 30) return 'من ${diff.inDays} يوم';
  final local = d.toLocal();
  return '${local.year}/${local.month.toString().padLeft(2, '0')}/${local.day.toString().padLeft(2, '0')}';
}

String sizeLabel(int bytes) {
  if (bytes < 1024) return '$bytes بايت';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} كيلو';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} ميجا';
}

void showError(BuildContext context, Object error) {
  final text = error.toString().replaceFirst('GhException: ', '');
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(text),
    backgroundColor: const Color(0xFFC62828),
    behavior: SnackBarBehavior.floating,
  ));
}

void showInfo(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(text),
    behavior: SnackBarBehavior.floating,
  ));
}

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status, required this.conclusion});
  final String status;
  final String conclusion;

  @override
  Widget build(BuildContext context) {
    final color = statusColor(status, conclusion);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        statusLabel(status, conclusion),
        style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.subtitle});
  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 16),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            if (subtitle != null) ...[
              const SizedBox(height: 8),
              Text(subtitle!,
                  textAlign: TextAlign.center,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(color: Theme.of(context).colorScheme.outline)),
            ],
          ],
        ),
      ),
    );
  }
}
