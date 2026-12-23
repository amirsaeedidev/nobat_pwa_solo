# Navigation & Page Transition Audit

Branch audited: `solo-salon`

## Current routing
- `MaterialApp.router` + `GoRouter` + `StatefulShellRoute.indexedStack` (`lib/app/router/app_router.dart`). Each primary destination owns a separate branch Navigator.
- `AppShell` switches primary destinations with `StatefulNavigationShell.goBranch`; branch navigators remain mounted in an `IndexedStack`, preserving nested routes, scroll positions and widget state. Root tab pages use `NoTransitionPage`.
- Pushed forms, detail pages, settings pages, search and receipt review use the shared `appTransitionPage` builder with route-appropriate motion.
- Dialogs, pickers and bottom sheets are imperative Material overlays, not GoRouter routes.
- Global search is hosted in the dashboard branch and public booking-link information in the settings branch so the app shell remains visible. Authentication is gated by `SupabaseAuthGate`; auth/setup states are outside the stateful shell.

## Screen / route inventory

| Screen / file | Route / entry | Role / visual load | Transition recommendation |
|---|---|---|---|
| DashboardPage — features/dashboard/presentation/pages/dashboard_page.dart | /dashboard | Main tab; stats, charts, insight cards | NoTransitionPage; preserve shell state |
| AppointmentsPage — features/appointments/presentation/pages/appointments_page.dart | /appointments | Main tab; appointments list, filters | NoTransitionPage; preserve scroll/provider state |
| AppointmentFormPage — appointments/.../appointment_form_page.dart | /appointments/new, /appointments/:id/edit | Create/edit form; fields, date/time/service selectors | SharedAxis horizontal, short |
| AppointmentDetailsPage — appointments/.../appointment_details_page.dart | /appointments/:id | Detail surface, actions and potentially receipt content | Cupertino-parallax push; Hero if list item has a matching hero tag |
| AppointmentReceiptsPage — appointments/.../appointment_receipts_page.dart | /appointments/receipts | Admin receipt review; list and image/receipt previews | Cupertino-parallax; avoid animating image decode/blur |
| CalendarPage — calendar/.../calendar_page.dart | /calendar | Main tab; calendar grid and appointment overlays | NoTransitionPage |
| CustomersPage — customers/.../customers_page.dart | /customers | Main tab; customer list/search | NoTransitionPage |
| CustomerFormPage — customers/.../customer_form_page.dart | /customers/new, /customers/:id/edit | Form | SharedAxis horizontal |
| CustomerProfilePage — customers/.../customer_profile_page.dart | /customers/:id | Profile/detail, customer activity/history | Cupertino-parallax; Hero avatar when a matching source exists |
| ServicesPage — services/.../services_page.dart | /services | Main tab; service list/cards | NoTransitionPage |
| ServiceFormPage — services/.../service_form_page.dart | /services/new, /services/:id/edit | Create/edit form; image or service fields | SharedAxis horizontal |
| ServiceDetailsPage — services/.../service_details_page.dart | /services/:id | Detail/card surface | Cupertino-parallax; Hero for image/card if available |
| GlobalSearchPage — search/.../global_search_page.dart | /search | Search input + result list | FadeScale for dialog-like search; route push uses lightweight slide |
| GlobalSearchResultDetailsPage (in global_search_page.dart) | /search/result | Search result detail; state.extra based | Cupertino-parallax; Hero only when source result has a shared element |
| SmsMonitorPage — sms/.../sms_monitor_page.dart | /sms | Main tab; monitoring/list | NoTransitionPage |
| SmsSettingsPage — sms/.../sms_settings_page.dart | /sms/settings | Settings form/toggles | Cupertino-parallax |
| SmsTemplatesPage — sms/.../sms_templates_page.dart | /sms/templates | Editable message patterns and variables | Cupertino-parallax; modal editor may use bottom sheet |
| ReportsPage — reports/.../reports_page.dart | /reports | Main tab; charts, report sections, export | NoTransitionPage; isolate heavy charts in RepaintBoundary if profiling warrants |
| ActivityLogsPage — activity_logs/.../activity_logs_page.dart | /activity | Main tab; potentially long activity list | NoTransitionPage; lazy list required |
| PublicLinkPage — settings/.../public_link_page.dart | /book, /settings/link | Public booking link/info | Cupertino-parallax |
| SettingsPage — settings/.../settings_page.dart | /settings | Main settings hub/list | NoTransitionPage |
| BusinessSettingsPage — settings/.../business_settings_page.dart | /settings/business | Business profile/settings; image and form fields | Cupertino-parallax |
| BusinessGalleryPage — settings/.../business_gallery_page.dart | /settings/gallery | Gallery/media thumbnails and uploads | Cupertino-parallax; Hero only for actual thumbnail-to-preview flow |
| AdvancedSettingsPage — settings/.../advanced_settings_page.dart | /settings/hours | Opening hours settings | Cupertino-parallax |
| BookingRulesPage — settings/.../booking_rules_page.dart | /settings/rules | Booking rules and controls | Cupertino-parallax |
| LocationSettingsPage — settings/.../location_settings_page.dart | /settings/location | Location/map/address UI | Cupertino-parallax; avoid animating map texture |
| AppearanceSettingsPage — settings/.../appearance_settings_page.dart | /settings/appearance | Theme/palette choices and preview | Cupertino-parallax; avoid expensive live blur |
| NotificationsPage — settings/.../notifications_page.dart | /settings/notifications | Notification controls | Cupertino-parallax |
| AuthPage — auth/.../auth_page.dart | SupabaseAuthGate (not GoRouter route) | Login/auth state | FadeScale or short fade; gate currently owns presentation |
| SupabaseRequiredPage — setup/.../supabase_required_page.dart | Startup/setup state (not GoRouter route) | Setup/connection guidance | FadeScale or short fade |
| BackupPage — backup/.../backup_page.dart | File exists but not registered in app_router.dart | Backup/export UI; potentially large file operations | If added as route: Cupertino push; progress UI should not animate heavy work |
| Access denied (inline Scaffold in app_router.dart) | /access-denied | Permission error state | Fade/short route transition; redirect may replace route |
| Router error (inline Scaffold in app_router.dart) | GoRouter errorBuilder | Not-found state | Fade/short route transition |

