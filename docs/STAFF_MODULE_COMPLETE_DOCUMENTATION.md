# LY SOFTWARE Staff Dashboard: Technical Documentation

This document describes the checked-in implementation in this repository. It is based on the Flutter sources and project configuration, with the repository's API contract and integration notes used as supporting context. The backend implementation itself is not included here, so an endpoint being called by the client does not prove that the deployed server supports it or that a live request succeeds.

## 1. Project overview

The repository is a Flutter application branded “LY Staff” / StaffHub. It provides department selection, staff login, a staff home dashboard, attendance and break tracking, leave requests, daily work updates and HR feedback, department chat, profile/settings, and birthday notifications. The HR repository abstraction also contains HR/demo data operations, but the active Flutter entry flow routes users to the staff portal and rejects non-staff roles.

The implementation is hybrid: staff identity, profile, attendance, leaves, daily updates, birthdays, and department chat use the HTTP backend through `ApiService`; the HR-oriented seeded data, tasks, resignation requests and sign-in audit records remain in-memory demo state. Attendance is additionally cached locally. A separate Kotlin/Jetpack Compose tree exists under `app/`; it is not the Dart Staff Dashboard UI.

## 2. Repository and folder structure

### Application and project files

| Path | Purpose |
| --- | --- |
| `lib/` | Main Flutter application and its Dart business/UI code. |
| `lib/main.dart` | Flutter entry point, app theme, session restoration, department/login gating, and root shell construction. |
| `lib/staff_screens.dart` | Main staff shell and most screens: Home, Punch, Leave, Chat, Settings, Profile and reusable visual components. It includes `daily_update_feedback.dart` as a Dart `part`. |
| `lib/daily_update_feedback.dart` | Daily Work Updates list/detail, HR review feedback, replies, and unread feedback UI. |
| `lib/hr_repository.dart` | `HRRepository` contract plus `HRRepositoryImpl`; backend adapters and remaining demo/in-memory operations. |
| `lib/models.dart` | Staff, attendance, leave, work update, chat, and supporting models and parsing/formatting helpers. |
| `lib/login_screen.dart`, `lib/staff_department_screen.dart` | Login and department selection UI. |
| `lib/profile_page.dart` | An additional standalone profile page; the primary staff shell defines its own `_ProfilePage`. |
| `lib/modals.dart` | Add/edit staff, assign task, forgot-password, and Firestore rules dialogs (primarily HR/demo surfaces). |
| `lib/cards.dart`, `lib/badges.dart`, `lib/app_colors.dart` | Reusable HR/demo cards, badges, and palette. |
| `lib/date_time_utils.dart` | Shared date/time handling. |
| `lib/api_list.dart` | Grouped API path constants; `ApiConfig` is the active path/base configuration. |
| `lib/config/api_config.dart` | Base URL selection, timeout/header defaults, and endpoint path builders. |
| `lib/services/api_service.dart` | Dio HTTP client, bearer-token interceptor, URL construction and error mapping. |
| `lib/services/staff_chat_socket_service.dart` | Singleton Socket.IO connection, department room lifecycle, inbound event parsing/listeners. |
| `lib/storage/token_storage.dart` | SharedPreferences-backed token, work mode, theme and locally hidden leave IDs. Despite its name, this is not secure keychain storage. |
| `lib/core/api/api_exception.dart` | Typed API error model and response-to-message conversion. |
| `lib/core/utils/file_download*.dart` | Conditional web/native document download helpers. |
| `assets/images/` | Brand logo asset. |
| `test/` | Flutter widget and API/repository tests plus a shared mock repository. |
| `android/`, `ios/`, `web/`, `windows/`, `macos/`, `linux/` | Flutter platform runners and platform-specific configuration/assets. |
| `app/src/main/java/com/example/` | Separate Kotlin/Compose implementation (screens, models, repository, view model and theme); not imported by Flutter Dart. |
| `app/src/test/`, `app/src/androidTest/` | Kotlin unit, Robolectric/screenshot and instrumentation test sources. |
| `docs/` | API contracts, integration audits and verification notes. These are project notes, not backend source. |
| `output/pdf/`, `StaffHub_Project_Documentation.pdf` | Existing PDF documentation artifacts. |
| `pubspec.yaml`, `pubspec.lock` | Flutter package manifest and resolved Dart dependencies. |
| `analysis_options.yaml` | Dart/Flutter lint configuration. |
| `api_contract.md`, `.env.example` | Backend contract notes and a commented Gemini placeholder template. The Flutter API URL is configured in Dart, not loaded from `.env`. |
| `firestore.rules` | Firestore rules artifact; Flutter's active staff backend calls use the REST API and do not initialize Firebase in `lib/`. |
| `android/`, `ios/`, etc. runner metadata | Native host/build configuration for Flutter. |

