# EDEN BIBLE — COMPLETE UI/UX FORENSIC AUDIT & DESIGN INVENTORY

## Scope and method

This audit is based on the actual source in the workspace, not on product assumptions or design intent. It documents the application as it exists in code today.

Key rule: if the structure is not implemented in source, it is called out as:

- "Referenced but not currently implemented."
- "NOT DETERMINABLE FROM SOURCE"
- "Behavior requires runtime verification."

This report attempts to cover the full application structure from the app entry point through navigation, screens, state handling, subcomponents, and visual patterns.

---

## 1. PROJECT MAP

### Entry point and app shell

- App entry point: `lib/main.dart`
- Root widget: `EdenApp` in `lib/app/app.dart`
- Navigation: `GoRouter` in `lib/app/router.dart`
- Shell/nav host: `EdenShell` in `lib/app/navigation/eden_shell.dart`
- Theme: `EdenTheme` and `EdenColors` in `lib/app/app_theme.dart`
- State sources: Riverpod providers in `lib/app/providers/`

### Project structure relevant to UI/UX

- `lib/app/` — app shell, routing, theme, providers
- `lib/features/home/` — home dashboard and widgets
- `lib/features/bible/` — Bible reader, search, research, explorer
- `lib/features/eden_ai/` — AI assistant UI and providers
- `lib/features/authentication/` — auth screen, repository, state
- `lib/features/profile/` — profile UI and state
- `lib/features/settings/` — settings UI and controller
- `lib/features/notifications/` — notifications screen
- `lib/core/database/` — database layer and DB-driven UI data
- `lib/core/constants/` — `AppConfig`, environment gating
- `assets/database/` — SQLite Bible DB asset
- `test/` — UI and unit tests

### Design system status

There is a shared theme layer, but not a full design system package or token file. The project uses:

- `EdenColors` for a small set of color constants
- `EdenTheme` for central `ThemeData`
- Material 3 defaults for most typography and controls
- many screen-specific widgets with inline styling and repeated layouts

### Visual asset configuration

- `pubspec.yaml` declares `uses-material-design: true`
- Only one asset is configured: the SQLite Bible database asset in `assets/database/EDEN_BIBLE_FINAL_RESEARCH_1.0.db`
- No custom font family is declared in `pubspec.yaml`
- No custom icon font or SVG asset set is declared in the visible root configuration
- No splash screen or app icon configuration is present in the inspected source

### Localization

- No `AppLocalizations` or localization delegate is present in the inspected source
- Strings are hardcoded in English throughout the application

### Navigation architecture

- `EdenShell` wraps all main app destinations in a `Scaffold`
- `GoRouter` defines a `ShellRoute` with the five destinations: Home, Bible, Eden AI, Settings, Profile
- notifications and auth screens are not inside the shell route
- AI screen performs auth gating in the widget itself rather than via route guards

---

## 2. SCREEN INVENTORY

### Master screen list

| ID | Screen | File | Route | Auth required | Parent | Major UI elements |
| --- | --- | --- | --- | --- | --- | --- |
| EDEN-001 | Home | `lib/features/home/presentation/home_screen.dart` | `/home` | No | Shell route | welcome, next step card, daily verse, continue reading, quick actions, study summary, Eden AI card, Scripture Explorer card |
| EDEN-002 | Bible Reader | `lib/features/bible/presentation/bible_reader_screen.dart` | `/bible` | No | Shell route | chapter selector, font size controls, study tools toggle, chapter text list |
| EDEN-003 | Bible Search | `lib/features/bible/presentation/bible_search_screen.dart` | `/bible/search` | No | Shell route | search field, result list |
| EDEN-004 | Deep Research | `lib/features/bible/presentation/deep_research_screen.dart` | `/bible/research` | No | Shell route | DB provenance / research metadata cards |
| EDEN-005 | Scripture Explorer | `lib/features/bible/presentation/scripture_explorer_screen.dart` | `/bible/explorer` | No | Shell route | selected verse, context passage, verified research domains |
| EDEN-006 | Eden AI | `lib/features/eden_ai/presentation/eden_ai_screen.dart` | `/eden-ai` | Yes | Shell route | auth gate, mode selector, translation selector, study-context controls, conversation list, composer |
| EDEN-007 | Settings | `lib/features/settings/presentation/settings_screen.dart` | `/settings` | No | Shell route | appearance, reading, notifications, data, synchronization, about |
| EDEN-008 | Profile | `lib/features/profile/presentation/profile_screen.dart` | `/profile` | Conditional | Shell route | signed-out/signed-in states, avatar, study overview, account list |
| EDEN-009 | Notifications | `lib/features/notifications/presentation/notifications_screen.dart` | `/notifications` | No | Top-level route | list, read-all action |
| EDEN-010 | Authentication: Login | `lib/features/authentication/presentation/authentication_screen.dart` | `/auth/login` | No | Top-level route | email + password form |
| EDEN-011 | Authentication: Register | `lib/features/authentication/presentation/authentication_screen.dart` | `/auth/register` | No | Top-level route | email + password + full name form |

### Screen documentation by screen

#### EDEN-001 — Home

- Source: `lib/features/home/presentation/home_screen.dart`
- Route: `/home`
- Reached from: bottom nav item “Home”, initial route, and app shell default location
- Auth required: No
- Parent: `EdenShell`
- Child widgets: `HomeSectionTitle`, `DailyVerseCard`, `ContinueReadingCard`, `QuickActions`, `_StudySummary`, `HomeAiCard`, `HomeEmptyCard`
- App bar: yes — `EdenShell` provides the app bar at the root shell; title “Eden Bible” and notifications action
- Bottom nav: yes — Home destination in the main shell
- Drawer: none found
- Tabs: none found
- Main content: `ListView` with a stacked set of cards and sections
- Buttons: Read, Research, Ask Eden AI, notifications, quick actions
- Icons: Material icons such as `home_rounded`, `menu_book_rounded`, `auto_awesome_rounded`, `play_circle_outline_rounded`, `next_plan_outlined`
- Cards: `Card` used for next-step, daily verse, continue reading, AI, empty state
- Lists: simple vertical sections, no custom list semantics beyond `ListView`
- Forms: none
- Inputs: none
- Images: none
- Empty states: `HomeEmptyCard` for study and Scripture Explorer
- Loading states: `homeDashboardProvider.when(loading: () => CircularProgressIndicator())`
- Error states: `_HomeError` text “Home data is unavailable: ...”
- Success states: data renders normal dashboard
- Dialogs: none in this screen
- Bottom sheets: none in this screen
- FAB: not present in Home; the main shell uses a floating action button for the “Eden AI” destination
- Scroll behavior: `ListView`
- Keyboard behavior: none explicitly defined
- Responsive behavior: generic vertical list; not explicitly adaptive beyond standard Material handling
- Accessibility: no screen-reader-specific labels beyond standard text

#### EDEN-002 — Bible Reader

- Source: `lib/features/bible/presentation/bible_reader_screen.dart`
- Route: `/bible`
- Reached from: bottom nav “Bible”, home quick actions, continue reading, daily verse “Read”, Bible study action tiles in profile
- Auth required: No
- Parent: `EdenShell`
- Child screens: `BibleSearchScreen`, `DeepResearchScreen`, `ScriptureExplorerScreen`
- App bar: provided by shell
- Bottom nav: yes
- Drawer: none found
- Tabs: none found
- Main content: `FutureBuilder` loads Bible locations, then chapter text in a `ListView.builder`
- Buttons: location dropdown, font size controls, study tools toggle
- Icons: `text_decrease_rounded`, `text_increase_rounded`, `menu_book_rounded`, `auto_awesome_rounded`, `explore_outlined`, `bookmark_add_outlined`, `palette_outlined`, `note_add_outlined`
- Cards: `Card` only used in the “Study tools” panel
- Lists: chapter verse list with vertical spacing
- Forms: none beyond dropdowns and note entry dialog
- Inputs: chapter selector dropdown, note text field
- Images: none
- Empty states: “No verses were returned for this chapter.”
- Loading states: `CircularProgressIndicator()` while locations and chapter load
- Error states: “Bible data could not be loaded: …”, “No readable Bible text table was discovered in this database edition.”
- Success states: chapter text rendered with verse numbers optionally shown; saved progress is recorded when settings permit
- Dialogs: note dialog (`AlertDialog`)
- Bottom sheets: verse action sheet with Ask Eden AI, Research this verse, Bookmark, Highlight, Add note
- Floating action buttons: none in this screen
- Navigation actions: `context.push` to `/eden-ai` and `/bible/explorer`; direct route to `/bible/research`
- Scroll behavior: `ListView.builder` with `padding` and `GestureDetector` on each verse for long press
- Keyboard behavior: note text field uses `TextField`, `autofocus: true`, `maxLines: 4`
- Responsive behavior: no custom breakpoint logic; simple flow layout
- Accessibility: `Semantics` is not heavily applied in this file beyond icons and text

#### EDEN-003 — Bible Search

