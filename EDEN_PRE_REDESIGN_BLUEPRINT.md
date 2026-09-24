# EDEN BIBLE — PRE-REDESIGN BLUEPRINT

## 1. Executive Summary

This document is the source-grounded pre-redesign blueprint for EDEN BIBLE. It is based on the current repository state and the existing baseline audit in [EDEN_UI_UX_FORENSIC_AUDIT.md](EDEN_UI_UX_FORENSIC_AUDIT.md). The goal is to establish what is real, working, and structurally important before any visual redesign or app reshaping begins.

The current app is a Bible-first Flutter experience with a shell-based navigation model, Material 3 styling, a small custom theme layer, and several feature-rich modules: home, Bible reader, search, Scripture Explorer, Eden AI, authentication, profile, settings, and notifications. The strongest product areas are the Bible reader, AI assistant, and profile/account flows. The most important design risks are visual inconsistency across screens, duplicated empty/error/loading patterns, and a design system that is only partially centralized.

This blueprint does not redesign anything. It documents the real architecture, user flows, technical coupling, design debt, and risk profile so the next redesign phase can proceed safely without breaking a working product.

Important rule: if the behavior is not confirmed in source code, it is marked as NOT CONFIRMED — REQUIRES VERIFICATION.

---

## 2. Verified Project Architecture

### 2.1 App entry and runtime

- App entry: [lib/main.dart](lib/main.dart)
- Root app wrapper: [lib/app/app.dart](lib/app/app.dart)
- Theme definition: [lib/app/app_theme.dart](lib/app/app_theme.dart)
- Router config: [lib/app/router.dart](lib/app/router.dart)
- Shell navigation host: [lib/app/navigation/eden_shell.dart](lib/app/navigation/eden_shell.dart)
- Runtime configuration: [lib/core/constants/app_config.dart](lib/core/constants/app_config.dart)

Observed runtime behavior:

- Flutter app initializes bindings and optionally initializes Supabase when a valid URL and anon key are configured.
- App uses a ProviderScope wrapper.
- Router uses GoRouter with an initial route of /home.
- Shell hosts the five main destinations: Home, Bible, Eden AI, Settings, Profile.

### 2.2 Architecture pattern

The app is a Riverpod-driven Flutter app with a route shell and multiple feature folders. The broad architecture is:

UI Widget
↓
Provider / controller
↓
Repository / service / database layer
↓
SQLite database, Supabase, or API gateway

This architecture is confirmed across the key features:

- Bible features use repository-backed data access and local database access.
- AI features use runtime config gates and auth-aware state.
- Profile and settings use provider-backed state and persistence.
- Notifications are a list-based state flow with read/unread semantics.

### 2.3 Important source facts

- Central theme exists in [lib/app/app_theme.dart](lib/app/app_theme.dart), but it is not a full semantic token system.
- Router does not use route guards for auth; auth checks are local to the screen widgets.
- Notifications and authentication routes exist outside the main shell route.
- Material 3 is enabled and the app uses standard Material widgets heavily.
- There is no custom font family in [pubspec.yaml](pubspec.yaml).
- There is no fully centralized spacing system or design token system beyond the basic color theme.

---

## 3. Complete Screen Map

### Verified screen inventory

| ID | Screen | File | Route | Auth | Parent | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| EDEN-001 | Home | [lib/features/home/presentation/home_screen.dart](lib/features/home/presentation/home_screen.dart) | /home | No | Shell | Dashboard, reading summary, AI entry, empty states |
| EDEN-002 | Bible Reader | [lib/features/bible/presentation/bible_reader_screen.dart](lib/features/bible/presentation/bible_reader_screen.dart) | /bible | No | Shell | Chapter reader, verse actions, notes, settings |
| EDEN-003 | Bible Search | [lib/features/bible/presentation/bible_search_screen.dart](lib/features/bible/presentation/bible_search_screen.dart) | /bible/search | No | Shell | Query input and result list |
| EDEN-004 | Deep Research | [lib/features/bible/presentation/deep_research_screen.dart](lib/features/bible/presentation/deep_research_screen.dart) | /bible/research | No | Shell | Metadata and research provenance |
| EDEN-005 | Scripture Explorer | [lib/features/bible/presentation/scripture_explorer_screen.dart](lib/features/bible/presentation/scripture_explorer_screen.dart) | /bible/explorer | No | Shell | Passage + context + research domains |
| EDEN-006 | Eden AI | [lib/features/eden_ai/presentation/eden_ai_screen.dart](lib/features/eden_ai/presentation/eden_ai_screen.dart) | /eden-ai | Yes | Shell | Conversation, context, citations, incognito |
| EDEN-007 | Settings | [lib/features/settings/presentation/settings_screen.dart](lib/features/settings/presentation/settings_screen.dart) | /settings | No | Shell | Appearance, reading preference, reset |
| EDEN-008 | Profile | [lib/features/profile/presentation/profile_screen.dart](lib/features/profile/presentation/profile_screen.dart) | /profile | Conditional | Shell | Auth-aware account area |
| EDEN-009 | Notifications | [lib/features/notifications/presentation/notifications_screen.dart](lib/features/notifications/presentation/notifications_screen.dart) | /notifications | No | Top-level | Read/unread list |
| EDEN-010 | Login | [lib/features/authentication/presentation/authentication_screen.dart](lib/features/authentication/presentation/authentication_screen.dart) | /auth/login | No | Top-level | Email/password sign in |
| EDEN-011 | Register | [lib/features/authentication/presentation/authentication_screen.dart](lib/features/authentication/presentation/authentication_screen.dart) | /auth/register | No | Top-level | Email/password/full name sign up |