Generated and local build areas also appear in the checkout (`build/`, `.dart_tool/`, `.gradle/`, `node_modules/`, `output/`, `tmp/`, `.idea/`). They are not hand-maintained Flutter feature modules. `signup.dart` and `staff_screens_new.py` are empty files in this checkout.

## 3. Startup and application flow

`main()` calls `runApp(const StaffHubApp())`. The stateful root loads the saved theme and creates a `MaterialApp` using light and dark `ThemeData`. `_AppPages` creates one `HRRepositoryImpl` and restores a session:

1. While restoring, a loading scaffold is shown.
2. If a saved access token exists, it calls `fetchProfile()` (`GET /staff/profile`). A returned non-empty staff ID restores the staff and department; saved work mode is also restored.
3. Without a restored session, the user selects Tech or Telecalling.
4. `StaffLoginPage` collects credentials, work mode and location/GPS input and delegates sign-in to the repository.
5. The repository parses the login envelope and stores tokens. The app checks that the account is staff and that its department matches the selected workspace.
6. The root builds `StaffHubShell`, passing staff, department, work mode, repository, theme and navigation/logout callbacks.
7. Logout clears in-memory state and tokens and returns to department selection.

```mermaid
flowchart TD
  A[main / StaffHubApp] --> B[Load theme and restore token]
  B -->|token present| C[GET staff profile]
  C -->|valid staff| H[StaffHubShell]
  B -->|no usable session| D[Department selection]
  D --> E[Staff login and work mode/location]
  E --> F[POST auth login]
  F --> G{Role and department valid?}
  G -->|yes| H
  G -->|no| D
  H --> I[Home / Punch / Leave / Settings]
  I --> J[Logout: clear tokens]
```

### Authentication and token handling

The login request sends `email`, `password`, `workMode` (`OFFICE` or `WORK_FROM_HOME`), and the selected department when supplied. The UI performs a one-time GPS capture for either work mode; however, the checked-in repository login body does not attach a `location` object. Therefore the UI capture and backend payload are not fully integrated in this source version.

The expected successful envelope is `success: true` with `data.user` and `data.accessToken`; `data.refreshToken` is optional. The repository rejects inactive accounts, roles other than `STAFF`/`EMPLOYEE`, malformed responses, and a department mismatch. Only after these checks does it persist session tokens/work mode and construct the `Staff` model. `TokenStorage` uses the keys `staffhub.auth.token`, `staffhub.auth.refresh_token`, and `staffhub.auth.work_mode` in SharedPreferences. `ApiService` reads the access token on each request and adds `Authorization: Bearer <token>`.

Session restoration validates the saved token by fetching the profile. Refresh-token, logout, forgot-password and reset-password endpoint constants exist, but no corresponding staff login flow call was found in `HRRepositoryImpl`; automatic token refresh is not implemented in the active client path. Token storage is ordinary SharedPreferences, not encrypted storage.

## 4. Architecture and state communication

The Flutter feature flow is a lightweight repository pattern rather than a layered state-management framework:

- `StaffHubApp` owns app-level theme state.
- `_AppPages` owns session, selected department, current staff and selected primary page.
- `StaffHubShell` composes tab/page widgets and passes the shared repository and callbacks downward.
- Screens call `HRRepository` methods; they observe `ValueNotifier` collections such as `attendanceList`, `leaveRequests`, `dailyUpdatesList`, and `departmentChatMessages` with listeners/builders.
- `HRRepositoryImpl` uses `ApiService` for remote data and parses JSON into models; it keeps some HR/demo collections local.
- `ApiService` owns request-level concerns (URL, headers, bearer token, JSON response status, exceptions).
- `StaffChatSocketService` delivers real-time events to listeners; the chat screen updates UI and unread counters while REST remains the source for history/mutations.

There is no single global provider/store despite `provider` appearing as a package dependency. The repository exposes notifiers directly. Error presentation is usually screen-level snackbars/dialogs.

## 5. Major staff modules and navigation

The main bottom navigation is controlled by `pageIndex` in `_AppPages` and rendered by `StaffHubShell`. The primary destinations include Home, Punch, Leave, and Settings. Chat is nested within Settings and can be opened from Home using the chat affordance; profile, notifications, appearance, security, support, about, privacy and terms are settings subpages. Back controls return from subpages to settings or the prior page. The Punch screen opens attendance detail/history views; Leave opens request and document preview flows; Home opens daily update list/detail/edit flows.

### Home dashboard

Shows current attendance/punch state, elapsed/worked information, break status/actions, leave summary, daily update summary and HR feedback indicators, birthday information, and shortcuts. Attendance and leave values are sourced from repository notifiers/backend refreshes. Some dashboard/task summaries and other HR-oriented pieces are demo/local rather than fetched from the configured `/staff/dashboard` route. Birthday API loading is separately handled. The app observes lifecycle changes and refreshes selected data when resumed.

### Punch and attendance history

The Punch view displays today's record and history, schedule/late metadata supplied by backend attendance data, break history and details. Check-in/out are backend mutations; successful calls refresh the attendance list. The client treats `GET /staff/attendance` as authoritative after mutations and does not independently classify lateness.

### Leave management

The leave page loads paginated leave requests, builds a request form, shows status/history and supports deletion/cancel behavior. Sick/medical evidence can be attached using multipart form upload. The backend status is parsed as Pending/Approved/Rejected and displayed in the staff UI; this client does not itself approve requests. Half-day requests use `durationType=HALF_DAY` and `halfDaySession`; full-day requests use `FULL_DAY`. Leave day counts are inclusive for full-day date ranges and exactly 0.5 for half-day.

### Daily Work Updates and HR feedback

The Home page loads the current staff member's updates and feedback counts. The list/detail pages show review state (`PENDING`/`REVIEWED`), comments, unread feedback and reply eligibility. Staff can submit and edit their update, open comments, post a reply, and mark feedback seen. The backend provides review/HR comments; no HR review UI is part of the active staff flow. The repository validates non-empty update title/body and reply text.

### Department chat

The nested chat page fetches paginated department messages from REST, supports search, sending, clear-for-self, delete-for-everyone and delete-for-me operations, and refreshes history on reconnect. A client message ID is sent for send reconciliation. Socket.IO listens for new messages and deletion events; message ownership is based on sender IDs, not display names. Department keys are canonicalized (for example, Tech aliases to `tech`; Telecalling aliases to `telecalling`).

### Notifications and unread indicators

There are two distinct unread systems:

- Daily-update HR feedback uses unread count/summary APIs and per-update feedback-seen mutation. Home and feedback list show badges/counters.
- Department chat unread messages use a department unread-count API, read mutation with message IDs, and refresh on incoming message/reconnect. Socket events include `new_message` and `message_received`.

The Notification Settings switches (chat, leave status, punch reminders) are local widget state in the shell. The checked-in source does not persist these settings or register push/local notification delivery; they are preferences UI, not evidence of a notification backend integration.

### Profile, settings, themes and reusable UI