- Source: `lib/features/bible/presentation/bible_search_screen.dart`
- Route: `/bible/search`
- Reached from: Home quick action “Search Scripture”, shell route direct via deep link, maybe from other modules
- Auth required: No
- Parent: `ShellRoute` within the shell, but this screen itself creates its own `Scaffold` with `AppBar`
- Child screens: none
- App bar: yes — `AppBar(title: Text('Search Scripture'))`
- Bottom nav: yes, though since the screen builds its own `Scaffold`, the shell is still present and the bottom nav stays active
- Drawer: none
- Tabs: none
- Main content: search form and result list
- Buttons: search submit icon button, arrow navigation
- Icons: `search_rounded`, `arrow_forward_rounded`
- Cards: no
- Lists: `ListView.builder` result list
- Forms: input field with search query
- Inputs: `TextField`, `TextInputAction.search`, search and prefix/suffix icon
- Images: none
- Empty states: initial hint text “Search the local Bible database by word, phrase, or reference.” and empty-runs message “No matching Scripture was found.”
- Loading states: `CircularProgressIndicator()` while results are computing
- Error states: “Search unavailable: …”
- Success states: result list populates with verse references
- Dialogs: none
- Bottom sheets: none
- FAB: none
- Navigation actions: no direct deep navigation from results; the screen itself does not navigate to verses
- Scroll behavior: `ListView.builder`
- Keyboard behavior: search is submitted with Enter and the arrow button
- Responsive behavior: standard single-column layout
- Accessibility: partly standard Material semantics, no explicit labels beyond default text

#### EDEN-004 — Deep Research

- Source: `lib/features/bible/presentation/deep_research_screen.dart`
- Route: `/bible/research`
- Reached from: daily verse “Research”, Home quick actions, Bible reader study tools, Scripture Explorer action “Prepare for Eden AI” does not open this screen directly
- Auth required: No
- Parent: `EdenShell`
- Child screens: none
- App bar: provided by shell
- Bottom nav: yes
- Drawer: none
- Tabs: none
- Main content: list of research domain cards based on DB metadata
- Buttons: none in the main flow
- Icons: check circle, info icon, research trust model metadata
- Cards: `Card` for research trust model and individual domain cards
- Lists: `for (final entry in report.categories.entries ...)` cards
- Forms: none
- Inputs: none
- Images: none
- Empty states: “UNAVAILABLE in this database edition” is displayed in text, not a dedicated empty widget
- Loading states: `CircularProgressIndicator()` while `inspectDatabase()` resolves
- Error states: “Research metadata is unavailable.”
- Success states: available categories render card-based metadata
- Dialogs: none
- Bottom sheets: none
- FAB: none
- Navigation actions: none
- Scroll behavior: `ListView`
- Keyboard behavior: none
- Responsive behavior: no custom adaptation
- Accessibility: low explicit semantics; mostly standard material text

#### EDEN-005 — Scripture Explorer

- Source: `lib/features/bible/presentation/scripture_explorer_screen.dart`
- Route: `/bible/explorer?book=...&chapter=...&verse=...`
- Reached from: verse bottom sheet action “Research this verse” and AI citation reference navigation
- Auth required: No
- Parent: not the shell route directly; it uses `GoRoute` under the shell but sets its own `Scaffold` with `AppBar`
- Child screens: none
- App bar: yes — `AppBar(title: Text('Scripture Explorer'))`
- Bottom nav: yes, because shell remains active while route content is within the shell
- Drawer: none
- Tabs: none
- Main content: selected verse, contextual surrounding verses, verified research domains, CTA to Eden AI
- Buttons: “Prepare for Eden AI” filled button
- Icons: `verified_outlined`, `auto_awesome_rounded`
- Cards: selected verse card, context section cards
- Lists: surrounding passage list and research domain list
- Forms: none
- Inputs: none
- Images: none
- Empty states: “This verse is not available in the current Bible edition.”
- Loading states: `CircularProgressIndicator()` while chapter loads
- Error states: “Scripture could not be loaded: …”
- Success states: selected verse card and context passed render
- Dialogs: none
- Bottom sheets: none
- FAB: none
- Navigation actions: direct push to `/eden-ai` with context label
- Scroll behavior: `ListView`
- Keyboard behavior: none
- Responsive behavior: standard vertical flow
- Accessibility: minimal explicit labeling

#### EDEN-006 — Eden AI

- Source: `lib/features/eden_ai/presentation/eden_ai_screen.dart`
- Route: `/eden-ai`
- Reached from: bottom nav floating action, home AI cards, daily verse action, profile, Bible verse actions
- Auth required: yes, enforced at runtime in widget build
- Parent: `EdenShell`
- Child widgets: `_AuthenticationGate`, `_ConfigurationGate`, `_ModeSelector`, `_TranslationSelector`, `_StudyContextControl`, `_ConversationList`, `_MessageBubble`, `_CitationRow`, `_Composer`, `_ResearchTrail`, `_ContextStrip`, `_IncognitoNotice`, `_ErrorBanner`
- App bar: yes, custom title “Eden AI” and subtitle “Bible Research Assistant”; actions include history and popup menu with incognito toggle
- Bottom nav: yes, the route is one of the shell destinations; in the shell, it is the floating action button destination
- Drawer: none
- Tabs: none
- Main content: conversation interface with study context controls and composer
- Buttons: mode selector, translation selector, history icon, incognito menu item, send button, stop button, retry button, citation chips, rename/delete conversation actions
- Icons: `history_rounded`, `menu_book_rounded`, `lock_outline_rounded`, `source_outlined`, `check_circle_outline_rounded`, `copy_rounded`, `arrow_upward_rounded`, `stop_rounded`
- Cards: message bubbles are `Card`s with colored backgrounds based on author
- Lists: conversation list and research trail list; history bottom sheet uses `ListView`
- Forms: text field composer, dropdowns, toggle controls, checkboxes
- Inputs: text field with max length 12000; not using `TextFormField`
- Images: none
- Empty states: initial message “Ask a question about Scripture to begin.”
- Loading states: `LinearProgressIndicator()` during context prep, `isLoading` send state, and streaming placeholder per message
- Error states: `_ErrorBanner` with retry; also failed message rows show retry
- Success states: successful AI response and citations; conversation persists when not incognito
- Dialogs: rename conversation dialog, history bottom sheet
- Bottom sheets: history bottom sheet, not a general sheet for settings
- Floating action buttons: main shell’s center FAB opens Eden AI; inside composer there is a filled icon button for send and a filled stop button while generating
- Navigation actions: open citations via `/bible/explorer` and external route with query parameters
- Scroll behavior: conversation list is `ListView.builder`; composer stays docked at bottom via `Material` with bottom insets
- Keyboard behavior: `FocusNode` is used, request focus after submit; composer supports multiple lines and includes `TextInputAction` via default behavior
- Responsive behavior: conversation bubbles use `ConstrainedBox(maxWidth: 720)` and responsive width
- Accessibility: `Semantics(label: 'Send question', button: true)` added to the send button; other controls are mostly standard Material semantics

#### EDEN-007 — Settings

- Source: `lib/features/settings/presentation/settings_screen.dart`
- Route: `/settings`
- Reached from: shell bottom nav “Settings” and profile “Settings” action tile
- Auth required: No
- Parent: `EdenShell`
- Child widgets: `_SectionTitle`
- App bar: provided by shell
- Bottom nav: yes
- Drawer: none
- Tabs: none
- Main content: `ListView` with grouped settings sections
- Buttons: reset settings action, retry for error states
- Icons: `restore_outlined`, `cloud_off_outlined`, `info_outline_rounded`
- Cards: none in a card-driven layout; uses `ListTile` and `RadioListTile`
- Lists: vertical list of grouped settings
- Forms: radio group + switches + reset confirmation dialog
- Inputs: theme selection radio list; switches for verse numbers and remember last position; disabled notifications switch
- Images: none
- Empty states: not present
- Loading states: `CircularProgressIndicator()` while settings load
- Error states: `errorMessage` displayed in red above sections; retry button if provider errors
- Success states: settings values apply to provider state
- Dialogs: reset confirmation `AlertDialog`
- Bottom sheets: none
- FAB: none
- Navigation actions: none outbound beyond settings logic
- Scroll behavior: standard `ListView`
- Keyboard behavior: none explicit
- Responsive behavior: simple list flow
- Accessibility: radio list tiles, switch list tiles, default semantics; not much custom labeling

#### EDEN-008 — Profile