### Screen-level product map

- Home is a dashboard-style landing view with reading progress, daily verse, AI entry, and quick actions.
- Bible Reader is the main reading surface, with chapter switching, font-size controls, and contextual verse actions.
- Bible Search is a direct query screen for local database lookups.
- Deep Research is a metadata and provenance view rather than a large editorial research surface.
- Scripture Explorer is a contextual passage view tied to selected verse and research domains.
- Eden AI is the most complex interaction surface and includes conversation, citations, history, and context controls.
- Settings is a form/list-based preferences screen.
- Profile is auth-aware and includes signed-in and signed-out states.
- Notifications is a standalone list screen.
- Login/Register are route-based auth flows sharing the same screen implementation.

---

## 4. Complete User Journey Map

### 4.1 First launch

Launch
↓
App initializes Supabase if configured
↓
Home route loads
↓
User sees dashboard with daily verse, reading status, quick actions, and AI entry

### 4.2 Bible reading journey

Home or Bible route
↓
Reader loads available chapters and location data
↓
User selects book/chapter
↓
Chapter content loads in a verse list
↓
Long press on verse opens contextual action sheet
↓
User may ask AI, research verse, bookmark, highlight, or add note
↓
Saved progress can be restored later via settings

### 4.3 Bible search journey

Bible Search route
↓
User enters search query
↓
Repository searches local Bible database
↓
Results render as verse references and contextual snippet text
↓
User may continue to reading or research flow from the app, depending on existing actions

### 4.4 Bible research journey

User enters from daily verse, Home, or verse action
↓
Reader or Explorer loads verse context
↓
Deep Research and Scripture Explorer display database and domain metadata
↓
User may continue to Eden AI with contextual passage selected

### 4.5 Eden AI journey

Home / Bible / Profile route entry to Eden AI
↓
UI checks auth state and gateway config
↓
User chooses mode, translation, research context
↓
Message composer sends prompts
↓
AI prepares context or streams answer state
↓
Response includes citations, history, and possible route navigation
↓
User can inspect previous conversations or open citations

### 4.6 Authentication journey

Unauthenticated user reaches Eden AI or Profile
↓
Login or Register route appears
↓
Supabase-backed auth handles sign-in or sign-up
↓
Provider state updates to authenticated
↓
Shell route allows access to protected features

### 4.7 Profile journey

Profile route loads
↓
If signed out, shows sign-in CTA
↓
If signed in, loads profile and study summary
↓
User can edit profile, change security settings, or sign out
↓
Actions update providers and snack bars

### 4.8 Settings journey

Settings route loads
↓
Theme, reading preferences, notification state, and reset controls render
↓
User updates values via provider-backed state
↓
Values persist in settings repository or state model

### 4.9 Notifications journey

App bar notification action opens /notifications
↓
List loads unread and read notifications
↓
User may clear read state or inspect item actions

### 4.10 NOT CONFIRMED — REQUIRES VERIFICATION

- Exact onboarding sequence for first-time users
- Any dedicated first-launch tutorial or walkthrough
- Any full offline-only mode beyond a visible offline banner and persisted state

---

## 5. Data Flow Map

### 5.1 Bible data flow

UI route / screen
↓
Provider or controller
↓
Bible repository / database service
↓
SQLite Bible database asset
↓
Verse, chapter, search, and metadata result
↓
UI rendering and route navigation

Examples:

- Bible reader loads chapter data via repository-backed methods.
- Search screen queries the local database for phrase/ref results.
- Scripture Explorer uses chapter/verse context data.
- Deep Research reads database provenance and domain metadata.

### 5.2 Eden AI data flow

UI composer and mode controls
↓
AI state provider / chat controller
↓
Config-aware gateway call
↓
Request payload with context, translation, research settings, and history metadata
↓
Streaming or completion response
↓
Citation extraction, conversation update, history persistence, and UI render

Important coupling:

- AI is auth-aware and config-aware.
- Mode and context selection materially change the payload and UI state.
- Conversation IDs and context labels are route-aware.
- Citation rows are tied to Scripture Explorer navigation.

### 5.3 Profile data flow

Profile route
↓
Auth provider state check
↓
Profile provider load
↓
User study summary provider load
↓
Profile actions update avatar, display name, email, or password
↓
UI refreshes via Riverpod updates

### 5.4 Settings data flow

Settings screen
↓
Settings provider state
↓
Persistence layer or state container
↓
ThemeMode and preference restore on app startup

### 5.5 Notifications data flow

Notifications route
↓
Notifications provider state
↓
Read/unread list updates
↓
UI refresh and local mark-as-read effects

---

## 6. Core Product Experiences

### 6.1 Home experience

Purpose: orientation and daily momentum. The user can quickly understand where to read, what is next, and how to access research or AI. This is the “entry and momentum” surface.

### 6.2 Bible reading experience

Purpose: direct, local Scripture reading with optional note-taking and contextual actions. This is the central product experience and must remain as a reading-first flow.

### 6.3 Bible study / research experience

Purpose: move from reading to deeper context, provenance, and domain exploration. It is functional but not a full research-product surface; it is a knowledge-augmentation layer.

### 6.4 Eden AI experience

Purpose: conversational Bible assistance with mode-aware context, citations, and history. This is the premium extension surface and the most advanced product experience in the app.

### 6.5 Authentication experience

Purpose: secure user access to AI / profile features. The experience is minimal but functional.

### 6.6 Profile experience

Purpose: account identity and personal study summary. It acts as the user account dashboard and deep link hub.

### 6.7 Settings experience

Purpose: app preference management and local state control. It is a utility + personal configuration flow.

### 6.8 Notifications experience

