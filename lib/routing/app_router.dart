import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/analytics/analytics_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/bill_split/bill_split_screen.dart';
import '../features/bill_split/split_summary_screen.dart';
import '../features/capture/capture_screen.dart';
import '../features/capture/confirm_photo_screen.dart';
import '../features/capture/extraction_review_screen.dart';
import '../features/capture/processing_screen.dart';
import '../features/capture/receipt_mode_screen.dart';
import '../features/detail/receipt_detail_screen.dart';
import '../features/history/history_screen.dart';
import '../features/home/home_screen.dart';
import '../features/manual_entry/manual_entry_screen.dart';
import '../features/notifications/notifications_screen.dart';
import '../features/notifications/shared_expense_detail_screen.dart';
import '../features/profile/account_settings_screen.dart';
import '../features/profile/category_tags_screen.dart';
import '../features/profile/friends_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/review/review_screen.dart';
import '../models/expense_item.dart';
import '../models/receipt.dart';
import '../providers/capture_session_provider.dart';
import 'app_shell.dart';

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/login',
    routes: [
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: '/capture',
        // ?source=gallery comes from the FAB's "Upload a receipt" entry and
        // is carried through the mode chooser so the picker opens on the
        // gallery rather than the camera.
        builder: (context, state) => ReceiptModeScreen(
          source: state.uri.queryParameters['source'],
        ),
      ),
      GoRoute(
        path: '/capture/camera',
        builder: (context, state) => CaptureScreen(
          addingPage: state.extra == true,
          source: state.uri.queryParameters['source'],
        ),
      ),
      GoRoute(
        path: '/capture/confirm',
        builder: (context, state) => const ConfirmPhotoScreen(),
      ),
      GoRoute(
        path: '/capture/processing',
        builder: (context, state) {
          final extra = state.extra;
          if (extra is ExtractionDraft) {
            return ProcessingScreen(stage: ProcessingStage.categorizing, draft: extra);
          }
          final session = extra as CaptureSession;
          return ProcessingScreen(
            stage: ProcessingStage.extracting,
            sampleIds: session.sampleIds,
            mode: session.mode,
            imagePaths: session.imagePaths,
          );
        },
      ),
      GoRoute(
        path: '/capture/extraction-review',
        builder: (context, state) =>
            ExtractionReviewScreen(draft: state.extra as ExtractionDraft),
      ),
      GoRoute(
        path: '/review/:receiptId',
        builder: (context, state) =>
            ReviewScreen(receiptId: state.pathParameters['receiptId']!),
      ),
      GoRoute(
        path: '/manual-entry',
        builder: (context, state) =>
            ManualEntryScreen(existing: state.extra as ExpenseItem?),
      ),
      GoRoute(
        path: '/receipt/:id',
        builder: (context, state) =>
            ReceiptDetailScreen(receiptId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/bill-split/:receiptId',
        builder: (context, state) =>
            BillSplitScreen(receiptId: state.pathParameters['receiptId']!),
      ),
      GoRoute(
        path: '/bill-split/summary/:splitId',
        builder: (context, state) =>
            SplitSummaryScreen(splitId: state.pathParameters['splitId']!),
      ),
      GoRoute(path: '/notifications', builder: (context, state) => const NotificationsScreen()),
      GoRoute(
        path: '/notifications/assignment/:assignmentId',
        builder: (context, state) => SharedExpenseDetailScreen(
          assignmentId: state.pathParameters['assignmentId']!,
        ),
      ),
      GoRoute(path: '/profile/friends', builder: (context, state) => const FriendsScreen()),
      GoRoute(
          path: '/profile/categories', builder: (context, state) => const CategoryTagsScreen()),
      GoRoute(
          path: '/profile/settings', builder: (context, state) => const AccountSettingsScreen()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(path: '/home', builder: (context, state) => const HomeScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/history', builder: (context, state) => const HistoryScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/analytics', builder: (context, state) => const AnalyticsScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/profile', builder: (context, state) => const ProfileScreen()),
          ]),
        ],
      ),
    ],
  );
});
