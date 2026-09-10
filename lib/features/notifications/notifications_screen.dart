import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/app_notification.dart';
import '../../providers/data_providers.dart';
import '../../providers/repository_providers.dart';
import '../../theme/app_palette.dart';
import '../../widgets/formatters.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  IconData _iconFor(NotificationType type) => switch (type) {
    NotificationType.splitCreated => Icons.call_split,
    NotificationType.splitAccepted => Icons.check_circle_outline,
    NotificationType.splitRejected => Icons.cancel_outlined,
    NotificationType.splitRejectedOnce => Icons.report_gmailerrorred_outlined,
    NotificationType.splitInsisted => Icons.replay,
    NotificationType.splitSettled => Icons.task_alt,
    NotificationType.splitUnresolved => Icons.remove_circle_outline,
    NotificationType.friendRequest => Icons.person_add_alt,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notificationsAsync = ref.watch(notificationsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: notificationsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, st) => Center(child: Text('Error: $e')),
        data: (notifications) {
          if (notifications.isEmpty) {
            return Center(
              child: Text(
                'No notifications yet.',
                style: TextStyle(color: context.palette.textSecondary),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: notifications.length,
            separatorBuilder: (_, index) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final n = notifications[i];
              return Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: n.isRead
                      ? null
                      : Border.all(
                          color: context.palette.primary.withValues(alpha: 0.2),
                        ),
                ),
                child: Material(
                  color: n.isRead
                      ? context.palette.surface
                      : context.palette.primary.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () async {
                      if (!n.isRead) {
                        await ref
                            .read(repositoryProvider)
                            .markNotificationRead(n.id);
                        ref.read(dataRevisionProvider.notifier).state++;
                      }
                      if (n.assignmentId != null && context.mounted) {
                        context.push('/notifications/assignment/${n.assignmentId}');
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Icon(_iconFor(n.type), color: context.palette.primary),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  n.text,
                                  style: TextStyle(
                                    fontWeight: n.isRead
                                        ? FontWeight.w500
                                        : FontWeight.w700,
                                    fontSize: 13.5,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  Formatters.dateTime(n.createdAt),
                                  style: TextStyle(
                                    color: context.palette.textSecondary,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!n.isRead)
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: context.palette.primary,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