Purpose: lightweight communication and read-state tracking. It is small but conceptually important as a stateful notification list.

---

## 7. What EDEN Already Does Well

## KEEP

- Clear route shell and global navigation model.
- Functional home dashboard that quickly communicates the next step.
- Bible reading flow is direct and highly practical.
- Verse-level action sheet is a strong interaction model and should remain a preserveable pattern.
- AI exchange has meaningful context controls, citations, and history handling.
- Profile screen is structurally strong and auth-aware.
- Theme is grounded in a small custom palette and Material 3 defaults.
- Several app screens already implement clear loading and error handling patterns.
- Some basic accessibility semantics are already present and should be expanded rather than discarded.
- The app already uses a disciplined local database-first Bible access model.

### Specific examples worth preserving

- Daily verse card and quick actions on the home screen.
- Long-press verse interaction in the reader.
- AI message bubbles with citations and retry states.
- Profile sign-in and signed-in state split.
- Settings list grouping and reset behavior.
- Use of Material widgets for quick product clarity and consistency.

---

## 8. What Needs Refinement

## REFINEMENT

- Theme token normalization inside [lib/app/app_theme.dart](lib/app/app_theme.dart)
- More consistent typography hierarchy across screens
- More consistent section spacing across cards and lists
- Better management of empty/error/loading states across app
- More consistent icon semantics (filled vs outlined)
- Stronger auth validation and password visibility controls

## RESHAPING

- Home screen card mix and density level
- Bible Reader content hierarchy: toolbar + study tools + verse list should be visually cleaner
- AI screen composer and conversation layout should be refined without changing core behavior
- Profile screen grouping could be simplified and better aligned with a global design system
- Settings screen could be reorganized into a more coherent, less list-raw presentation

## ARCHITECTURAL

- Route guards do not exist; auth checks are local and screen-level.
- Mixed shell and non-shell route logic creates inconsistent app patterns.
- Repeated empty/error/loading widgets indicate missing shared state primitives.
- Lack of a centralized spacing and typography system makes redesign work more fragile.

## DO NOT TOUCH

- Supabase configuration and auth logic integrity
- Bible database access and local reading logic
- AI gateway logic, mode structure, and citation plumbing
- Profile/provider data model
- Core settings persistence behavior
- Existing tests that protect shell and app flows

---

## 9. What Needs Reshaping

- The app’s card-heavy home and AI surfaces should be reshaped into a more consistent family of surfaces.
- The Bible Reader should keep its reading-first hierarchy while reducing clutter around toolbar/study tools.
- The settings list should be reorganized into a more deliberate preference structure instead of a raw list.
- Profile should remain a personal account surface, but its grouping should be simplified and consistent with the shell.
- The app needs stronger design-system semantics before full visual redesign, but the current functionality should remain stable.

---

## 10. What Needs Redesign

This blueprint distinguishes redesign from refinement and reshaping:

- A full visual family for cards, chips, surfaces, and empty states is a redesign-worthy foundation.
- A unified token system and component library would constitute redesign-level foundational work.
- The app shell and main navigation visual treatment may need to be redesigned only after the token system is in place.
- A complete auth UX refresh should be treated as a redesign layer, but it must not break current auth logic.

The most redesign-heavy surfaces are:

1. Home
2. Bible Reader
3. Eden AI
4. Profile
5. Settings
6. Authentication forms

---

## 11. UI Technical Debt

### Findings

1. Hardcoded colors and direct style overrides remain in several widgets.
2. Inline text styles are used in more than one feature area.
3. Empty/loading/error views are duplicated across screens.
4. There is no shared spacing scale.
5. Theme is not yet a full semantic token system.
6. Auth checks are local and not enforced in route guards.
7. Shell and non-shell routes are mixed, causing visual inconsistency.
8. Some naming and product language vary across screens: Research vs Deep research vs Scripture Explorer.
9. Responsive behaviors are mostly default Flutter rather than deliberate design-responsive logic.
10. AI screen is dense and contains many responsibilities inside one large screen widget.

---

## 12. Vibe-Code Risk Inventory

### File → Location → Current pattern → Problem → Future direction

1. [lib/features/home/presentation/widgets/home_widgets.dart](lib/features/home/presentation/widgets/home_widgets.dart) → Daily verse card and quick action set → Blue CTA card + dense card cluster → High visual emphasis may feel promotional and inconsistent with rest of app → Keep the value proposition but normalize the card system and spacing.
2. [lib/features/settings/presentation/settings_screen.dart](lib/features/settings/presentation/settings_screen.dart) → settings list → raw list-oriented form controls → no unified card or section treatment → turn it into a coherent preference structure with consistent section grouping.
3. [lib/features/profile/presentation/profile_screen.dart](lib/features/profile/presentation/profile_screen.dart) → profile sections → grouped cards with multiple tile styles → repeated section patterns without global abstraction → define a shared action-list / info-list component family.
4. [lib/features/eden_ai/presentation/eden_ai_screen.dart](lib/features/eden_ai/presentation/eden_ai_screen.dart) → conversation list + composer → large widget with many nested helpers → feature density creates visual clutter and harder redesign → split or abstract the UI concerns without changing functionality.
5. [lib/app/app_theme.dart](lib/app/app_theme.dart) → theme definitions → color tokens exist but not full semantic system → custom palette is partial and inconsistent with remaining inline styles → formalize design tokens before redesigning surfaces.
6. [lib/features/bible/presentation/bible_reader_screen.dart](lib/features/bible/presentation/bible_reader_screen.dart) → reader top controls + study tools + verse list → multiple UI levels share same hierarchy → can feel crowded in dense chapters → preserve reading-first hierarchy but simplify control composition.
7. [lib/features/bible/presentation/deep_research_screen.dart](lib/features/bible/presentation/deep_research_screen.dart) → research metadata cards → metadata-heavy without stronger visual emphasis → can feel like raw data dump instead of guided study → introduce clearer hierarchy and stronger trust cues.
8. [lib/features/authentication/presentation/authentication_screen.dart](lib/features/authentication/presentation/authentication_screen.dart) → login/register form → minimal validation and no password visibility → core functionality works but UX is thin → maintain logic while redesigning the form experience.