- Source: `lib/features/profile/presentation/profile_screen.dart`
- Route: `/profile`
- Reached from: shell bottom nav “Profile”, home AI card, profile signed-out state sign in button, and account-related actions
- Auth required: conditional at runtime; if unauthenticated, a signed-out view is shown
- Parent: `EdenShell`
- Child widgets: `_ProfileLoading`, `_ProfileError`, `_MissingProfile`, `_StateMessage`, `_SignedOutProfile`, `_SignedInProfile`, `_ProfileStudyOverview`, `_ProfileSection`, `_InfoTile`, `_ActionTile`, `_StatusChip`, `_SignOutButton`, `_ProfileAvatar`, `_EditDisplayNameDialog`, `_AccountSecurityDialog`
- App bar: provided by shell
- Bottom nav: yes
- Drawer: none
- Tabs: none
- Main content: list-based profile details and action groups
- Buttons: Sign in, Edit profile, Sign out, change profile photo, update email/password
- Icons: `badge_outlined`, `alternate_email_rounded`, `lock_outline_rounded`, `shield_outlined`, `menu_book_outlined`, `auto_awesome_outlined`, `notifications_none_rounded`, `tune_rounded`, `info_outline_rounded`, `logout_rounded`
- Cards: multiple sections are inside cards with dividers
- Lists: account tiles and action tiles
- Forms: name edit and account security dialogs include `Form` and `TextFormField`
- Inputs: editable name, new email, new password
- Images: avatar network image with fallback initials
- Empty states: missing profile message
- Loading states: profile loading spinner and study summary spinner
- Error states: profile unavailable and maybe `cloud_off_outlined` state message
- Success states: profile updates and sign-out result messages
- Dialogs: edit display name and account security dialogs; sign-out confirm dialog
- Bottom sheets: none
- FAB: none
- Navigation actions: `context.go('/bible')`, `/eden-ai`, `/notifications`, `/settings`, `context.push('/auth/login')`
- Scroll behavior: `ListView`
- Keyboard behavior: name-field validation and text input; no custom keyboard actions beyond `TextInputAction.done`
- Responsive behavior: constrained width at top center on larger screens; otherwise vertical list
- Accessibility: `Semantics(button: true, label: 'Change profile photo')`, `Semantics` around avatar, `Tooltip` on profile photo actions; good use of `Semantics` compared with the rest of the app

#### EDEN-009 — Notifications

- Source: `lib/features/notifications/presentation/notifications_screen.dart`
- Route: `/notifications`
- Reached from: app bar notifications action (`IconButton` in shell)
- Auth required: No
- Parent: top-level route, not inside shell
- Child screens: none
- App bar: yes — custom app bar with title “Notifications” and action “Read all”
- Bottom nav: none, because route is outside the `ShellRoute`
- Drawer: none
- Tabs: none
- Main content: list of notification items
- Buttons: “Read all” and list item tap states
- Icons: `notifications_none_rounded`, `notifications_active_rounded`
- Cards: none
- Lists: `ListView` of `ListTile`
- Forms: none
- Inputs: none
- Images: none
- Empty states: “No notifications”
- Loading states: spinner while notifications load
- Error states: retry button if loading fails
- Success states: items display with unread/read state styling
- Dialogs: none
- Bottom sheets: none
- FAB: none
- Navigation actions: item taps mark items as read
- Scroll behavior: `ListView`
- Keyboard behavior: none
- Responsive behavior: standard list
- Accessibility: standard Material list semantics

#### EDEN-010 — Login

- Source: `lib/features/authentication/presentation/authentication_screen.dart`
- Route: `/auth/login`
- Reached from: `Eden AI` auth gate, profile signed-out state, direct route if typed
- Auth required: no (pre-auth)
- Parent: top-level route
- Main content: email + password form
- Buttons: Sign in, Forgot password?
- Inputs: email and password fields
- Empty states: no dedicated empty state
- Loading states: button uses `CircularProgressIndicator` while authenticating
- Error states: `authState.message` displayed in red
- Success states: if authentication works, auth state provider updates user and route state changes via watched values
- Password visibility: not implemented; field uses `obscureText: true` with no toggle
- Validation: only blank field check is performed before submit; no robust form validation on the client side
- Accessibility: standard materials with no custom semantics

#### EDEN-011 — Register

- Source: `lib/features/authentication/presentation/authentication_screen.dart`
- Route: `/auth/register`
- Reached from: `Eden AI` auth gate and direct route
- Auth required: no (pre-auth)
- Parent: top-level route
- Main content: email + password + full name form
- Buttons: Register
- Inputs: email, password, full name
- Empty states: none
- Loading states: button spinner while authenticating
- Error states: `authState.message` shown in red
- Success states: registration updates auth provider
- Validation: no explicit name validation, email or password empty check only
- Password visibility: not implemented
- Accessibility: default Material form semantics

---

## 3. CURRENT DESIGN SYSTEM

### Colors

The app establishes a central color system in `lib/app/app_theme.dart`:

- Primary: `EdenColors.blue` = `#1769AA`
- Secondary: not a separate custom secondary token; uses Material 3 color scheme seeded from primary color
- Tertiary: not explicitly defined; derived from color scheme
- Background: `EdenColors.canvas` = `#F7FAFD` for light mode; dark mode uses `#081C2E`
- Surface: light `Colors.white`; dark `#102A43`
- Card color: theme default plus some usage of `primaryContainer` or `secondaryContainer`
- Text primary: `EdenColors.ink` = `#102A43`
- Muted text: `EdenColors.muted` = `#627D98`
- Border/divider: `Theme.of(context).dividerColor` and default theme border styles
- Error: `Theme.of(context).colorScheme.error`; not custom-defined centrally
- Success: not intentionally assigned as a custom token; uses Material defaults in dialogs/buttons or implicit green semantics in some nature of icons
- Warning: not explicitly defined as custom token
- AI-specific colors: `secondaryContainer` and `surfaceContainerHighest` are used for message bubbles in Eden AI
- Bible-specific colors: `primary` and `primaryContainer` in daily verse and selected Bible passages

Important implementation pattern:

- Theme colors are centralized, but some widgets still use hardcoded colors such as `Colors.white`, `Colors.white70`, and direct `Card` color assignments
- Mixed use of custom tokens and Material hue roles makes the system feel semi-centralized but not fully standardized

### Theme and Material 3 configuration

`EdenTheme._theme()` sets:

- `useMaterial3: true`
- `scaffoldBackgroundColor` = light `#F7FAFD`, dark `#081C2E`
- `appBarTheme.backgroundColor` = light `#F7FAFD`, dark `#081C2E`
- `cardTheme.shape` = `RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))`
- `inputDecorationTheme.fillColor` = white or dark navy fill
- `inputDecorationTheme.border` = `OutlineInputBorder` with rounded corners and no border side

This is the closest thing to a design system in the app. It is not a large theme system with semantic tokens beyond a small palette and some theme defaults.

### Design tokens actually present

- Primary blue family: `blue`, `deepBlue`, `softBlue`
- Background: `canvas`
- Text: `ink`, `muted`
- Theme-driven surfaces and containers derived from the color scheme

### Notable inconsistencies

- `Home` daily verse uses a full blue card with white text, whereas other cards often use standard theme background cards
- `Eden AI` bubble backgrounds use `primaryContainer` and `surfaceContainerHighest`, which is visually different from the app’s more uniform blue-attributed cards
- `Settings` uses `RadioListTile` and `SwitchListTile` without a unified card wrapper; this differs from the card-heavy dashboard sections elsewhere
- Many widgets still rely on inline `TextStyle` and `Colors.white` rather than the shared theme

---

## 4. TYPOGRAPHY AUDIT

### Font families

- No custom font family is set in `pubspec.yaml`
- No font files are present in a declared `fonts` section
- No font assets are referenced in `flutter:` configuration
- The application is primarily using default Material 3 typography

### Text style behavior

- `Theme.of(context).textTheme.*` is used throughout the app
- Some widgets override specific weight and size inline, such as:
  - `headlineMedium` and `headlineSmall` with `fontWeight: FontWeight.w800`
  - `titleMedium`, `titleLarge`, `labelLarge`, `labelSmall` styling
  - manual `TextStyle(fontSize: 20, height: 1.35, fontWeight: FontWeight.w700)` inside the daily verse card
- The Bible reader sets verse text using direct `TextStyle(fontSize: fontSize, height: 1.55)` and verse numbers with `fontSize: fontSize * 0.7`, `fontWeight: FontWeight.w700`, and primary color

### Heading hierarchy observed in code

- Home: greeting uses `headlineMedium`
- Settings: `headlineSmall` title
- Bible/Explorer: `headlineSmall` headings
- Profile: `headlineSmall` and `titleLarge` patterns
- AI: title uses `fontWeight: FontWeight.w800` and subtitle `fontSize: 12`

### Body typographic behavior

- Standard Material `TextTheme` plus direct inline overrides for card content
- `ListTile` text is used heavily for many sections, especially profile and settings
- Bible text is not a styled “Bible text” component but a direct `Text.rich` with a verse number span and main text span

### Special typography areas

- Bible verse number styling: explicit `fontSize: fontSize * 0.7`, `fontWeight: FontWeight.w700`, color primary
- AI response text: `SelectableText` for response content; citations appear as `ActionChip`
- Error text: `TextStyle(color: Theme.of(context).colorScheme.error)` in auth and settings
- Captions and labels: built from Material theme defaults, sometimes with small uppercase labels such as “DAILY SCRIPTURE”