The profile screen fetches the backend profile and sends phone/address changes. Security and settings links include placeholder/detail surfaces. Light/dark/system theme is persisted as `staffhub.theme_mode`. `staff_screens.dart` defines the shared palette and `staffHubThemeData`; several screens still use fixed colors, so dark-mode coverage should be considered screen-specific. Shared cards, badges, modal surfaces, profile rows, settings rows and attendance/leave tiles live alongside their screens or in the small `cards.dart`/`badges.dart` HR utility files.

## 6. Important Dart files

| File | Responsibility |
| --- | --- |
| `lib/main.dart` | App startup, theme loading, session restoration, department and login gates, logout and shell wiring. |
| `lib/staff_screens.dart` | Staff portal shell, navigation, Home, Punch, Leave, Chat, Settings, Profile, UI components and theme data. |
| `lib/daily_update_feedback.dart` | Daily updates list/detail and feedback/reply workflows (`part of staff_screens.dart`). |
| `lib/hr_repository.dart` | Repository interface, backend calls, model parsing, validations, notifier updates, demo operations. |
| `lib/models.dart` | Domain types, JSON serializers/parsers, department aliases, schedule and time helpers. |
| `lib/login_screen.dart` | Staff credential/work mode/location sign-in form and validation/presentation. |
| `lib/staff_department_screen.dart` | Tech/Telecalling workspace selection. |
| `lib/config/api_config.dart` | Environment-aware API base URL and endpoint path catalog. |
| `lib/services/api_service.dart` | Dio request methods, bearer auth, response and network error handling. |
| `lib/services/staff_chat_socket_service.dart` | Socket connection, auth, room join/leave, event parsing and listener API. |
| `lib/storage/token_storage.dart` | SharedPreferences persistence for tokens, theme, work mode and hidden leave IDs. |
| `lib/core/api/api_exception.dart` | Structured HTTP/network error representation. |
| `lib/date_time_utils.dart` | Date and time utilities used in attendance/leave UI. |
| `lib/core/utils/file_download.dart` and platform variants | Conditional platform-specific file downloads. |
| `lib/profile_page.dart` | Separate profile widget; primary shell profile is `_ProfilePage` in `staff_screens.dart`. |
| `lib/api_list.dart` | Human-readable categorized API path list; may not include every newer `ApiConfig` path. |

## 7. Models and important fields

- `Staff`: employee ID, chat sender ID, name, email, role, department, phone/address, active/status, shift/schedule and related profile fields.
- `Attendance`: record/staff IDs, date, check-in/out display values and timestamps, work duration, break duration/list, late flag/minutes, schedule snapshot/configuration, department, work mode, session status, totals and active break metadata.
- `AttendanceBreak`: break ID/type, attendance ID, start/end timestamps, seconds/minutes, remarks and optional server active/completed flags. `AttendanceBreakSchedule` defines `tea_break_1`, `lunch`, `tea_break_2`, labels and allowances.
- `StaffSignInRecord` and `LocationCapture`: local sign-in/work-mode and location-related model data; location is not currently sent by `signIn` body.
- `LeaveRequest`: ID/staff, date range, reason/type, document metadata, status, `durationType`, `halfDaySession`, creation time and computed day count.
- `ResignationRequest`, `TaskItem`, `TaskStatus`: demo/domain types; no staff-facing backend integration was found for resignation/task actions.
- `DailyUpdate`: ID/staff, work date, title/body, submission/review timestamps, review status, comments, comment count, unread count and reply permission.
- `DailyUpdateComment`: author identity/name/role, parent ID, text, edit/delete flags and timestamp.
- `DailyUpdateSummary`: total/pending/reviewed updates, new feedback, updates with unread feedback and last feedback time.
- `StaffChatMessage`: message/sender IDs and roles, department/conversation, client message ID, text, timestamp, read/deletion state and per-user hidden IDs.
- `BirthdayEmployee`: birthday employee data used by the Home card.

Model parsers accept several backend field aliases (for example attendance IDs and timestamps) and normalize timestamps to local time for most UI models. Chat's `formattedTime` explicitly renders India Standard Time (UTC+05:30).