---

## 13. Component Inventory

### Navigation

- Shell navigation host: [lib/app/navigation/eden_shell.dart](lib/app/navigation/eden_shell.dart)
- Route configuration: [lib/app/router.dart](lib/app/router.dart)

Reusable status: High, but not yet formalized as a full design-system navigation pattern.

### App bars

- Shell app bar: [lib/app/navigation/eden_shell.dart](lib/app/navigation/eden_shell.dart)
- Notification screen custom app bar: [lib/features/notifications/presentation/notifications_screen.dart](lib/features/notifications/presentation/notifications_screen.dart)
- AI custom app bar: [lib/features/eden_ai/presentation/eden_ai_screen.dart](lib/features/eden_ai/presentation/eden_ai_screen.dart)

Reusable status: moderate; consistent but not unified.

### Cards / surfaces

- Home cards: [lib/features/home/presentation/widgets/home_widgets.dart](lib/features/home/presentation/widgets/home_widgets.dart)
- AI message bubbles: [lib/features/eden_ai/presentation/eden_ai_screen.dart](lib/features/eden_ai/presentation/eden_ai_screen.dart)
- Profile section cards: [lib/features/profile/presentation/profile_screen.dart](lib/features/profile/presentation/profile_screen.dart)
- Deep research cards: [lib/features/bible/presentation/deep_research_screen.dart](lib/features/bible/presentation/deep_research_screen.dart)

Reusable status: moderate, but currently duplicated in a fragmented way.

### Buttons

- Filled buttons, outlined buttons, icon buttons throughout many screens
- Reuse is high at the Material widget level, but not yet through shared Eden button styles.

### Inputs

- Auth fields: [lib/features/authentication/presentation/authentication_screen.dart](lib/features/authentication/presentation/authentication_screen.dart)
- AI composer: [lib/features/eden_ai/presentation/eden_ai_screen.dart](lib/features/eden_ai/presentation/eden_ai_screen.dart)
- Bible search input: [lib/features/bible/presentation/bible_search_screen.dart](lib/features/bible/presentation/bible_search_screen.dart)
- Note dialog text field: [lib/features/bible/presentation/bible_reader_screen.dart](lib/features/bible/presentation/bible_reader_screen.dart)

Reusable status: low to moderate; needs a common Eden input style.

### Search

- Bible search widget: [lib/features/bible/presentation/bible_search_screen.dart](lib/features/bible/presentation/bible_search_screen.dart)

### List items

- Profile info tiles: [lib/features/profile/presentation/profile_screen.dart](lib/features/profile/presentation/profile_screen.dart)
- Notifications list: [lib/features/notifications/presentation/notifications_screen.dart](lib/features/notifications/presentation/notifications_screen.dart)
- Settings row items: [lib/features/settings/presentation/settings_screen.dart](lib/features/settings/presentation/settings_screen.dart)

### Section headers

- Home section heading: [lib/features/home/presentation/widgets/home_widgets.dart](lib/features/home/presentation/widgets/home_widgets.dart)
- Settings section title: [lib/features/settings/presentation/settings_screen.dart](lib/features/settings/presentation/settings_screen.dart)
- Profile section blocks: [lib/features/profile/presentation/profile_screen.dart](lib/features/profile/presentation/profile_screen.dart)

### Empty states

- Home empty card: [lib/features/home/presentation/widgets/home_widgets.dart](lib/features/home/presentation/widgets/home_widgets.dart)
- Profile state message: [lib/features/profile/presentation/profile_screen.dart](lib/features/profile/presentation/profile_screen.dart)
- Various inline unavailable states in Bible and AI screens

### Loading states

- CircularProgressIndicator and LinearProgressIndicator in multiple files
- Standardized but not abstracted into a shared Eden loading pattern

### Error states

- Inline message cards and banners across Home, AI, Settings, Profile, Bible views

### Dialogs

- Sign-out confirmation: [lib/features/profile/presentation/profile_screen.dart](lib/features/profile/presentation/profile_screen.dart)
- Edit name dialog: [lib/features/profile/presentation/profile_screen.dart](lib/features/profile/presentation/profile_screen.dart)
- Account security dialog: [lib/features/profile/presentation/profile_screen.dart](lib/features/profile/presentation/profile_screen.dart)
- Add note dialog: [lib/features/bible/presentation/bible_reader_screen.dart](lib/features/bible/presentation/bible_reader_screen.dart)
- Reset settings confirm: [lib/features/settings/presentation/settings_screen.dart](lib/features/settings/presentation/settings_screen.dart)

### Bottom sheets

- Verse action sheet: [lib/features/bible/presentation/bible_reader_screen.dart](lib/features/bible/presentation/bible_reader_screen.dart)
- AI history bottom sheet: [lib/features/eden_ai/presentation/eden_ai_screen.dart](lib/features/eden_ai/presentation/eden_ai_screen.dart)

### Bible-specific components

