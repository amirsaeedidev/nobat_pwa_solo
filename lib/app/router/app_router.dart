import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_palette.dart';
import 'app_transitions.dart';
import '../../data/mock/app_database.dart';
import '../../core/responsive/app_shell.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/badges.dart';
import '../../features/activity_logs/presentation/pages/activity_logs_page.dart';
import '../../features/appointments/presentation/pages/appointment_details_page.dart';
import '../../features/appointments/presentation/pages/appointment_form_page.dart';
import '../../features/appointments/presentation/pages/appointments_page.dart';
import '../../features/appointments/presentation/pages/appointment_receipts_page.dart';
import '../../features/calendar/presentation/pages/calendar_page.dart';
import '../../features/customers/presentation/pages/customer_form_page.dart';
import '../../features/customers/presentation/pages/customer_profile_page.dart';
import '../../features/customers/presentation/pages/customers_page.dart';
import '../../features/dashboard/presentation/pages/dashboard_page.dart';
import '../../features/reports/presentation/pages/reports_page.dart';
import '../../features/search/presentation/pages/global_search_page.dart';
import '../../data/repositories/global_search_repository.dart';
import '../../features/services/presentation/pages/service_form_page.dart';
import '../../features/services/presentation/pages/service_details_page.dart';
import '../../features/services/presentation/pages/services_page.dart';
import '../../features/settings/presentation/pages/advanced_settings_page.dart';
import '../../features/settings/presentation/pages/appearance_settings_page.dart';
import '../../features/settings/presentation/pages/booking_rules_page.dart';
import '../../features/settings/presentation/pages/business_settings_page.dart';
import '../../features/settings/presentation/pages/business_gallery_page.dart';
import '../../features/settings/presentation/pages/location_settings_page.dart';
import '../../features/settings/presentation/pages/notifications_page.dart';
import '../../features/settings/presentation/pages/public_link_page.dart';
import '../../features/settings/presentation/pages/settings_page.dart';
import '../../features/sms/presentation/pages/sms_monitor_page.dart';
import '../../features/sms/presentation/pages/sms_settings_page.dart';
import '../../features/sms/presentation/pages/sms_templates_page.dart';