## 8. API integration and endpoint inventory

The default base URL is `http://127.0.0.1:5000/api` in non-release runs and `https://hrsystembackend-4xzs.onrender.com/api` in release builds. `--dart-define=API_BASE_URL=...` overrides the base; a runtime setter is also available for tests. `ApiConfig` ensures `/api` at the end. Socket URL is derived by removing `/api`. Timeouts are 30 seconds connect and 70 seconds receive. JSON requests set `Content-Type` and `Accept` to `application/json`.

`ApiService` supports GET (including query params), GET bytes, POST JSON, POST multipart, PUT, PATCH and DELETE. It considers 2xx successful, maps Dio timeout/connection/bad response failures to `ApiException`, and extracts a backend message where possible. The interceptor attaches the saved access token to every request; the `requiresAuth` parameter on `post` is declared but not used to suppress that interceptor.

All paths below are relative to the configured `/api` base. Request/response bodies are shown only where the current caller establishes them. The API contract file contains examples for some endpoints, but those are not claimed as verified server schemas.

| Method and path | Client behavior / body | Notes |
| --- | --- | --- |
| `POST /auth/login` | `{email, password, workMode, department?}` | `data.accessToken`, optional refresh token, and `data.user` are parsed. Login response schema is not verified against backend source. |
| `GET /staff/profile` | No body | Parses profile, employee ID, name/contact/department/schedule and work mode. Used for session restoration. |
| `PUT /staff/profile` | `{phone?, address?}` | Refreshes profile after successful update. |
| `GET /staff/attendance` | No body or query parameters | Parses `data` records; refresh after attendance mutations and saves a local cache. |
| `GET /staff/attendance/:attendanceId` | No body | Attendance detail fetch helper. |
| `POST /staff/attendance/check-in` | `{}` | Parses returned record, then refreshes attendance. Backend owns late/schedule determination. |
| `POST /staff/attendance/check-out` | `{}` | Checks success envelope, then refreshes attendance. |
| `POST /staff/attendance/:id/breaks/start` | `{breakType}` | Active client call. Types are the three configured break keys. Server support is not proven by this checkout. |
| `POST /staff/attendance/:id/breaks/end` | `{breakType}` | Active client call; refreshes attendance after success. |
| `DELETE /staff/attendance/history` | No body | Clear history; on failure the client attempts `POST /staff/attendance/clear-history` with `{}` as fallback. |
| `GET /staff/leaves?page=N&limit=100` | No body | Accumulates `data` pages using response pagination when present. |
| `POST /staff/leaves` | JSON: leave type, dates, reason, duration type, half-day session; or multipart with same fields and `file` | Document upload uses bytes/name, then refreshes leave list. Exact backend file schema not included. |
| `DELETE /staff/leaves/:id` | No body | Cancel/delete request and refresh. |
| `GET /staff/documents/:id/download` or absolute document URL | No body; binary bytes | Authenticated download helper. |
| `GET /staff/daily-updates` | No body | Fetches own updates. |
| `POST /staff/daily-updates` | `{title, updateText}` | Submit a work update. |
| `PUT /staff/daily-updates/:id` | `{title, updateText}` | Edit an existing saved update. |
| `GET /staff/daily-updates/:id` | No body | Fetch update detail. |
| `GET /staff/daily-updates/:id/comments` | No body | Fetch HR comments and staff replies. |
| `POST /staff/daily-updates/:id/comments` | `{text, parentId?}` | Adds a staff reply; `parentId` is omitted when not replying to a specific comment. |
| `PUT /staff/daily-updates/:id/comments/:commentId` | Edited comment body | Edit comment helper. |
| `DELETE /staff/daily-updates/:id/comments/:commentId` | No body | Delete comment helper. |
| `POST /staff/daily-updates/:id/feedback/seen` | No body | Mark update feedback read. |
| `GET /staff/daily-updates/feedback/unread-count` | No body | Reads unread feedback count. |
| `GET /staff/daily-updates/feedback/summary` | No body | Reads dashboard feedback/update summary. |
| `GET /birthdays/today` | No body | Reads birthday employee list. |
| `GET /staff/departments/:departmentKey/messages?page=N&limit=50` | No body | Department chat history, paged by the client. |
| `POST /staff/departments/:departmentKey/messages` | `{text, clientMessageId}` | Send chat message; validates response department metadata. |
| `GET /staff/departments/:departmentKey/messages/unread-count` | No body | Reads department unread count. |
| `POST /staff/departments/:departmentKey/messages/read` | `{messageIds: [...]}` | Marks messages read. |
| `GET /staff/departments/:departmentKey/messages/search?q=…&page=N&limit=30` | No body | Chat search. |
| `POST /staff/departments/:departmentKey/messages/clear` | No body | Clears the current staff member's view/history as described by UI. |
| `DELETE /staff/departments/:departmentKey/messages/:messageId` | No body | Delete for everyone. |
| `PATCH /staff/departments/:departmentKey/messages/:messageId/delete-for-me` | No body | Hide for current user. |