- Reader toolbar: [lib/features/bible/presentation/bible_reader_screen.dart](lib/features/bible/presentation/bible_reader_screen.dart)
- Study tools panel: [lib/features/bible/presentation/bible_reader_screen.dart](lib/features/bible/presentation/bible_reader_screen.dart)
- Search screen: [lib/features/bible/presentation/bible_search_screen.dart](lib/features/bible/presentation/bible_search_screen.dart)
- Explorer screen: [lib/features/bible/presentation/scripture_explorer_screen.dart](lib/features/bible/presentation/scripture_explorer_screen.dart)

### AI-specific components

- Composer, message bubble, citation row, context strip, research trail: [lib/features/eden_ai/presentation/eden_ai_screen.dart](lib/features/eden_ai/presentation/eden_ai_screen.dart)

### Profile components

- Signed-in and signed-out profile widgets: [lib/features/profile/presentation/profile_screen.dart](lib/features/profile/presentation/profile_screen.dart)

### Settings components

- Section titles and list rows: [lib/features/settings/presentation/settings_screen.dart](lib/features/settings/presentation/settings_screen.dart)

### Component conclusion

This app already contains several reusable widgets, but they remain local to their screens. The next redesign phase should formalize them into a shared EDEN component library without changing behavior.

---

## 14. Current Design Token Inventory

### CENTRALIZED TOKENS

From [lib/app/app_theme.dart](lib/app/app_theme.dart):

- Primary color: EdenColors.blue = #1769AA
- Deep blue: #0B3D6E
- Soft blue: #EAF4FC
- Canvas background: #F7FAFD
- Ink text: #102A43
- Muted text: #627D98

Theme configuration:

- useMaterial3: true
- scaffoldBackgroundColor: #F7FAFD / dark background #081C2E
- card radius: 20
- app bar background: canvas / dark background
- input fill: white or dark navy
- default border style: rounded OutlineInputBorder with no border side

### INLINE / HARD-CODED VALUES

- Many widgets still rely on manual Colors.white, Colors.white70, direct Card styling, inline text styles, and screen-specific spacing.
- Several screens override text sizes and weights locally instead of using a shared typography scale.
- Most spacing in the app is ad hoc rather than tokenized.

### Design token conclusion

The app has a modest centralized theme, but not a full design-token ecosystem. Design-system work is required before full redesign, especially for typography, spacing, padding, and surface conventions.

---

## 15. Screen Density Analysis

| Screen | Density | Primary content | Secondary content | Tertiary content | Notes |
| --- | --- | --- | --- | --- | --- |
| Home | Dense | daily verse + next step | quick actions + study summary | AI card + explorer card | Strong promotional density |
| Bible Reader | Moderate to dense | verse text | controls + tools | notes / actions / metadata | Reading-first but can feel crowded |
| Bible Search | Light | search box + results | result metadata | hints and empty states | Simple but direct |
| Deep Research | Moderate | provenance metadata | domain cards | empty state text | More data-heavy than guided |
| Scripture Explorer | Moderate | selected verse + context | research domains | CTA to AI | Strong contextual flow |
| Eden AI | Dense | message feed + composer | context controls + mode selection | history + incognito + citations | Very feature-rich |
| Settings | Light to moderate | settings list | section titles and options | reset and info states | Functional but thin visually |
| Profile | Moderate | identity header + actions | account sections + stats | about + support tiles | Clear but not fully unified |
| Notifications | Light | notification list | unread state | empty state text | Simple and clean |
| Auth | Light | form | warning banner + reset | helper text | Minimal but workable |

### Density conclusion

Home and Eden AI are the densest screens. Settings and notifications are the sparsest. The Bible reader is dense because of reading content but still priorities the text itself. The biggest density risk is not the amount of data alone; it is the inconsistent visual treatment applied to that data.

---

## 16. Responsive Analysis

### Observed patterns

- The app is mostly a single-column layout using default Flutter behavior.
- Some sections use ConstrainedBox to limit width on larger screens.
- There is no explicit tablet layout or landscape-specific design adaptation.
- Quick actions and form controls are generally scalable but not heavily responsive by breakpoint.
- Bottom navigation is a mobile-first pattern and should remain intact for app shell.

### Issues to monitor during redesign

- Long verse lists on small devices can feel dense.
- AI conversation feed may become visually heavy on smaller phones.
- Large-screen content could benefit from more intentional max-width and two-column composition, but it is not currently implemented.
- Dialogs and forms could become cramped on narrow devices.

### Conclusion

This is not a full responsive design system. It is default Material responsiveness with a few constraint-based layouts. Future redesign should plan for a true responsive rule set without disturbing current behavior.

---

## 17. Accessibility Analysis

### Current strengths

- Some semantic labels exist for send and avatar actions.
- Material widgets already provide part of the default semantics.
- Tooltips and labels are present on multiple icon-driven controls.

### Current weaknesses

- Many screens rely on default Material semantics without custom accessibility labeling.
- Password visibility is not provided in auth or security flows.
- There is no broad, systematic accessibility-by-pattern strategy across the app.
- Some states (errors, empty states, dynamic AI responses) could be more explicit for screen readers.
- Large text, focus behavior, and keyboard navigation are not heavily custom-designed.

### Accessibility conclusion

The app has a good baseline, but not an accessibility-first architecture. This should be treated as a foundational redesign dependency, not an afterthought.

---

## 18. State Matrix

| Screen | Loading | Empty | Error | Offline | Auth required | Success |
| --- | --- | --- | --- | --- | --- | --- |
| Home | Yes | Yes | Yes | Yes | No | Yes |
| Bible Reader | Yes | Yes | Yes | Weakly implied | No | Yes |
| Bible Search | Yes | Yes | Yes | Not strongly visible | No | Yes |
| Deep Research | Yes | Some metadata unavailable states | Yes | Not strongly visible | No | Yes |
| Scripture Explorer | Yes | Yes | Yes | Not strongly visible | No | Yes |
| Eden AI | Yes | Yes | Yes | Not strongly visible | Yes | Yes |
| Settings | Yes | No | Yes | Not strongly visible | No | Yes |
| Profile | Yes | Yes | Yes | Not strongly visible | Conditional | Yes |
| Notifications | Yes | Yes | Yes | Not strongly visible | No | Yes |
| Auth | Yes | No | Yes | Not strongly visible | No | Yes |

