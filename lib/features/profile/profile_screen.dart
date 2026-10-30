import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/repository_providers.dart';
import '../../theme/app_palette.dart';
import '../../widgets/app_card.dart';
import '../../widgets/theme_toggle_button.dart';
import '../../widgets/formatters.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _editBudget(BuildContext context, WidgetRef ref, double current) async {
    final controller = TextEditingController(text: current.toStringAsFixed(0));
    final result = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Monthly budget'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(prefixText: '฿ '),
          autofocus: true,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, double.tryParse(controller.text)),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result != null && result > 0) {
      await ref.read(repositoryProvider).updateBudget(result);
      final updated = ref.read(repositoryProvider).currentUser;
      ref.read(currentUserProvider.notifier).state = updated;
    }
  }

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    // First: unregistering is an authenticated call, so after the sign-out
    // below it could not be made and this phone would keep getting the
    // account's pushes.
    await ref.read(pushServiceProvider).unregister(ref.read(repositoryProvider));
    // The key is the person's, not the phone's: the next account to sign in
    // here must not scan on this one's quota.
    await ref.read(geminiKeyStoreProvider).clear();
    await ref.read(authServiceProvider).signOut();
    await ref.read(repositoryProvider).logout();
    ref.read(currentUserProvider.notifier).state = null;
    // Not optional: the cached expense/receipt/notification reads outlive the
    // widget tree, so without this the next account to sign in sees this
    // one's history until something else happens to bump the revision.
    resetSessionCaches(ref);
    if (context.mounted) context.go('/login');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AppCard(
            child: Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: context.palette.primary.withValues(alpha: 0.15),
                  child: Text(
                    (user?.displayName.isNotEmpty == true ? user!.displayName[0] : '?').toUpperCase(),
                    style: TextStyle(
                        color: context.palette.primary, fontSize: 22, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(user?.displayName ?? '',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      const SizedBox(height: 2),
                      Text(user?.email ?? '',
                          style: TextStyle(color: context.palette.textSecondary, fontSize: 13)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _section(context, 'Budget'),
          AppCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: Icon(Icons.savings_outlined, color: context.palette.primary),
              title: const Text('Monthly budget'),
              subtitle: Text(Formatters.currency(user?.monthlyBudget ?? 0)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _editBudget(context, ref, user?.monthlyBudget ?? 0),
            ),
          ),
          const SizedBox(height: 20),
          _section(context, 'Social & Settings'),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: Icon(Icons.people_outline, color: context.palette.primary),
                  title: const Text('Friends'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/profile/friends'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.notifications_none, color: context.palette.primary),
                  title: const Text('Notifications'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/notifications'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.label_outline, color: context.palette.primary),
                  title: const Text('Category tags'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/profile/categories'),
                ),
                const Divider(height: 1),
                const AppearanceTile(),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.settings_outlined, color: context.palette.primary),
                  title: const Text('Account settings'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/profile/settings'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          OutlinedButton.icon(
            onPressed: () => _logout(context, ref),
            icon: Icon(Icons.logout, color: context.palette.error),
            label: Text('Log Out', style: TextStyle(color: context.palette.error)),
            style: OutlinedButton.styleFrom(side: BorderSide(color: context.palette.error)),
          ),
        ],
      ),
    );
  }

  Widget _section(BuildContext context, String title) => Padding(
        padding: const EdgeInsets.only(bottom: 8, left: 4),
        child: Text(title,
            style: TextStyle(
                fontWeight: FontWeight.w700, fontSize: 13, color: context.palette.textSecondary)),
      );
}