`ApiConfig` also declares routes for dashboard, logout, refresh token, forgot/reset password, leave document, and some legacy direct staff chat routes. Declaration alone does not mean the active repository invokes them. The current staff home does not use `GET /staff/dashboard`; use of that endpoint is not implemented in the inspected screen/repository path.

### Socket.IO events

The socket connects to the API host without `/api`, authenticating with the token in Socket.IO auth and an Authorization header. It enables websocket/polling transports, reconnection (up to 10 attempts) and a 1-second delay. It emits `join_department` and `leave_department` with `{departmentKey}`. It listens for `new_message`, `message_received`, and `message_deleted`. Incoming message events are accepted only when they represent a department conversation with a valid non-`all` department key. On reconnection listeners trigger history/unread refresh. No client socket emit is used to send message content; REST POST persists messages.

## 9. Attendance calculations and break rules

Check-in/out requests are server-backed and send empty JSON objects. Attendance identity, schedule, lateness and final worked duration are taken from backend records. After check-in, check-out, break start/end, the repository refreshes attendance so the backend record is authoritative. A duplicate check-in/out API error triggers reconciliation by refetching the list.

For the three break types, `AttendanceBreakSchedule` provides display names and allowed durations (the current source constants should be consulted when changing schedule policy). The repository requires a matching attendance record for today, an active shift, check-in timestamp, and at most one active break. It prevents reusing a break type already recorded, while recognizing legacy `morning`/`afternoon` aliases for the tea breaks. It does not enforce a client-side scheduled clock-time gate in the current `toggleBreak` path. Starting and ending call backend routes with the selected break type. Backend enforcement and persistence cannot be verified without backend source. UI countdown/worked-time presentation is derived from timestamps and refreshed attendance; do not treat client display arithmetic as the authoritative payroll calculation.

## 10. Leave workflow, half days and approval

1. Staff selects type/date range, enters a reason, and optionally attaches medical evidence.
2. The repository maps UI leave type to backend enum, normalizes dates to `YYYY-MM-DD`, and sends full/half-day fields; when file bytes exist it posts multipart form data with file field `file`.
3. Successful submission reloads leave pages.
4. The staff list presents backend status and documents; the request can be canceled/deleted through `DELETE /staff/leaves/:id` when the UI permits.
5. Approval/rejection is reflected from backend status. No approval mutation is made by the staff client; HR approval belongs to a backend/HR workflow outside this active Staff module.

Half-day requests use a single selected date in the UI flow, `durationType=HALF_DAY`, and a `halfDaySession` value. The model reports 0.5 day. Full-day ranges count both start and end dates inclusively. UI validation requires a reason; backend validations remain authoritative.

## 11. Daily updates and feedback flow