### Matrix conclusion

The app handles most major states, but not in a single unified pattern. Future redesign should not invent a new state system from scratch; it should standardize the existing state semantics.

---

## 19. Test Coverage and Redesign Risk

### Existing tests covered

- Home shell render and navigation
- Settings state and options
- Profile signed-out / signed-in states
- Theme integration
- Repository and model logic

### Major untested risks

- Bible reader verse interactions and long-press action flows
- Search result flows
- Research metadata and Explorer navigation
- AI streaming and retry behaviors
- Citation navigation
- Notifications state transitions and empty states
- Auth success/failure flows and config gating

### Risk conclusion

Several high-risk, high-value screens are not comprehensively protected by widget tests. Redesign work should begin from a foundation that preserves these behaviors and ideally adds regression coverage before large visual changes.

---

## 20. Redesign Dependency Map

### FOUNDATION

- Theme tokens and ColorScheme decisions
- typography scale
- spacing system
- shared surface and card primitives
- unified state pattern for empty/loading/error

Why first: all screens rely on them and they reduce redesign drift.

### SHELL

- navigation treatment
- app bar hierarchy
- bottom nav visual system
- route-level consistency

Why next: it creates the app’s “frame” and must remain stable while migrations happen.

### CORE READING

- Bible Reader
- Search
- Deep Research
- Scripture Explorer

Why after shell: they are the core product and should be shaped with the design system already in place.

### AI

- conversation structure
- citations
- history
- composer

Why after core reading: AI is feature-rich and visually dense; it should inherit the new design system and not be redesigned in isolation.

### ACCOUNT

- auth
- profile
- settings

Why after the foundation: they depend on a strong base and are more commonly updated by user state.

### SUPPORT

- notifications
- loading/error/common surfaces

Why later: easier to standardize once the main screens are settled.

### ACCESSIBILITY

- semantics, focus patterns, contrast, text scaling, touch targets

Why continuous: it should run throughout the redesign, not only at the end.

---

## 21. Proposed Redesign Sequence

### Phase 1 — Design system foundation

- unify colors, typography, spacing, card defaults, buttons, inputs
- standardize empty/loading/error states
- establish app shell and reusable primitives

### Phase 2 — App shell and navigation

- normalize shell surfaces, app bars, nav, and route consistency
- make the main user flow feel coherent

### Phase 3 — Home

- keep value proposition, but align to the new system
- reduce promotional-card noise without losing daily-use utility

### Phase 4 — Bible reading and search

- keep reading-first hierarchy
- clarify controls and verse actions
- preserve notes, research, and search behaviors

### Phase 5 — Research and Explorer

- improve trust and clarity around provenance metadata
- strengthen context-to-research continuity

### Phase 6 — Eden AI

- keep mode, history, citations, and context functionality
- improve layout density and hierarchy

### Phase 7 — Authentication, profile, settings

- normalize account flows and form styling
- preserve security and provider logic

### Phase 8 — Accessibility and responsiveness

- review touch targets, semantics, contrast, large text behavior, and scaling

### Phase 9 — Final polish and regression validation

- verify shell, Bible, AI, profile, and settings flows after design system adoption

---

## 22. Future EDEN Design Principles

These principles are meant to guide the next phase without adding new product requirements.

1. Scripture first: reading and understanding Scripture remains the product’s primary purpose.
2. Clarity over decoration: do not visually prioritize decorative treatments over content.
3. Hierarchy over card count: one clear primary action per screen.
4. Consistency over novelty: repeatable visual patterns matter more than unique treatments.
5. Research should feel trustworthy: provenance and context must feel grounded and readable.
6. AI must remain distinct: AI and Scripture should feel different without disrupting clarity.
7. Actions should be obvious: navigation and key tasks should have clear visual hierarchy.
8. Offline capability should remain quiet but reliable.
9. Motion communicates change, not decoration.
10. Accessibility is a design requirement, not a later detail.

---

## 23. Redesign Preservation Contract

## REDESIGN PRESERVATION CONTRACT

The following functionality must remain intact through the redesign process. Any redesign must preserve these features unless a future product decision explicitly changes them outside the scope of this blueprint.

- Local Bible reading and chapter navigation
- Search within the local Bible database
- Verse-level long-press actions
- Note writing and note storage patterns
- Bookmarks / highlight / study-related interaction capabilities as already implemented in source
- Deep Research and provenance metadata flows
- Scripture Explorer context view
- Eden AI modes and contextual question generation
- AI conversation history
- AI citations and citation navigation
- Incognito mode behavior
- Auth login and register flows
- Profile data and account security flows
- Settings persistence and theme switching
- Notification screen read/unread behavior
- Supabase integration expectations for configured builds
- Existing tests that protect app behavior

This list is intentionally conservative. It includes only features that are confirmed in source.

---

## 24. Screen-by-Screen Redesign Briefs

### Home