### Typography system status

This is not a centralized custom typography system. It is a pragmatic mixture of:

- default Material 3 text theme
- a small number of inline text overrides
- per-screen custom headings and lists

No custom font scale token or spacing/typography scale is declared in code.

---

## 5. SPACING AUDIT

### Observed spacing patterns

The project uses common Flutter spacing constants repeated throughout the codebase:

- 4px: small gaps in list layouts
- 6px: line spacing and compact label spacing
- 8px: default vertical/horizontal spacing in cards and list rows
- 12px: common gap between form fields and list items
- 16px: common padding and card content spacing
- 18px: list item and content padding in some cards
- 20px: common screen padding and list padding
- 22px: large card padding in daily verse
- 24px: large vertical spacing between sections
- 28px: large content padding for empty/error states
- 32px: some larger section separation

### Repeated spacing patterns in actual code

- `ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 28))` in Home
- `padding: const EdgeInsets.all(20)` on many screens
- `const SizedBox(height: 12)` between form fields and sections
- `const EdgeInsets.only(top: 22, bottom: 10)` as section titles
- `const EdgeInsets.all(16)` used often in cards and row content

### Spacing system status

There is not a dedicated spacing scale class or theme extension. The spacing system is ad hoc but relatively consistent within a small scale. It is mostly based on standard Flutter dimensions rather than a design-token system.

### Inconsistencies

- Home uses tighter, more card-based spacing than Settings, which uses a more listy density
- The daily verse card uses a much heavier inner padding and larger text than the typical `ListTile`
- `AI` composer and conversation list use a different spacing rhythm than the rest of the app

---

## 6. COMPONENT AUDIT

### Reusable UI components found in source

1. `HomeSectionTitle` — `lib/features/home/presentation/widgets/home_widgets.dart`
   - Purpose: section headings on home
   - Uses: Home screen
   - Visual: simple `Text` with weight 800 and spacing

2. `DailyVerseCard` — same file
   - Purpose: a full-width blue CTA tile showing daily scripture
   - Uses: Home screen
   - Visual: blue card with white text, action buttons, icon and verse reference

3. `ContinueReadingCard` — same file
   - Purpose: reading progress CTA
   - Uses: Home screen
   - Visual: `Card` with `ListTile` and trailing chevron

4. `QuickActions` / `_Action` — same file
   - Purpose: button cluster for Bible, Search, Research, Eden AI, Notifications
   - Uses: Home screen
   - Visual: wrapped `OutlinedButton.icon` layout

5. `HomeAiCard` — same file
   - Purpose: AI entry point card on home
   - Uses: Home screen
   - Visual: secondary container card with `ListTile`

6. `HomeEmptyCard` — same file
   - Purpose: empty-state card for missing study or explorer state
   - Uses: Home screen
   - Visual: row-based icon + title + message card

7. `_SectionTitle` — `lib/features/settings/presentation/settings_screen.dart`
   - Purpose: settings section headers
   - Uses: Settings screen
   - Visual: text with medium title styling

8. `_ProfileSection` — `lib/features/profile/presentation/profile_screen.dart`
   - Purpose: grouped profile content blocks
   - Uses: Profile screen
   - Visual: title with grouped `Card` + dividers

9. `_InfoTile` — `lib/features/profile/presentation/profile_screen.dart`
   - Purpose: static info row with icon and subtitle
   - Uses: profile details and about section

10. `_ActionTile` — same file
   - Purpose: interactive action row for navigation
   - Uses: profile and account links

11. `_StatusChip` — same file
   - Purpose: account status badges
   - Uses: profile header

12. `_ProfileAvatar` — same file
   - Purpose: avatar stack with fallback or photo image
   - Uses: profile header

13. `_StateMessage` — same file
   - Purpose: error/missing state card for profile
   - Uses: profile loading, error, missing profile states

14. `_Composer` — `lib/features/eden_ai/presentation/eden_ai_screen.dart`
   - Purpose: bottom composer area for AI
   - Uses: AI screen
   - Visual: bottom sheet-like input panel with `Material` elevation and `TextField`

15. `_MessageBubble` — same file
   - Purpose: user/assistant chat bubble
   - Uses: AI conversation list
   - Visual: `Card` with colored backgrounds and optional citation row

16. `_CitationRow` — same file
   - Purpose: chip row of scripture citations
   - Uses: AI responses with citations

17. `_ReaderToolbar` — `lib/features/bible/presentation/bible_reader_screen.dart`
   - Purpose: chapter selector and text-size controls
   - Uses: Bible reader

18. `_StudyToolsPanel` — same file
   - Purpose: research availability / database metadata card
   - Uses: Bible reader in study mode

19. `_Unavailable` / `_Message` / `_ResearchUnavailable` — in Bible and AI components
   - Purpose: generic fallback message views
   - Uses: multiple screens

### Duplicate or near-duplicate patterns

- Several screens implement re-used “empty or unavailable” patterns with custom local widgets rather than a shared generic state component
- `HomeEmptyCard`, `_StateMessage`, `_Unavailable`, and `_Message` all cover similar “this thing is empty or unavailable” states but with different visual patterns
- `Settings` and `Profile` both use list-based group sections, but each implements them separately rather than sharing a more formal section widget
- `Card` patterns appear repeatedly but are not a single standardized card component

---

## 7. NAVIGATION UX AUDIT

### Initial route

- `initialLocation: '/home'` in `lib/app/router.dart`

### Navigation model

The app uses a `GoRouter` with a `ShellRoute`:

```
EDEN
├── ShellRoute
│   ├── /home -> HomeScreen
│   ├── /bible -> BibleReaderScreen
│   ├── /bible/search -> BibleSearchScreen
│   ├── /bible/research -> DeepResearchScreen
│   ├── /bible/explorer -> ScriptureExplorerScreen
│   ├── /eden-ai -> EdenAiScreen
│   ├── /settings -> SettingsScreen
│   └── /profile -> ProfileScreen
├── /notifications -> NotificationsScreen
├── /auth/login -> AuthenticationScreen(mode: 'login')
└── /auth/register -> AuthenticationScreen(mode: 'register')
```

### Auth flow

- No route guard is set in router configuration
- The AI screen checks authentication in the widget itself (`authState.status != AuthenticationStatus.authenticated`)
- Profile screen also checks auth state and renders a signed-out experience if not authenticated
- Authentication flow is not a full guarded flow; it is route-driven and state-driven

### Registration and login

- Both login and register use the same `AuthenticationScreen` with a mode value passed in
- The form is simple: email, password, and optional full name
- A Supabase configuration gate is used: if no Supabase URL and anon key are configured, the authentication UI displays a warning card and disables the action button

### Password reset

- `AuthenticationScreen` includes “Forgot password?”
- `_resetPassword()` calls repository method if configured and email field is non-empty
- It shows a `SnackBar` on success: “Password reset email requested.”

### Bottom navigation and shell

- `EdenShell.destinations` contains 5 items:
  - Home
  - Bible
  - Eden AI
  - Settings
  - Profile
- The AI destination is rendered as a `FloatingActionButton` in the center of the shell
- Notifications is not part of the main bottom nav; it is accessible from the shell app bar action

### Back behavior

- Uses default `GoRouter` back stack semantics
- The shell uses `context.go(...)` for navigation between destinations, which replaces the route rather than pushing a new stack frame
- Some screens use `context.push(...)` for notifications and auth actions, so they are additive

### Route guards

- Not implemented in the router
- “Referenced but not currently implemented.” for any formal auth guard or redirect flow beyond local widget checks

### Deep links

- Query-parameter-based deep links exist for AI context and Bible explorer context:
  - `/eden-ai?context=...`
  - `/eden-ai?conversation=...`
  - `/bible/explorer?book=...&chapter=...&verse=...`
- These are implemented via `Uri(...queryParameters: ...)` and `context.push(...)`

### AI navigation

- AI can be entered from multiple places, not just a dedicated nav screen
- AI output citations can navigate to `/bible/explorer`
- History bottom sheet loads previous conversations and navigates to the same AI route with a conversation ID

### Bible navigation

- Travel between books, chapters, and verse research flows uses local route parameters and the location state in the reader
- Bible search and explorer are separate screens linked through the verse action sheet

### Profile and settings navigation

- Settings and profile are main shell routes and also reachable from profile action tiles
- No drawer navigation is implemented

---

## 8. HOME SCREEN FORENSIC AUDIT

### Home content and hierarchy

The Home screen is implemented in `lib/features/home/presentation/home_screen.dart` and `home_widgets.dart`.

Visual hierarchy:

1. Greeting text at the top
2. Secondary tagline: “Read. Study. Research Scripture.”
3. A next-step card with primary emphasis
4. Daily Scripture spotlight card
5. Continue reading card
6. Quick actions cluster
7. My study section
8. Eden AI card
9. Scripture Explorer empty-state card

### Data dependencies