The user submits a non-empty title and update body. `GET /staff/daily-updates` supplies existing records and review metadata. An update can be edited via PUT. The feedback list can filter pending/reviewed updates, and detail loads comments/replies. HR comment arrival/review state is represented by `reviewStatus`, `reviewedAt`, `commentCount`, `unreadFeedbackCount`, and `canReply`. Staff replies use the comments POST and can be edited/deleted via the corresponding comment endpoints. Opening/reading feedback calls feedback-seen POST; unread counters are reloaded. Summary and unread-count endpoints power Home badges. There is no Socket.IO event for this feedback flow in the current socket service.

## 12. Backend, persistence and data boundaries

The API host is configured as above, but no Node/Express backend source or database schema is present in this repository. `package.json` contains `dotenv` and `mongoose`, but it is not the Flutter package manifest and does not establish that a backend is included. `firestore.rules` describes a Firestore data model for staff/attendance/tasks/daily updates, but the Flutter Dart source does not initialize Firebase or call Firestore. The Kotlin tree includes Firebase-related dependencies/source artifacts, but they are separate from the active Dart repository path.

Persistence boundaries:

- Backend API: profile, attendance, leaves, daily updates/comments, birthdays and department chat.
- SharedPreferences: access/refresh token, work mode, theme, hidden leave IDs, and cached attendance data.
- In-memory `ValueNotifier` state: seeded demo HR staff/attendance/tasks, resignation and other non-integrated surfaces; reset on process restart.
- No demonstrated remote push-notification registration or cross-device preferences sync.

## 13. Setup and run commands

The README calls for a Flutter/Dart toolchain, Android Studio/emulator for Android and the relevant native toolchain for other targets. The checked-in lockfile/README should be consulted for SDK compatibility; this project specifies Dart `>=3.0.0 <4.0.0` in `pubspec.yaml`.

```sh
flutter pub get
flutter run
```

Optional base URL override:

```sh
flutter run --dart-define=API_BASE_URL=https://your-host.example/api
```

The template `.env.example` documents a commented Gemini key placeholder, but the Flutter app does not load it and does not require Gemini to run. Never put credentials in source or documentation.

## 14. Tests in the repository

The Flutter suite is under `test/`; `mock_hr_repository.dart` supplies test doubles. Test filenames indicate coverage areas:

| Test files | Subject indicated by test source/name |
| --- | --- |
| `widget_test.dart`, `staff_signin_ui_test.dart`, `staff_login_redesign_test.dart`, `staff_login_work_mode_gps_test.dart`, `staff_portal_auth_test.dart`, `staff_department_scoped_login_test.dart` | App/login layout, auth guards, work mode and department scoping. |
| `attendance_check_in_api_test.dart`, `attendance_integration_test.dart`, `staff_attendance_history_test.dart`, `staff_punch_take_break_test.dart`, `break_api_test.dart`, `break_countdown_test.dart`, `staff_schedule_shift_test.dart` | Attendance parsing/integration/history, break API/countdown and schedule display. |
| `leave_half_day_api_test.dart`, `staff_sick_medical_leave_test.dart`, `staff_leave_monthly_delete_test.dart`, `staff_dynamic_leave_counts_test.dart`, `staff_home_leave_card_test.dart` | Half-day requests, sick/medical evidence UI, delete, counters and dashboard leave card. |
| `daily_update_api_test.dart`, `daily_update_edit_test.dart`, `daily_update_test.dart`, `daily_update_feedback_api_test.dart`, `daily_update_feedback_test.dart` | Daily update submit/edit, feedback/replies, unread state and API mapping. |
| `staff_chat_backend_integration_test.dart` | Department chat API/socket and backend integration behavior. |
| `profile_api_test.dart`, `staff_profile_settings_test.dart` | Profile data and settings UI/API. |
| `birthday_api_test.dart`, `staff_birthday_notification_test.dart` | Birthday endpoint and Home birthday presentation. |
| `staff_dark_mode_test.dart` | Theme mode behavior. |
| `staff_home_greeting_test.dart`, `staff_home_no_hr_notice_test.dart`, `staff_sidebar_logout_test.dart` | Home presentation and navigation/logout. |