Current purpose: dashboard, orientation, daily momentum, and quick access to reading and AI.
Current structure: shell-based route with hero content, daily verse card, quick actions, study summary, and AI cards.
Current strengths: clear value proposition and quick actions.
Current weaknesses: card density and inconsistent hierarchy.
Primary user goal: get to the next most relevant Bible action quickly.
Primary action: open the most relevant reading or AI path.
Secondary actions: search, research, notifications, profile reading continuity.
Content hierarchy: daily verse > quick actions > summary > AI entry.
Interaction model: tap actions and read summary.
State requirements: loading, empty, error, offline, success.
Accessibility requirements: clear labels, strong hierarchy, good tap targets.
Responsive requirements: single-column primary; larger screens may relax width.
Components to preserve: daily verse card, quick actions, summary patterns.
Components to reconsider: card density and naming hierarchy.
Redesign risk: medium.
Dependencies: shell + design tokens + state patterns.
Future design direction: more deliberate card system and reduced promotional noise.

### Bible Reader

Current purpose: read chapter content and act on verses contextually.
Current structure: reader toolbar + study tools + scrollable verse content + long-press sheet.
Current strengths: reading-first focus and verse actions are strong.
Current weaknesses: toolbar and study tools can crowd the flow.
Primary user goal: read Scripture with context and lightweight study actions.
Primary action: read selected chapter.
Secondary actions: adjust font, open explorer, open AI, add note, research verse.
Content hierarchy: verse text > controls > modal actions.
Interaction model: selects chapter, scrolls text, long-press on verse.
State requirements: loading, empty, error, success.
Accessibility requirements: readable text scaling and clear controls.
Responsive requirements: maintain single-column reading clarity.
Components to preserve: reader toolbar, note actions, long-press behavior.
Components to reconsider: the density and visual grouping around study tools.
Redesign risk: medium-high.
Dependencies: design tokens, reading flow, state layer.
Future design direction: reading-first layout with a clearer control strip and stronger semantic grouping.

### Bible Search

Current purpose: search the local Bible database by reference or phrase.
Current structure: input field and result list.
Current strengths: direct and lightweight.
Current weaknesses: minimal visual hierarchy.
Primary user goal: find a verse quickly.
Primary action: submit a query.
Secondary actions: inspect results and continue reading.
Content hierarchy: input > results > empty states.
Interaction model: text entry and tap results.
State requirements: empty, loading, successful results, error.
Accessibility requirements: labels and good keyboard behavior.
Responsive requirements: compact input and result list.
Components to preserve: query state, feedback text, result list pattern.
Components to reconsider: result styling and overall emphasis.
Redesign risk: low.
Dependencies: design tokens and input system.
Future design direction: maintain lightweight behavior while giving the search result list a stronger visual identity.

### Deep Research

Current purpose: show research metadata, trust model, and available database domains.
Current structure: metadata cards and provenance list.
Current strengths: valuable data transparency.
Current weaknesses: can feel data-dense and under-structured.
Primary user goal: understand the research/remapping quality of the Bible database.
Primary action: inspect metadata and trust model.
Secondary actions: inspect database domains.
Content hierarchy: trust model > categories > metadata details.
Interaction model: scroll and inspect content.
State requirements: loading and unavailable states.
Accessibility requirements: readable labels and dense metadata grouping.
Responsive requirements: not highly complex, but should remain readable.
Components to preserve: metadata categories and provenance structure.
Components to reconsider: category card rhythm and content grouping.
Redesign risk: medium.
Dependencies: design system and content hierarchy.
Future design direction: more guided trust model and stronger content grouping.

### Scripture Explorer

Current purpose: inspect a selected verse in context with linked research insight.
Current structure: selected passage, surrounding verses, domains, and CTA to AI.
Current strengths: contextual and useful.
Current weaknesses: still a bit raw and less polished in its visual grouping.
Primary user goal: understand a verse in its wider context.
Primary action: inspect context and prepare for AI discussion.
Secondary actions: open AI or continue reading.
Content hierarchy: selected verse > context > research domains > CTA.
Interaction model: read and navigate to AI.
State requirements: loading, empty, error, success.
Accessibility requirements: strongly readable and semantically clear.
Responsive requirements: flexible stacking should be fine.
Components to preserve: selected verse card and contextual passage pattern.
Components to reconsider: CTA treatment and research grouping.
Redesign risk: medium.
Dependencies: design tokens + AI route continuity.
Future design direction: more editorial clarity around passage context.

### Eden AI

Current purpose: question-answer assistant grounded in Scripture and research context.
Current structure: message list, mode selection, settings strip, composer, citations, history.
Current strengths: most mature feature surface, context controls, citations, history.
Current weaknesses: screen density and visual complexity.
Primary user goal: ask a meaningful Bible question and inspect the answer.
Primary action: send a prompt.
Secondary actions: inspect history, toggle incognito, copy text, revisit citations.
Content hierarchy: message feed > controls > composer.
Interaction model: conversational, multi-step, history-driven.
State requirements: loading, prepare context, retry, failure, success, incognito state.
Accessibility requirements: clear semantics, good focus, clear message states.
Responsive requirements: conversation feed and composer must adapt gracefully.
Components to preserve: message bubbles, citations, history, mode system.
Components to reconsider: density, composer panel, and card rhythm.
Redesign risk: high.
Dependencies: design system, state normalization, shell treatment.
Future design direction: clearer conversation hierarchy and more consistent interaction pattern.

### Profile

Current purpose: personal identity, account state, and study summary.
Current structure: signed-in and signed-out states, account info tiles, study overview, and actions.
Current strengths: clear account segmentation and good semantics.
Current weaknesses: some sections are visually uneven and could use stronger design-system alignment.
Primary user goal: understand and manage account identity and study relationship.
Primary action: update or inspect key account data.
Secondary actions: sign in, edit name, change security, continue study.
Content hierarchy: header > account info > study overview > action group.
Interaction model: lists and modal dialogs.
State requirements: loading, missing profile, error, signed-out, signed-in.
Accessibility requirements: avatars, buttons, and form controls should remain clearly labeled.
Responsive requirements: maintain centered content and readable list layout.
Components to preserve: avatar pattern, state classes, profile sections.
Components to reconsider: grouping and card rhythm.
Redesign risk: medium.
Dependencies: design token foundation and account states.
Future design direction: more consistent section hierarchy and stronger account identity presentation.