Home data comes from `homeDashboardProvider`, backed by `homeActivityServiceProvider` which combines:

- `BibleRepository`
- `UserStudyRepository`
- offline status and basic study summary

### Loading, error, empty states

- Loading: `CircularProgressIndicator()`
- Error: `_HomeError(message: 'Home data is unavailable: ...')`
- Empty: My study and Scripture Explorer cards show an empty-state card with specific content

### Daily verse

- `DailyVerseCard` renders a large blue card with white lettering
- Contains:
  - icon
  - label “DAILY SCRIPTURE”
  - verse reference
  - verse text
  - date text
  - action buttons: Read, Research, Copy verse, Ask Eden AI
- The card uses `Clipboard.setData` and a snackbar on copy

### Continue reading

- `ContinueReadingCard` is a `ListTile` with the text:
  - “START READING” or “CONTINUE READING”
  - subtitle reflects progress or absence of progress
- route: `/bible`

### Quick actions

Buttons include:

- Read Bible
- Search Scripture
- Research
- Ask Eden AI
- Notifications

### Study summary

Shown as a card with counts for bookmarks, highlights, notes. This is a valid home-level study overview.

### AI and research entry points

- `HomeAiCard` is a secondary-container card that says “ASK EDEN AI” and “Create an account to unlock authenticated AI Bible research.”
- This is a strong visual cue that AI is gated by account status

### Offline state

Home displays:

- `if (data.isOffline) const Padding(... child: Text('OFFLINE · Bible and saved study remain available.'))`

### Scroll behavior

- Standard `ListView` with vertical sections
- No nested scrolling or tabbed content

### Notable design behavior

- The home screen is more visually stacked and promotional than the rest of the app, with more card density and larger emphasis on blue calling cards
- The screen mixes static section headings with dense content cards, but does not have a dedicated header image or hero image

---

## 9. BIBLE SCREEN FORENSIC AUDIT

### Bible reader state and behavior

The Bible reader is built in `BibleReaderScreen` and uses:

- `availableLocations()` to fetch books and chapters
- `latestProgress()` to restore a reading position if configured
- `loadChapter(book: chapter)` to fetch verse list for selection
- `settingsProvider` to read `showVerseNumbers` and `rememberLastPosition`

### Reader controls

Reader toolbar includes:

- book/chapter dropdown selector
- text size decrease/increase
- study tools toggle icon

### Verse display behavior

- Each verse is rendered with `Text.rich` and `TextSpan`
- Verse numbers are displayed when `showVerseNumbers` is true
- Number style: `fontSize: fontSize * 0.7`, weight 700, primary color
- Verse text style: `fontSize: fontSize`, `height: 1.55`

### Reading state and progress

- `rememberLastPosition` saves the last book/chapter to the user's study repository
- The screen records progress with `_recordProgress()`
- On subsequent loads, it restores the last saved location if valid

### Study tools panel

- Appears when `studyMode` is enabled
- It uses `DatabaseDiagnostics` from the Bible repository to analyze tables
- Available categories include Strong's tables, lexicon tables, morphology tables, cross-reference tables, geography tables, topic tables
- `Deep research` route is offered via button inside the panel

### Verse interaction

On long press of a verse, a bottom sheet with actions appears:

- Ask Eden AI
- Research this verse
- Bookmark
- Highlight
- Add note

This is the strongest contextual Bible interaction in the app.

### Notes and annotations

- Add note opens an `AlertDialog`
- Note input is a simple `TextField` with `maxLines: 4`
- Notes are saved using `userStudyRepositoryProvider.saveNote(...)`

### Search and research screens

- Search screen at `/bible/search`
- Deep research screen at `/bible/research`
- Explorer screen at `/bible/explorer`

### Search behavior

- Search is local Bible DB search; text query enters a repository method
- Search results are rendered as a list of verse entries with verse number and passage text
- No advanced filters, facets, or suggestion chips are present

### Research behavior

- DB metadata view shows domain availability and provenance labels such as “SOURCE”, “DERIVED”, and “UNAVAILABLE”
- The app does not present a large research engine or complex card-based corpus; it is a metadata report rather than a visual explorer

### Main Bible screen states

- Loading: spinner while DB loads or chapter loads
- Empty: “No verses were returned for this chapter.”
- Error: “Bible data could not be loaded ...”
- Offline: no explicit offline reader state is visible except Home warning and saved progress semantics

### Bible UX notes

- There is no dedicated reader drawer or hero chapter view; it is a basic scrolling passage list
- There are no non-text visual chapter separators beyond the list; the verse list is simple vertical text with line spacing
- There are no explicit bookmarking, highlighting, or notes overlays in the main reader beyond the contextual long-press menu

---

## 10. EDEN AI FORENSIC AUDIT

### AI access and gates

`EdenAiScreen` requires authentication in code:

- If not authenticated: `AuthenticationGate` screen with “Eden AI requires an account”
- If config is missing: `ConfigurationGate` with message “The Eden AI gateway is not configured for this build.”

### AI modes

Supported modes in `EdenAiMode`:

- `ask`
- `study`
- `research`
- `compare`
- `wordStudy`
- `deepStudy`

UI mode selector shows labels:

- Ask
- Study
- Research
- Compare
- Word study
- Deep study

### Conversation system

- Messages are represented by `EdenAiMessage` with `text` and `fromUser`
- The conversation list is a `ListView.builder`
- User messages and AI messages are displayed as `Card`s with the color determined by message author

### AI message patterns

- User messages: primary container color
- AI messages: `surfaceContainerHighest`
- Response row includes copy button when not from user
- Failed messages show a retry action
- Citation row is displayed only when citations exist
- AI responses with `SelectableText` allow selection and copy

### Streaming and loading state

- `chat.isPreparingContext` shows a `LinearProgressIndicator()`
- `chat.isLoading` toggles the composer from send button to stop button
- Messages with `EdenAiMessageStatus.streaming` and empty text show a loading indicator
- This indicates the screen is capable of streaming or progressive generation, though the exact back-end streaming UI is not visualized beyond the loading pattern

### Context controls

- `Study context` expansion tile with toggles for notes, bookmarks, and highlights
- A source strip shows context items and translation information
- A research trail expansion tile shows steps for the current research flow

### Incognito mode

- The popup menu includes “Incognito mode”
- When toggled, a notice reads: “Incognito: conversation and research records will not be persisted.”

### History and persistence

- History icon opens a bottom sheet listing saved conversations
- Renaming and deleting conversations is implemented
- Conversation IDs are passed via query parameter when navigating to the AI route

### Citation behavior

- Citations are represented by `ActionChip` with a book/chapter/verse reference and verification marks
- Tapping a citation calls `_openCitation()` and navigates to `/bible/explorer`

### Composer

- input field with multiline support
- max length 12000
- “Question” label and hint “Ask Eden AI about Scripture...”
- send icon button with `Semantics(label: 'Send question', button: true)`
- stop button during generation

### Config states

- Missing AI gateway config is explicitly guarded
- The app warns the user if the runtime environment is not configured

### AI UX status

This is one of the more developed UI surfaces in the app. It includes structured conversation UI, citations, research context, incognito control, route-based context, and persistent history.

--

## 11. PROFILE AUDIT

### Profile screens and states

The profile screen uses runtime state detection:

- unauthenticated -> signed-out profile state
- loading -> spinner
- error -> `_ProfileError`
- missing profile data -> `_MissingProfile`
- authenticated -> signed-in profile state

### Signed-out state

- Card-like centered content
- avatar fallback “?” with a large initial circle
- heading: “Your Eden profile”
- message: “Sign in to keep your personal study connected across Eden.”
- CTA: filled button with sign in icon

### Signed-in state

- large avatar with fallback initials and optional `Image.network`
- display name and email
- account status chips
- edit profile button
- profile sections: Account, Study overview, Your Eden, Preferences, About Eden
- sign-out button at the bottom

### Study overview

- book, bookmark, note counts
- current reading progress and last read chapter information

### Account actions

- Display name edit dialog
- Account security dialog to update email or password
- Sign-out confirmation dialog

### Security and privacy messaging

- “Your account is protected by Supabase Auth and row-level security”
- Account security instructions and update dialogs are present

### Accessibility and behavior

- The avatar has semantics and tooltip for profile photo action
- Many sections are accessible by default through Material `ListTile`

---

## 12. SETTINGS AUDIT

### Settings sections

- Appearance
  - theme selector: System theme, Light theme, Dark theme
- Bible reading
  - Show verse numbers
  - Remember last position
- Notifications
  - Daily Scripture reminders is present as a disabled `SwitchListTile` with subtitle “Unavailable until notification permissions and scheduling are supported.”
- Data
  - Reset settings
- Synchronization
  - Local-only settings note
- About
  - Eden Bible and version number

### Theme settings

- The app uses `ThemeMode` values from Flutter and stores them in `SettingsState`
- Theme is applied through `EdenApp` by watching `settingsProvider`

### State management and reset

- Reset prompt confirms the action before resetting only the four main settings values
- A `SettingsController` likely manages state persistence via repository objects