Kotlin tests are under `app/src/test/` and `app/src/androidTest/` (example unit/Robolectric/screenshot and instrumentation test names). Test inventory is not evidence that every test currently passes. Tests were not run while writing this documentation.

## 15. Build, Git and deployment notes

This checkout is a Git repository on `main` tracking `origin/main` at inspection time. Flutter target runners exist for Android, iOS, web, Windows, macOS and Linux. Release API selection defaults to the Render base URL. Android's checked-in release build configuration currently uses the debug signing config, so it is not a production signing setup. No CI workflow or deployment pipeline source was found in the inspected root inventory. Deployments therefore depend on external build/release configuration not present here. The repo also has a Kotlin/Compose Android project under `app/`, distinct from Flutter's `android/` host runner.

Common local commands from the repository root:

```sh
flutter analyze
flutter test
flutter build apk
flutter build web
```

These commands are listed for maintainers; no build or test execution is claimed in this document.

## 16. Business rules, validation and limitations

### Rules enforced in the client

- Login requires a plausible email, non-empty password, valid work mode, an active Staff/Employee role, and a department matching the selected workspace.
- Attendance operations reconcile against the backend; the client checks for today's active attendance before break actions.
- Breaks require an active checked-in shift, allow one active break at a time, and prevent repeating a completed type.
- Leave requires a non-empty reason; full-day count is inclusive; half-day count is 0.5.
- Daily update title/body and chat message/reply text must be non-empty.
- Department chat rejects missing/invalid/all-department scope for department-specific actions and filters incoming socket messages to department conversation metadata.

### Known limitations or incomplete integrations found

- Backend source and database schema are absent; all API payload/response compatibility beyond the client parser and local contract notes remains server-dependent. The contract notes explicitly label several auth/attendance responses unverified.
- Login UI requires a GPS capture, but repository `signIn` sends only email/password/workMode/department; location is not included in the request body.
- Token refresh/logout/password-reset constants exist, but refresh, backend logout, and password reset flows are not wired in the active repository path. Refresh token is stored but not used by `ApiService`.
- Token values are stored in SharedPreferences rather than secure platform storage.
- `GET /staff/dashboard` is declared but the staff home does not load it; some dashboard/task data is local/demo.
- Break routes are called by the client, while backend implementation is absent; live persistence and server validation cannot be asserted from this repo.
- HR approval is represented through fetched leave statuses; the staff module does not approve leave. Resignation and task features are present as domain/demo code but no corresponding staff backend calls were found.
- Notification preference toggles are in-memory UI state and there is no demonstrated push notification registration/delivery.
- LocationCapture and Firebase/Firestore artifacts do not establish active Flutter GPS/backend or Firestore persistence integration.
- Dark theme exists, but fixed color constants remain in the large screen file, so verify individual pages for full dark-mode contrast.
- `signup.dart` and `staff_screens_new.py` are empty; `profile_page.dart` coexists with the shell's separate profile implementation, which can confuse maintenance.
- The repo contains legacy documentation with contradictory implementation notes. This document follows current Dart call sites where inspected and labels backend behavior unverified rather than treating historical reports as authoritative.

## 17. Source files and contract references

Primary implementation: `lib/main.dart`, `lib/staff_screens.dart`, `lib/daily_update_feedback.dart`, `lib/hr_repository.dart`, `lib/models.dart`, `lib/services/`, `lib/config/`, and `lib/storage/`.

Supporting repository notes: `README.md`, `api_contract.md`, `docs/staff_api_contract.md`, `docs/attendance_backend_contract_audit.md`, `docs/staff_chat_unread_api_requirements.md`, `docs/staff_api_gap_report.md`, `docs/staff_final_integration_report.md`, and `docs/staff_screen_verification.md`. Where these notes disagree with current source, source call sites are the reference for describing client behavior; backend behavior remains unverified without backend code or live authenticated contract verification.
