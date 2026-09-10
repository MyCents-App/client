import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_palette.dart';

class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  void _openCaptureMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        margin: const EdgeInsets.all(12),
        child: Material(
          color: context.palette.surface,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: Icon(
                      Icons.document_scanner,
                      color: context.palette.primary,
                    ),
                    title: const Text('Scan receipt'),
                    subtitle: const Text(
                      'Snap a photo and let MyCents extract items',
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      context.push('/capture');
                    },
                  ),
                  ListTile(
                    leading: Icon(
                      Icons.file_upload_outlined,
                      color: context.palette.primary,
                    ),
                    title: const Text('Upload a receipt'),
                    subtitle: const Text(
                      'Pick a photo you already have',
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      // Same capture flow, opening the gallery instead of the
                      // camera. It is the third way in alongside scanning and
                      // typing, and it was previously buried behind a button
                      // on the capture screen.
                      context.push('/capture?source=gallery');
                    },
                  ),
                  ListTile(
                    leading: Icon(
                      Icons.edit_note,
                      color: context.palette.primary,
                    ),
                    title: const Text('Add manually'),
                    subtitle: const Text('Type in an expense yourself'),
                    onTap: () {
                      Navigator.pop(ctx);
                      context.push('/manual-entry');
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: navigationShell,
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openCaptureMenu(context),
        shape: const CircleBorder(),
        child: const Icon(Icons.add, size: 30),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 8,
        color: context.palette.surface,
        padding: EdgeInsets.zero,
        child: SizedBox(
          height: 62,
          child: Row(
            children: [
              _NavItem(
                icon: Icons.home_rounded,
                label: 'Home',
                selected: navigationShell.currentIndex == 0,
                onTap: () => navigationShell.goBranch(0),
              ),
              _NavItem(
                icon: Icons.receipt_long_rounded,
                label: 'History',
                selected: navigationShell.currentIndex == 1,
                onTap: () => navigationShell.goBranch(1),
              ),
              const Spacer(),
              _NavItem(
                icon: Icons.pie_chart_rounded,
                label: 'Analytics',
                selected: navigationShell.currentIndex == 2,
                onTap: () => navigationShell.goBranch(2),
              ),
              _NavItem(
                icon: Icons.person_rounded,
                label: 'Profile',
                selected: navigationShell.currentIndex == 3,
                onTap: () => navigationShell.goBranch(3),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? context.palette.primary : context.palette.textSecondary;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