### Visual pattern

- Settings is implemented as a list with grouped text headers and standard Material list controls
- This is visually less card-heavy and more form-oriented than the Home screen

---

## 13. AUTHENTICATION UX AUDIT

### Authentication state model

`AuthenticationStatus` values:

- unauthenticated
- authenticating
- authenticated
- error

### Auth UI

The same `AuthenticationScreen` implements both login and register modes:

- Login: email + password
- Register: email + password + full name
- Submit buttons are disabled while authenticating
- Error banner is a red text under the form

### Graceful configuration handling

If `AppConfig.hasSupabaseConfig` is false, the screen shows:

- a warning card explaining Supabase is unavailable
- the submit button is disabled
- a bottom text line stating the build lacks configuration

### Password reset behavior

- A reset email is triggered when email field has content and repository supports it
- The app shows `SnackBar(content: Text('Password reset email requested.'))`

### Form validation

There is minimal validation:

- empty email or password prevents submit
- profile name editing uses stronger validation in the profile dialog
- security update dialogs validate email and password length when updating account security

### Not currently implemented

- password visibility toggle
- forgot password flow with dedicated screen
- full auth redirect flow
- robust form validation or inline field error states for login/register screens

---

## 14. STATE AUDIT

### Loading states

Observed across major screens:

- Home: spinner while home dashboard loads
- Bible: spinner while locations and chapter content load
- AI: `LinearProgressIndicator` while preparing context and while streaming/processing
- Profile: spinner for profile load and study summary load
- Settings: spinner while settings load
- Notifications: spinner while notifications load

### Empty states

- Home: My study empty card; Scripture Explorer empty card
- Bible search: “No matching Scripture was found.”
- Bible reader: “No verses were returned for this chapter.”
- AI: “Ask a question about Scripture to begin.”
- Notifications: “No notifications”
- Profile: missing profile message
- Deep research: no dedicated empty state, but values can show “UNAVAILABLE in this database edition”

### Error states

- Home: home data unavailable text
- Bible: database or chapter unavailable message
- AI: error banner and failed message row with retry
- Settings: error message in red and retry button
- Profile: profile unavailable or missing profile state message
- Notifications: retry button

### Success states

- Successful data loads show the actual screen content
- AI responses show the answer and citations
- Profile updates and sign-out success are shown through snackbars or updated UI
- Settings changes immediately apply to the provider state

### Offline behavior

- Home shows offline notice text
- AI and Bible data are treated as local and database-backed; app does not show a full offline modal or offline-first shell

### Authenticated vs unauthenticated behavior

- AI and profile explicitly change behavior based on auth state
- Settings and Bible remain accessible without authentication
- Notifications route does not explicitly enforce auth

### Disabled controls

- Authentication submit disables when auth is in progress
- Profile sign-out button disables while signing out
- Some settings toggle is disabled when the feature is unavailable
- AI send button disables when the composer is empty or generation is in progress

---

## 15. ACCESSIBILITY AUDIT

### Evidence found in source

- `Semantics(label: 'Send question', button: true, child: IconButton.filled(...))` in `EdenAiScreen`
- `Semantics(button: true, label: 'Change profile photo', child: InkWell(...))` in profile avatar
- `tooltip` on many icon buttons, such as notifications, search, text controls, and history
- `TextField` and `TextFormField` labels are used in many forms
- `PopupMenuButton` includes tooltip and labels in item labels

### Not observed in the static code

- explicit `Semantics` labels across many screens
- `FocusTraversalGroup` or specialized keyboard navigation patterns
- explicit minimum touch target sizing beyond default Material controls
- custom contrast overrides other than theme colors and standard Material contrast
- `MediaQuery.textScaler` or large text adaptation hooks beyond default Flutter behavior

### Accessibility status

The app contains some good basic semantics and tooltip coverage, but it is not systematically accessibility-first. Many screens rely on default Material semantics and contain no explicit accessibility descriptions beyond the basic text and icons.

---

## 16. RESPONSIVE UI AUDIT

### Evidence of responsive handling

- `LayoutBuilder` / `MediaQuery` / adaptive breakpoints are not extensively used
- `ConstrainedBox(maxWidth: 680)` used in profile sections and some central content layouts
- `ConstrainedBox(maxWidth: 720)` used for AI message bubbles to keep them readable on larger screens
- `ListView` and `Wrap` are used for flexible content flow

### Responsiveness observations

- The app is mostly a single-column vertical layout designed around phone-like widths
- There is no explicit tablet breakpoint logic or alternate layout set
- Some screens intentionally constrain content width at the top, but not a full responsive system
- `QuickActions` in Home uses a `Wrap` with fixed width 158 for each button, which is somewhat flexible but still screen-size dependent

### Landscape behavior

- Not explicitly handled in source
- No obvious `OrientationBuilder` or conditional layout for landscape

### Responsive implementation status

The app is mostly responsive by default Flutter behavior, not by dedicated design responsive logic. It is not a fully adaptive app system.

---

## 17. ANIMATION & MOTION AUDIT

### Observed animations and motion

- `AnimatedSwitcher` is used in the Bible reader to swap reader content when chapter changes
- `LinearProgressIndicator` is used as loading motion for AI and Bible database tasks
- `CircularProgressIndicator` is used widely as loading feedback
- `MaterialBanner` is a built-in motion pattern for AI errors
- `PopupMenuButton`, `ExpansionTile`, and bottom sheets provide standard motion behavior from Material widgets
- `IconButton` and chips support standard Material motion; no custom custom animations are present for app-level transitions

### Not found in code

- `AnimatedContainer`
- `Hero`
- `FadeTransition`
- `SlideTransition`
- `ScaleTransition`
- `Shimmer` load effect
- custom page transition animations
- special splash or onboarding motion sequences

### AI streaming motion

- The UI indicates streaming through progressive loading and changing message status, but no explicit animating text stream is coded in this layer beyond the loading indicator

---

## 18. ICONOGRAPHY AUDIT

### Icon library

- Uses Material icons throughout the app
- No custom SVG asset library or icon set is declared in the repo structure
- `Icons.*` is the main visual language

### Common icon usage

- Home: `home_rounded`, `menu_book_rounded`, `auto_awesome_rounded`, `play_circle_outline_rounded`
- Bible: `text_decrease_rounded`, `text_increase_rounded`, `bookmark_add_outlined`, `palette_outlined`, `note_add_outlined`
- AI: `history_rounded`, `lock_outline_rounded`, `source_outlined`, `copy_rounded`, `arrow_upward_rounded`, `stop_rounded`
- Profile: `edit_outlined`, `logout_rounded`, `verified_user_outlined`, `shield_outlined`
- Settings: `restore_outlined`, `info_outline_rounded`, `cloud_off_outlined`

### Icon style consistency

- Mostly consistent Material rounding and soft UI style
- There are some mixed filled vs outlined icons, but the app largely uses a modern Material icon system without heavy custom iconography

### Notable pattern

- The app’s icon style is mostly consistent, but some cards and actions mix filled and outlined icons for similar semantic meaning

---

## 19. FORMS & INPUT AUDIT

### Input fields observed

1. Authentication form
   - Email field: `TextField` with `keyboardType: TextInputType.emailAddress`
   - Password field: `obscureText: true`
   - Name field in registration mode: plain `TextField`
   - Buttons: filled primary action and secondary “Forgot password?”

2. Bible note dialog
   - `TextField` with `maxLines: 4`, `autofocus: true`

3. Profile display name dialog
   - `TextFormField` with validation and `maxLength: 80`
   - `AutovalidateMode.onUserInteraction`

4. Account security dialog
   - Two text fields: new email and new password; no password visibility toggle

5. AI composer
   - `TextField` with `minLines: 1`, `maxLines: 5`, `maxLength: 12000`, and send button state

6. Bible search
   - `TextField` with prefix/search icon and search button

### Input validation patterns

- Mostly basic checks and provider-side state validation
- Not a full, uniform validation system

### Password visibility

- Not implemented in auth or security update flows

### Search behavior

- Search triggers on submit and on the trailing arrow icon

---

## 20. MICROCOPY AUDIT

### Example user-facing text observed

- “Read. Study. Research Scripture.”
- “OFFLINE · Bible and saved study remain available.”
- “Your next step”
- “Daily Scripture”
- “Continue your journey”
- “Save what you discover”
- “Long-press a verse to create a bookmark, highlight, or note.”
- “Ask Eden AI”
- “Take one passage deeper”
- “Create an account to unlock authenticated AI Bible research.”
- “Sign in to keep your personal study connected across Eden.”
- “Account security”
- “Your local study remains on this device. You can sign back in any time.”
- “Read all”
- “No notifications”
- “Search the local Bible database by word, phrase, or reference.”
- “Research trust model”
- “Incognito: conversation and research records will not be persisted.”
- “This response failed.”

### Terminology consistency

The app is mostly consistent within a narrow product-language set, but some terms vary:

- “Eden Bible” vs “Eden AI” vs “Your Eden profile” vs “Your Eden”
- “Bible Research Assistant” subtitle in AI vs “Deep research” elsewhere
- “Scripture Explorer” vs “Bible Research” vs “Deep research” vs “Research this verse”

This is not necessarily a defect, but it is a visible naming pattern cohesion concern.

---

## 21. VISUAL HIERARCHY AUDIT

### Major screen hierarchy patterns

Home:

- primary focus: greeting and next-step/daily verse card
- secondary content: quick actions and study summary
- tertiary elements: empty-state cards and explorer callout

Bible:

- primary focus: verse text list
- secondary: toolbar controls and study tools panel
- tertiary: long-press action sheet and research metadata

AI:

- primary focus: message feed and composer
- secondary: mode and translation controls, research trail, context strip
- tertiary: incognito notice and action chips

Profile:

- primary focus: profile header and identity content
- secondary: account/action sections
- tertiary: about and privacy tile list

Settings:

- primary focus: grouped settings list and current options
- secondary: action reset tile and support information

### Density and whitespace

- The layout is generally a light-to-moderate density app with medium card spacing
- Notably, the Home screen feels denser and more promotional than the Settings screen

---

## 22. VIBE-CODE RISK AUDIT

This section focuses on concrete implementation patterns that can make a product feel unfinished or vibe-coded rather than truly designed.

### Concrete patterns observed

1. Mixed card styles across the app
   - Some cards are blue, some are white, some are `secondaryContainer`, some are default card surfaces
   - This is visible in Home, AI, and Explorer screens

2. Hardcoded spacing and repeated inline styles
   - Many values are repeated across screens instead of being centralized in a shared spacing or styling system

3. Several generic components perform a similar purpose without a single shared utility
   - `_Unavailable`, `_StateMessage`, `HomeEmptyCard`, and other custom empty/error cards all share a similar role but use differing layouts

4. Inconsistent use of cards vs list tiles vs plain text sections
   - Home and AI are more card-heavy; Settings is list-based; Profile uses grouped cards + list tiles

5. Icon style inconsistency by semantic category
   - Some sections use filled icons, others use outlined icons, but not a strict semantic pattern

6. Incomplete theme normalization
   - `EdenColors` and `EdenTheme` create a central base, but the rest of the app still contains hardcoded `Colors.white` and other manual styling overrides

7. Many user-facing strings are direct and product-style, but some have slightly different naming conventions
   - “Scripture Explorer” vs “Deep research” vs “Research this verse” vs “Study tools”

8. Notable absence of a coherent navigation treatment beyond basic Material navigation
   - There are no drawers, slide transitions, or strong app-wide shell patterns beyond a minimal bottom nav and app bar

These do not automatically mean “bad design”; they do mean the app currently feels like a composed product with several UI patterns layered together rather than a fully unified system.

---

## 23. DESIGN CONSISTENCY MATRIX

| Property | Home | Bible | Eden AI | Profile | Settings | Auth |
| --- | --- | --- | --- | --- | --- | --- |
| background | Light canvas or dark theme background | Light canvas or dark theme background | Light canvas or dark theme background | Light canvas or dark theme background | Light canvas or dark theme background | Light canvas or dark theme background |
| app bar | shell app bar, notifications action | shell app bar | custom AI app bar | shell app bar | shell app bar | custom auth app bar |
| typography | Material 3 + custom inline heading | Material + inline verse style | Material + message labels | Material + title styling | Material + section titles | Material + form labels |
| primary CTA | blue daily verse card + next-step card | verse controls and study tools | send button + citation actions | profile actions and sign in | theme selection + reset | sign in / register |
| secondary CTA | quick actions button row | font controls | history, copy, retry | edit profile / account actions | switch/list controls | “Forgot password?” |
| card style | heavy use of `Card` | minimal card usage | message cards and research cards | grouped cards + list tiles | list-based, few cards | warning card when auth config missing |
| border radius | `CardTheme` 20px default | 20px default | 20px default theme + chips | 20px default | 20px default for cards, no cards in most sections | 20px default material |
| shadows | mostly minimal; some Material elevation on composer | none besides default elevation states | composer has elevation 8 | some list and avatar interactions | none | none |
| spacing | dense with card padding | consistent list padding | conversation and composer spacing | group spacing + card padding | list spacing and section spacing | form field spacing |
| iconography | Material icons, mostly consistent | Material icons, contextual read actions | Material icons, richer set | Material icons, account-related | Material icons | Material icons |
| loading | spinner and card states | spinner | progress bars and loading row | spinner | spinner | button spinner |
| errors | text card + message states | database/unavailable text | banner + failed-row retry | state cards | red text + retry | red text |
| empty state | home empty cards | searches and chapter empties | begin conversation message | missing profile state | no dedicated empty state | no dedicated empty state |
| navigation | shell nav + routes | shell nav + direct screenings | shell nav + conversation history | shell nav + action routes | shell nav + action routes | top-level routes |
| animations | basic progress indicators + switcher | `AnimatedSwitcher` | progress bars / expandable tiles | none beyond standard Material | none beyond standard Material | none beyond standard Material |
| input style | no direct inputs | dropdown + text field in notes | composer + dropdowns | forms in dialogs | switches/radio list tiles | text fields |

---

## 24. DUPLICATION AUDIT

### Duplicate or near-duplicate UI patterns

1. Empty/unavailable state widgets
   - `HomeEmptyCard`
   - `_StateMessage`
   - `_Unavailable`
   - `_Message`
   - `_ResearchUnavailable`
   - These all fill similar roles but differ in layout and styling

2. Section header widgets
   - `HomeSectionTitle`
   - `_SectionTitle`
   - `_ProfileSection`
   - All serve grouping/header purposes but are not a unified abstraction

3. Settings/list-like data groups
   - `Profile` uses `_ProfileSection` with nested cards and dividers
   - `Settings` uses simple text headers and `ListTile`
   - both are a form of sectioned list but are implemented separately

4. Generic state row actions
   - `ListTile` plus `FilledButton.icon` combinations repeated across screens

5. “Card + icon + text + trailing action” patterns
   - repeated in home and AI but without a reusable shared card widget

### Consolidation opportunities

- a single `EdenEmptyState` component would reduce duplication
- a single `EdenSectionHeader` system would unify the multiple heading patterns
- a single `EdenInfoList`/`EdenActionList` abstraction could replace repeated profile/settings patterns

No consolidation is performed as part of this audit.

---

## 25. UI TECHNICAL DEBT

### Debt findings

1. Hardcoded colors and styling throughout many widgets
   - examples: `Colors.white`, `Colors.white70`, inline styles vs centralized theme colors

2. Inline `TextStyle` definitions instead of design tokens or a typography scale

3. Repeated ad hoc state wrappers for loading/empty/error views

4. Mixed shell and non-shell screens in same route tree
   - `Notifications` is outside the shell; `AuthenticationScreen` is also outside the shell
   - This produces inconsistent top-level app patterns

5. No route guards or redirect-based auth flow
   - UI checks auth locally, but route access is not strictly constrained

6. No centralized spacing system

7. Multiple similar state widgets without a shared abstraction

8. The AI screen mixes provider state, UI, and route/query behavior in a large widget with many nested helpers

9. No dedicated responsive breakpoints or orientation handling

10. Some screens are highly functional but visually less cohesive than others

---

## 26. TEST COVERAGE OF UI

### UI/widget tests found

- `test/widget_test.dart` — basic app renders the home shell
- `test/widget/navigation_test.dart` — shell navigation destinations and AI auth gate
- `test/widget/settings_test.dart` — settings provider state and options
- `test/widget/profile_test.dart` — signed-out/signed-in profile states and fallback avatar
- `test/widget/theme_integration_test.dart` — theme application across light/dark/system modes
- `test/profile_widget_test.dart` — profile screen widget tests

### Additional tests

- `test/unit/...` files cover repository, settings, auth, AI models, and Bible data logic

### Important UI flows covered

- home shell render
- navigation destinations
- profile signed-out/in states
- settings state display
- theme selection

### Important UI flows not clearly covered

- Bible reader screen flow and verse long-press menu
- Bible search screen and search results
- Deep research screen metadata display
- Scripture explorer screen contextual navigation
- auth login/register success/failure interactions
- AI conversation, streaming, retries, and citation taps
- notifications screen empty and unread states
- settings reset flow and confirmation dialog actions

### Conclusion

There is visible UI test coverage for the shell, theme, and profile/settings state, but the most sophisticated interactive areas (Bible reader, AI conversation flow, citation navigation, auth flows) are not comprehensively covered in thewidget tests inspected.

---

## 27. FINAL DESIGN BASELINE

### Current visual identity

The current application has a restrained, bluish Material 3 visual identity centered around a small palette anchored by `#1769AA` and a light canvas background. The strongest visual identity cues are:

- blue primary accent and blue callout cards
- white/light surfaces on light mode
- dark navy surfaces in dark mode
- rounded corners (20px on cards)
- mostly minimal elevated surfaces with subtle Material styling

