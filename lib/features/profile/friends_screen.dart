import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/api_exception.dart';
import '../../models/friend.dart';
import '../../providers/repository_providers.dart';
import '../../theme/app_palette.dart';

/// Friends are a shortlist for sharing, never a gate on it: anyone with a
/// MyCents account can be assigned an item by email. Adding someone here just
/// saves typing their address next time.
class FriendsScreen extends ConsumerStatefulWidget {
  const FriendsScreen({super.key});

  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> {
  late Future<List<Friend>> _friends;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _friends = ref.read(repositoryProvider).getFriends();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _add() async {
    final email = await showDialog<String>(
      context: context,
      builder: (_) => const _AddFriendDialog(),
    );
    if (email == null || email.isEmpty) return;

    try {
      final friend = await ref.read(repositoryProvider).addFriend(email);
      setState(_reload);
      _snack('${friend.displayName} added.');
    } on ApiException catch (e) {
      // 404 means the address has no MyCents account. Say that plainly —
      // there is nobody to share with until they sign in once.
      _snack(e.isNotFound
          ? '$email has no MyCents account yet. Ask them to sign in first.'
          : e.userMessage);
    } catch (_) {
      _snack('Could not add that friend.');
    }
  }

  Future<void> _remove(Friend friend) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove friend?'),
        content: Text(
          '${friend.displayName} will be removed from your list. '
          'Expenses you have already shared are not affected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    // Removal addresses the FRIENDSHIP row, not the person.
    final id = friend.friendshipId ?? friend.id;
    try {
      await ref.read(repositoryProvider).removeFriend(id);
      setState(_reload);
      _snack('${friend.displayName} removed.');
    } on ApiException catch (e) {
      _snack(e.userMessage);
    } catch (_) {
      _snack('Could not remove that friend.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Friends')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add friend'),
      ),
      body: FutureBuilder<List<Friend>>(
        future: _friends,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _Message(
              icon: Icons.cloud_off,
              title: "Couldn't load friends",
              body: snapshot.error is ApiException
                  ? (snapshot.error as ApiException).userMessage
                  : 'Please try again.',
              action: TextButton(
                onPressed: () => setState(_reload),
                child: const Text('Retry'),
              ),
            );
          }

          final friends = snapshot.data ?? const <Friend>[];
          if (friends.isEmpty) {
            return const _Message(
              icon: Icons.group_outlined,
              title: 'No friends yet',
              body: 'Add someone by their email to split bills with them. '
                  'They need a MyCents account first.',
            );
          }

          return RefreshIndicator(
            onRefresh: () async => setState(_reload),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
              itemCount: friends.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final f = friends[i];
                final initial =
                    f.displayName.isEmpty ? '?' : f.displayName[0].toUpperCase();
                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.palette.surface,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(child: Text(initial)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(f.displayName,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)),
                            Text(
                              f.email,
                              style: TextStyle(
                                  color: context.palette.textSecondary,
                                  fontSize: 12.5),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove',
                        icon: Icon(Icons.person_remove_outlined,
                            color: context.palette.textSecondary),
                        onPressed: () => _remove(f),
                      ),
                    ],
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _AddFriendDialog extends StatefulWidget {
  const _AddFriendDialog();

  @override
  State<_AddFriendDialog> createState() => _AddFriendDialogState();
}

class _AddFriendDialogState extends State<_AddFriendDialog> {
  final _controller = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add a friend'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _controller,
          autofocus: true,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(
            labelText: 'Email',
            hintText: 'name@example.com',
            helperText: 'Email is how people find each other in MyCents.',
          ),
          validator: (value) {
            final text = (value ?? '').trim();
            if (text.isEmpty) return 'Enter an email address.';
            // Exact-email lookup only: display names are not unique, and a
            // directory that answered names would let anyone enumerate users.
            if (!text.contains('@') || text.startsWith('@') ||
                text.endsWith('@')) {
              return 'Enter a full email address.';
            }
            return null;
          },
          onFieldSubmitted: (_) => _submit(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Add')),
      ],
    );
  }

  void _submit() {
    if (_formKey.currentState?.validate() ?? false) {
      Navigator.pop(context, _controller.text.trim());
    }
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    required this.body,
    this.action,
  });

  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: context.palette.textSecondary),
            const SizedBox(height: 16),
            Text(title,
                style: const TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: context.palette.textSecondary, fontSize: 13.5, height: 1.4),
            ),
            if (action != null) ...[const SizedBox(height: 12), action!],
          ],
        ),
      ),
    );
  }
}
