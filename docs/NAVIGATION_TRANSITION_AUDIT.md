# Navigation & Page Transition Audit

Branch audited: `solo-salon`

## Current routing
- `MaterialApp.router` + `GoRouter` + root `ShellRoute` (`lib/app/router/app_router.dart`)
- Shell navigation is driven by `AppShell` and `context.go()`; the dashboard and other primary destinations use `NoTransitionPage`.
- Most pushed child routes use GoRouter's default page construction.
- Dialogs, pickers and bottom sheets are imperative Material overlays, not GoRouter routes.
- Authentication is gated by `SupabaseAuthGate`; auth/setup states are outside the main ShellRoute.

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
- Existing `NoTransitionPage` main destinations remain immediate; tab switching is still `context.go()` in `AppShell`.
- A lightweight reusable Hero shuttle helper is provided, but a Hero animation only works when source and destination widgets are explicitly wrapped in matching unique `Hero` tags. No route-wide Hero can be safely invented without adding matching widgets in the actual list/profile/detail UIs.
- The route builder uses translation and fade only; it does not animate blur, dynamic shadows, or clipping. `RepaintBoundary` is used only for the Hero shuttle, not added indiscriminately to every screen.

## Follow-up profiling notes

The 60–120 FPS target depends on actual device/GPU and screen content; transition code alone cannot guarantee it. Verify in Flutter DevTools (Performance view, profile mode) on target Android devices. Inspect dashboard/report charts, long lists, map, image gallery, and Liquid Glass surfaces for raster-cache/overdraw issues. Prefer lazy builders for long lists and add boundaries only after frame timeline evidence.