### Settings

Current purpose: user preferences and app-level configuration.
Current structure: grouped settings list and controls.
Current strengths: practical and logically grouped.
Current weaknesses: more raw list than polished system surface.
Primary user goal: configure how the app behaves.
Primary action: adjust theme or reading preferences.
Secondary actions: reset settings, inspect app info.
Content hierarchy: each settings section > control rows.
Interaction model: toggles and radio options.
State requirements: loading, error, success.
Accessibility requirements: clear row labels and state semantics.
Responsive requirements: simple list should remain readable.
Components to preserve: setting section grouping and controls.
Components to reconsider: list aesthetics and visual hierarchy.
Redesign risk: low-medium.
Dependencies: token system and section pattern.
Future design direction: cleaner preference grouping with less raw list feeling.

### Notifications

Current purpose: lightweight communication list and read state.
Current structure: list of notifications with read/unread styling.
Current strengths: simple, direct, clear.
Current weaknesses: utility-only surface with little visual differentiation.
Primary user goal: review recent app state or messages.
Primary action: read list content or mark as read.
Secondary actions: read all.
Content hierarchy: list items > empty state.
Interaction model: tap, mark as read.
State requirements: loading, empty, error, success.
Accessibility requirements: standard list semantics are likely enough.
Responsive requirements: simple list flow.
Components to preserve: list semantics and read/unread pattern.
Components to reconsider: limited visual emphasis.
Redesign risk: low.
Dependencies: app shell and list component pattern.
Future design direction: maintain utility but improve list hierarchy and affordances.

### Authentication screens

Current purpose: sign in or register to access account-based features.
Current structure: shared form screen with mode-specific fields.
Current strengths: functional and simple.
Current weaknesses: minimal validation and weak password UX; no password visibility.
Primary user goal: complete sign-in or sign-up.
Primary action: submit the form.
Secondary actions: forgot password and alternate auth mode.
Content hierarchy: form > helper text > CTA > toggle.
Interaction model: field entry, submit, config-aware gating.
State requirements: loading, error, success, config missing.
Accessibility requirements: labels, focus flow, error messaging.
Responsive requirements: single-column form works well.
Components to preserve: form mode pattern and config gating.
Components to reconsider: input styling and validation pattern.
Redesign risk: medium.
Dependencies: input system + design tokens.
Future design direction: more polished and accessible auth UX without changing the actual auth logic.

---

## 25. High-Risk Areas

These areas deserve the most caution because they are either feature-dense or tightly coupled to real systems:

1. Eden AI: large functionality, auth + config gating, history, citations, context flow
2. Bible Reader: complex reading and verse action flow plus notes/storage state
3. Profile: auth-aware user data and account state combined with UI actions
4. Authentication: config gating and Supabase auth logic
5. Shell navigation patterns: core navigation and app behavior should not be shuffled casually
6. Theme foundation: if not built correctly, all screens will drift visually
7. Empty/loading/error patterns: repeated across the app and easy to break during redesign

---

## 26. Low-Risk Areas

1. Notifications screen
2. Search screen
3. Settings screen as a list, once foundation is in place
4. Some utility wrappers around empty and error states, once standardized

These are lower risk because they contain simpler flows and fewer coupled data dependencies compared to AI, Bible reading, or auth.

---

## 27. Recommended First Redesign Phase

### First redesign phase: Design system foundation + app shell normalization

This is the recommended first move because it reduces redesign risk and preserves the app’s working functionality.

Why this is first:

- The app already has a functional feature set and a stable route structure.
- The biggest design issue is not missing functionality; it is inconsistent visual language.
- The current theme layer is partial, not full.
- A design-system foundation gives every later screen a shared set of rules before visual changes begin.

What this phase should include:

- color tokens and semantic roles
- typography scale and spacing scale
- button and input patterns
- card and surface primitives
- section header / state component standards
- shell app bar and nav treatment

What this phase must preserve:

- existing route model
- existing app behavior and providers
- existing shell destinations and Auth required states
- existing functionality in Bible and AI screens

What tests should protect:

- app shell render
- navigation routes
- theme toggling
- settings behavior
- profile state transitions

---

## 28. Verification Results

The blueprint itself is a documentation artifact and does not change production code. For validation, the project should still meet baseline quality checks.

### Required validation commands

- flutter analyze
- flutter test
- git status --short

### Result expectation

- No production source changes
- No dependency changes
- No route changes
- No database changes
- No backend changes
- analyze passes
- tests pass

### Important note

This blueprint is intentionally non-invasive and should not require modifications to the runtime product. If a future redesign phase later changes source, those changes must be documented separately in the later design phase.

---

## 29. Files Changed

This structure intentionally creates exactly one new file in the project root:

- [EDEN_PRE_REDESIGN_BLUEPRINT.md](EDEN_PRE_REDESIGN_BLUEPRINT.md)

No existing application source files were altered while preparing this reconnaissance document.

---

### Final source-grounded conclusion

The current EDEN product is already coherent enough to be useful and feature-rich, but it is not yet visually unified. The right path is not a full redesign of the product logic. It is a design-system and shell-first alignment pass that preserves the strong existing product behaviors, especially the Bible reading flow, AI feature set, and account flows, while cleaning up the visual system and removing duplication.