### Current navigation model

- Shell-based app with five main destinations
- Notifications and auth screens exist outside the main shell
- Route structure is functional and compact rather than deeply nested

### Current typography system

- Default Material 3 typography with some inline overrides
- Not a rich custom type system
- No font imports or custom fonts found

### Current color system

- A small centralized color palette exists, but the app also uses direct Material colors and inline color values
- Overall palette is disciplined but not fully semantic

### Current spacing system

- Mostly standard 8/12/16/20 spacing increments, repeated ad hoc
- No global spacing scale was discovered

### Current component system

- Material and custom local widgets dominate
- Some custom component patterns exist, but no single comprehensive design component library is present

### Current Bible-reading experience

- Book/chapter dropdown, verse list, long-press verse actions, note-taking, search, and research metadata are present
- It is a functional reading interface but emphasizes text and simple interactions more than highly polished editorial UI

### Current AI experience

- AI remains one of the most feature-rich and layered UI surfaces
- It includes modes, context controls, history, citations, copy actions, incognito mode, and research trail

### Current authentication experience

- Functional but minimal
- Email/password form plus Supabase-level gating and reset flow
- Missing stronger validation and password visibility toggles

### Current profile experience

- Structured account dashboard with profile identity, status, actions, and study overview
- Good usability and clearer design separation than some other parts of the app

### Current settings experience

- Clear and practical, but more basic and list-based than the app’s more card-driven screens

### Current accessibility implementation

- Some semantics and tooltips exist
- Not a deeply accessibility-optimized system; it relies heavily on default Material semantics

### Current responsive implementation

- Mostly default Flutter responsiveness rather than explicit adaptive design patterns
- No dedicated large-tablet or landscape layout logic is evident in source

### Current animation system

- Minimal but present through progress indicators, bottom sheets, expansion tiles, and the Bible reader `AnimatedSwitcher`
- Nothing advanced or highly branded

### Current loading/error/empty-state system

- Several local widget patterns exist for these states
- Good functional coverage, but not yet consolidated into a single design-language standard

### Current testing coverage

- Shell, profile, settings, and theme are covered
- AI, Bible reader, and route-level end-to-end flows are less comprehensively covered in inspected widget tests

### Current UI technical debt

- Repeated inline styling and ad hoc components
- Mixed card/list semantics
- Missing centralized design tokens
- Missing route guards and stronger auth UX

### Major inconsistencies

- Card density and styling vary materially across screens
- Home uses more pronounced marketing-card patterns; Settings is more form/list-oriented
- Some “empty/unavailable state” implementations are duplicated with different visual patterns
- Naming and semantics vary for research-related features (“Deep research,” “Bible Research Assistant,” “Scripture Explorer”)

### Areas requiring future design attention

- Centralized typography and spacing standards
- More robust responsive layout system
- Unified empty/error/loading patterns
- Stronger design-system theme semantics
- Clearer auth and route-flow handling
- More deliberate visual consistency between Home, Bible, AI, Profile, and Settings

---

## 28. MACHINE-READABLE SCREEN INDEX

```text
EDEN-001|Home|lib/features/home/presentation/home_screen.dart|/home|No|Shell route|dashboard, next step, daily verse, study summary, AI card
EDEN-002|Bible Reader|lib/features/bible/presentation/bible_reader_screen.dart|/bible|No|Shell route|chapter list, verse actions, study tools, font controls
EDEN-003|Bible Search|lib/features/bible/presentation/bible_search_screen.dart|/bible/search|No|Shell route|search field, result list
EDEN-004|Deep Research|lib/features/bible/presentation/deep_research_screen.dart|/bible/research|No|Shell route|database provenance cards
EDEN-005|Scripture Explorer|lib/features/bible/presentation/scripture_explorer_screen.dart|/bible/explorer|No|Shell route|context passage, research domains
EDEN-006|Eden AI|lib/features/eden_ai/presentation/eden_ai_screen.dart|/eden-ai|Yes|Shell route|conversation, mode selector, context controls, composer
EDEN-007|Settings|lib/features/settings/presentation/settings_screen.dart|/settings|No|Shell route|appearance, reading preferences, reset action
EDEN-008|Profile|lib/features/profile/presentation/profile_screen.dart|/profile|Conditional|Shell route|profile header, account tiles, study overview
EDEN-009|Notifications|lib/features/notifications/presentation/notifications_screen.dart|/notifications|No|Top-level route|notification list, read-all action
EDEN-010|Login|lib/features/authentication/presentation/authentication_screen.dart|/auth/login|No|Top-level route|email/password form
EDEN-011|Register|lib/features/authentication/presentation/authentication_screen.dart|/auth/register|No|Top-level route|email/password/full name form
```

---

## 29. FINAL VERIFICATION SUMMARY

### Verification status

- Implemented: yes, based on source inspection
- Referenced but not implemented: route guards and a dedicated app-wide design system beyond the basic theme are not fully implemented
- Unavailable from static inspection: exact visual polish decisions that require runtime verification (e.g., precise motion feel, spacing perception, contrast in real-device usage)
- Requires runtime verification: dark theme and app-wide behavior on actual hardware; some nuanced UX perception cannot be known statically

### Files inspected

- `lib/main.dart`
- `lib/app/app.dart`
- `lib/app/app_theme.dart`
- `lib/app/router.dart`
- `lib/app/navigation/eden_shell.dart`
- `lib/app/providers/*.dart`
- `lib/features/home/presentation/*.dart`
- `lib/features/bible/presentation/*.dart`
- `lib/features/eden_ai/presentation/*.dart`
- `lib/features/authentication/presentation/authentication_screen.dart`
- `lib/features/profile/presentation/profile_screen.dart`
- `lib/features/settings/presentation/settings_screen.dart`
- `lib/features/notifications/presentation/notifications_screen.dart`
- `pubspec.yaml`
- `lib/core/constants/app_config.dart`
- state model files for settings/authentication
- relevant test files under `test/`

### Source files modified

- Zero source files modified during this audit

### Numbers summary

- Screens identified: 11
- Reusable UI components identified: 19
- Routes identified: 11
- Major inconsistencies identified: 8
- UI technical-debt findings: 10
- UI tests identified: 6 widget-focused test files + multiple unit tests

---

# CURRENT EDEN UI/UX BASELINE

## Current visual identity

The current UI is a restrained blue-and-light Material 3 app with a coherent but minimal palette. It is not a highly branded design system; it looks more like a clean app prototype that uses Material defaults and a small custom palette rather than a full product design system.

## Current navigation model

The app uses a `GoRouter` shell with a bottom navigation bar and a floating AI action. A few screens live outside the shell (auth and notifications). Route checks are local and not heavily guarded.

## Current typography system

Material 3 defaults with a small number of inline overrides; no custom font files or font family configuration found.

## Current color system

Blue-primary foundation with a light canvas background and a dark theme adaptation. The color system is mostly centralized in `EdenColors` and `EdenTheme`, but some screens still override with explicit colors and white text.

## Current spacing system

A loose but practical 8/12/16/20 spacing rhythm. No centralized spacing tokens were found.

## Current component system

Material widgets plus several local custom widgets. Some component duplication exists, but the app is still compact and readable.

## Current Bible-reading experience

A scrollable chapter reader with chapter dropdown, font controls, verse numbers, long-press context actions, notes, and research metadata. It is more utilitarian than immersive.

## Current AI experience

The AI interface is the richest interactive UI in the app. It includes modes, citations, history, context controls, and a message composer.

## Current authentication experience

Basic email/password flow with minimal validation and runtime config gating. It is functional, not highly polished.

## Current profile experience

A structured account profile with identity, device-connected study overview, and action tiles. The signed-out experience is clear and purposeful.

## Current settings experience

The settings screen is clear and list-driven. It is functional and logically grouped but not especially visually rich.

## Current accessibility implementation

Some semantics and tooltips exist, but the app is not broadly accessibility-designed beyond the default Material patterns.

## Current responsive implementation

Mostly default Flutter layout responsiveness with a few constrained-width components. There is no clear adaptive tablet or landscape system.

## Current animation system

Minimal and functional: progress indicators, expansion tiles, bottom sheets, and the Bible reader `AnimatedSwitcher`.

## Current loading/error/empty-state system

Functional and repeated across screens, with some duplication and not a single global design pattern.

## Current testing coverage

There is meaningfully implemented widget coverage for the shell, profile, settings, and theme; more complex Bible and AI behaviors are less covered.

## Current UI technical debt

Hardcoded colors, duplicated state widgets, ad hoc spacing, and limited shared design token abstraction.

## Major inconsistencies

The app has a strong underlying theme but uneven card styling, naming semantics, and section patterns across screens.

## Areas requiring future design attention

- unified visual system
- more deliberate spacing and typography scale
- stronger route/auth flows
- comprehensive responsive design
- consolidated empty/error/loading patterns
- polished Bible and AI visual consistency
