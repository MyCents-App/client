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

  /// Pull to refresh: the list otherwise only reloads on a push that arrives
  /// while the app is open, a return to the app, or the user's own changes.
  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(notificationsAllowedProvider);
    ref.invalidate(notificationsProvider);
    await ref.read(notificationsProvider.future);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notificationsAsync = ref.watch(notificationsProvider);
    // Null while checking or when it cannot be checked: no banner then.
    final allowed = ref.watch(notificationsAllowedProvider).valueOrNull;

    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: Column(
        children: [
          if (allowed == false) const _NotificationsOffBanner(),
          Expanded(
            child: notificationsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, st) => Center(child: Text('Error: $e')),
              data: (notifications) {
                if (notifications.isEmpty) {
                  return RefreshIndicator(
                    onRefresh: () => _refresh(ref),
                    // A scrollable, or there is nothing to pull.
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 160),
                        Center(
                          child: Text(
                            'No notifications yet.',
                            style: TextStyle(
                              color: context.palette.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }
                return RefreshIndicator(
                  onRefresh: () => _refresh(ref),
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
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
                                  color: context.palette.primary.withValues(
                                    alpha: 0.2,
                                  ),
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
                                context.push(
                                  '/notifications/assignment/${n.assignmentId}',
                                );
                              }
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  Icon(
                                    _iconFor(n.type),
                                    color: context.palette.primary,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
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
                                            color:
                                                context.palette.textSecondary,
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
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown while the phone blocks MyCents' notifications — most often a
/// "Don't allow" tapped at the first prompt, which Android never asks again.
/// The list still works; only the phone's tray stays empty.
class _NotificationsOffBanner extends StatelessWidget {
  const _NotificationsOffBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.palette.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.notifications_off_outlined,
            color: context.palette.primary,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Notifications are turned off for MyCents, so new ones only '
              'appear here. To get them on your phone, open Settings → Apps '
              '→ MyCents → Notifications and allow them.',
              style: TextStyle(
                fontSize: 13,
                color: context.palette.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