## Implemented baseline

- Central builder in `lib/app/router/app_transitions.dart`: short ease-out slide/fade with a subtle outgoing-route parallax; direction-aware for RTL.
- App-wide `PageTransitionsTheme` registered in `lib/app/theme/app_theme.dart`.
- `MediaQuery.disableAnimationsOf(context)` bypasses the transition when system motion is disabled.
- Main tab roots remain immediate `NoTransitionPage`s. Branch switching uses `StatefulShellRoute.indexedStack`, not route replacement, so each branch's nested Navigator and state are retained.
- A real shared-element Hero is wired between each customer row's initials avatar and that customer's profile avatar, using the stable customer ID as its unique tag. Other routes intentionally have no Hero until a matching source and destination element exist.
- Forms use a short RTL-aware shared-axis slide/fade (260 ms forward, 210 ms reverse); details and settings use a subtler hierarchy slide/fade (270/220 ms); search uses a restrained fade-scale. The previous page shifts only 1.8% and is not faded or scaled, avoiding expensive compositing across Liquid Glass and chart surfaces. `disableAnimations` disables route and Hero motion.

## Follow-up profiling notes

The 60–120 FPS target depends on actual device/GPU and screen content; transition code alone cannot guarantee it. Verify in Flutter DevTools (Performance view, profile mode) on target Android devices. Inspect dashboard/report charts, long lists, map, image gallery, and Liquid Glass surfaces for raster-cache/overdraw issues. Prefer lazy builders for long lists and add boundaries only after frame timeline evidence.