final GlobalKey<NavigatorState> _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// مسیرهای برنامه؛ ناوبری مستقل از منطق کسب‌وکار.
GoRouter buildRouter(AppDatabase database) {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/dashboard',
    refreshListenable: database,
    redirect: (context, state) => database.canOpenRoute(state.uri.path) ? null : '/access-denied',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => AppShell(
          navigationShell: navigationShell,
          location: state.uri.path,
        ),
        branches: [
          // Dashboard branch also owns global search so the app shell stays visible.
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/dashboard',
              pageBuilder: (context, state) => const NoTransitionPage(child: DashboardPage()),
            ),
            GoRoute(
              path: '/search',
              pageBuilder: (context, state) => appTransitionPage(
                key: state.pageKey,
                child: const GlobalSearchPage(),
                style: AppTransitionStyle.fadeScale,
              ),
              routes: [
                GoRoute(
                  path: 'result',
                  pageBuilder: (context, state) {
                    final result = state.extra;
                    return appTransitionPage(
                      key: state.pageKey,
                      child: result is GlobalSearchResult
                          ? GlobalSearchResultDetailsPage(result: result)
                          : const GlobalSearchPage(),
                      style: AppTransitionStyle.hierarchy,
                    );
                  },
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/appointments',
              pageBuilder: (context, state) => const NoTransitionPage(child: AppointmentsPage()),
              routes: [
                GoRoute(
                  path: 'new',
                  pageBuilder: (context, state) => appTransitionPage(
                    key: state.pageKey,
                    child: const AppointmentFormPage(),
                    style: AppTransitionStyle.sharedAxis,
                  ),
                ),
                GoRoute(
                  path: 'receipts',
                  pageBuilder: (context, state) => appTransitionPage(
                    key: state.pageKey,
                    child: const AppointmentReceiptsPage(),
                    style: AppTransitionStyle.hierarchy,
                  ),
                ),
                GoRoute(
                  path: ':id',
                  pageBuilder: (context, state) => appTransitionPage(
                    key: state.pageKey,
                    child: AppointmentDetailsPage(appointmentId: state.pathParameters['id']!),
                    style: AppTransitionStyle.hierarchy,
                  ),
                  routes: [
                    GoRoute(
                      path: 'edit',
                      pageBuilder: (context, state) => appTransitionPage(
                        key: state.pageKey,
                        child: AppointmentFormPage(appointmentId: state.pathParameters['id']),
                        style: AppTransitionStyle.sharedAxis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/calendar', pageBuilder: (context, state) => const NoTransitionPage(child: CalendarPage())),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/customers',
              pageBuilder: (context, state) => const NoTransitionPage(child: CustomersPage()),
              routes: [
                GoRoute(
                  path: 'new',
                  pageBuilder: (context, state) => appTransitionPage(
                    key: state.pageKey,
                    child: const CustomerFormPage(),
                    style: AppTransitionStyle.sharedAxis,
                  ),
                ),
                GoRoute(
                  path: ':id',
                  pageBuilder: (context, state) => appTransitionPage(
                    key: state.pageKey,
                    child: CustomerProfilePage(customerId: state.pathParameters['id']!),
                    style: AppTransitionStyle.hierarchy,
                  ),
                  routes: [
                    GoRoute(
                      path: 'edit',
                      pageBuilder: (context, state) => appTransitionPage(
                        key: state.pageKey,
                        child: CustomerFormPage(customerId: state.pathParameters['id']),
                        style: AppTransitionStyle.sharedAxis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/services',
              pageBuilder: (context, state) => const NoTransitionPage(child: ServicesPage()),
              routes: [
                GoRoute(
                  path: 'new',
                  pageBuilder: (context, state) => appTransitionPage(
                    key: state.pageKey,
                    child: const ServiceFormPage(),
                    style: AppTransitionStyle.sharedAxis,
                  ),
                ),
                GoRoute(
                  path: ':id',
                  pageBuilder: (context, state) => appTransitionPage(
                    key: state.pageKey,
                    child: ServiceDetailsPage(serviceId: state.pathParameters['id']!),
                    style: AppTransitionStyle.hierarchy,
                  ),
                  routes: [
                    GoRoute(
                      path: 'edit',
                      pageBuilder: (context, state) => appTransitionPage(
                        key: state.pageKey,
                        child: ServiceFormPage(serviceId: state.pathParameters['id']),
                        style: AppTransitionStyle.sharedAxis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/sms',
              pageBuilder: (context, state) => const NoTransitionPage(child: SmsMonitorPage()),
              routes: [
                GoRoute(
                  path: 'settings',
                  pageBuilder: (context, state) => appTransitionPage(
                    key: state.pageKey,
                    child: const SmsSettingsPage(),
                    style: AppTransitionStyle.hierarchy,
                  ),
                ),
                GoRoute(
                  path: 'templates',
                  pageBuilder: (context, state) => appTransitionPage(
                    key: state.pageKey,
                    child: const SmsTemplatesPage(),
                    style: AppTransitionStyle.hierarchy,
                  ),
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/reports', pageBuilder: (context, state) => const NoTransitionPage(child: ReportsPage())),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/activity', pageBuilder: (context, state) => const NoTransitionPage(child: ActivityLogsPage())),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/settings',
              pageBuilder: (context, state) => const NoTransitionPage(child: SettingsPage()),
              routes: [
                GoRoute(path: 'business', pageBuilder: (context, state) => appTransitionPage(key: state.pageKey, child: const BusinessSettingsPage())),
                GoRoute(path: 'gallery', pageBuilder: (context, state) => appTransitionPage(key: state.pageKey, child: const BusinessGalleryPage())),
                GoRoute(path: 'hours', pageBuilder: (context, state) => appTransitionPage(key: state.pageKey, child: const AdvancedSettingsPage())),
                GoRoute(path: 'rules', pageBuilder: (context, state) => appTransitionPage(key: state.pageKey, child: const BookingRulesPage())),
                GoRoute(path: 'location', pageBuilder: (context, state) => appTransitionPage(key: state.pageKey, child: const LocationSettingsPage())),
                GoRoute(path: 'appearance', pageBuilder: (context, state) => appTransitionPage(key: state.pageKey, child: const AppearanceSettingsPage())),
                GoRoute(path: 'notifications', pageBuilder: (context, state) => appTransitionPage(key: state.pageKey, child: const NotificationsPage())),
                GoRoute(path: 'link', pageBuilder: (context, state) => appTransitionPage(key: state.pageKey, child: const PublicLinkPage())),
              ],
            ),
            GoRoute(
              path: '/book',
              pageBuilder: (context, state) => appTransitionPage(
                key: state.pageKey,
                child: const PublicLinkPage(),
                style: AppTransitionStyle.hierarchy,
              ),
            ),
          ]),
        ],
      ),
      GoRoute(
        path: '/access-denied',
        builder: (context, state) => Scaffold(
          backgroundColor: context.pal.background,
          body: Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(padding: const EdgeInsets.all(24), child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline_rounded, size: 58, color: context.pal.primaryBright),
                const SizedBox(height: 16),
                Text('دسترسی به این بخش مجاز نیست', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: context.pal.textPrimary)),
                const SizedBox(height: 8),
                Text('این بخش برای حساب فعلی در دسترس نیست.',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: context.pal.textMuted)),
                const SizedBox(height: 18),
                SolidButton(label: 'بازگشت به پیشخوان', icon: Icons.dashboard_rounded, gradient: true, onPressed: () => context.go('/dashboard')),
              ],
            )),
          )),
        ),
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      backgroundColor: context.pal.background,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconTile(icon: Icons.search_off_rounded, color: context.pal.primaryBright, size: 66, radius: 22),
              const SizedBox(height: 18),
              Text(
                'صفحه مورد نظر یافت نشد',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: context.pal.textPrimary),
              ),
              const SizedBox(height: 6),
              Text(
                'آدرس «${state.uri.path}» در سامانه وجود ندارد.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: context.pal.textMuted),
              ),
              const SizedBox(height: 20),
              SolidButton(
                label: 'بازگشت به پیشخوان',
                icon: Icons.dashboard_rounded,
                gradient: true,
                onPressed: () => context.go('/dashboard'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
