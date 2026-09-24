# EDEN DESIGN SYSTEM

## Brand identity

EDEN BIBLE is a calm, trustworthy, Scripture-first product. The visual language should signal clarity, seriousness, and warmth without turning the experience into a decorative SaaS dashboard. The core identity remains anchored in the project’s established palette: deep blue, soft blue, canvas, ink, and muted supporting tones.

The design system is intentionally restrained. The visual hierarchy serves the reading experience first, then research, then AI guidance, then account management. Content should feel grounded and credible, not promotional.

## Color tokens

The app uses a semantic token system derived from the existing brand values and not a random collection of ad hoc colors.

### Core palette

- Primary: `#1769AA`
- Deep blue: `#0B3D6E`
- Soft blue: `#EAF4FC`
- Canvas: `#F7FAFD`
- Ink: `#102A43`
- Muted: `#627D98`

### Semantic roles

The light theme maps to the following semantic roles:

- primary: `#1769AA`
- onPrimary: `#FFFFFF`
- primaryContainer: `#EAF4FC`
- onPrimaryContainer: `#0B3D6E`
- secondary: `#0B3D6E`
- onSecondary: `#FFFFFF`
- surface: `#FFFFFF`
- surfaceContainer: `#F7FAFD`
- surfaceContainerHigh: `#EEF5FB`
- background: `#F7FAFD`
- onBackground: `#102A43`
- onSurface: `#102A43`
- onSurfaceVariant: `#627D98`
- muted: `#627D98`
- divider: `#D9E5F1`
- outline: `#C9D8E8`
- outlineVariant: `#E6EEF6`
- error: `#B3261E`
- warning: `#B7791F`
- success: `#2F7D5A`
- info: `#1769AA`

The dark theme keeps the same semantic structure while using darker surfaces and stronger contrast for text and controls.

## Typography tokens

EDEN uses a lightweight Material 3 typography stack anchored by the app’s existing theme layer. The hierarchy is deliberately simple and readable, with emphasis on readable Scripture and a calm app shell.

### Semantic hierarchy

- display: large, high-contrast heading for rare hero moments
- headline: product-level section titles and primary shell titles
- title: screen titles and clear content summaries
- sectionTitle: grouped content headings
- body: default reading text and list content
- bodyEmphasis: calls to action or stronger supporting text
- label: compact UI labels and field labels
- caption: metadata and helper text
- metadata: verse reference, timestamps, and secondary data
- scriptureText: reading text for verse passages
- aiResponseText: AI answer content with strong readability and spacing

A typical pattern is:

- titleLarge / titleMedium for emphasis
- bodyLarge / bodyMedium for reading and list text
- labelLarge / labelMedium for controls and form fields
- bodySmall and labelSmall for metadata and secondary labels

Inline text styles are avoided when a semantic token or Material typography role already covers the need.

## Spacing tokens

EDEN uses a small predictable scale rather than arbitrary values.

- xs: 4
- sm: 8
- md: 12
- lg: 16
- xl: 20
- xxl: 24
- xxxl: 32

The system supports page padding, section spacing, list gaps, card padding, and form spacing. Random values should not be introduced unless there is a specific content requirement.

## Radius tokens

- small: 8
- medium: 12
- large: 16
- extraLarge: 20
- pill: 999

The app keeps a strong 20px radius identity for cards and surfaces, but not every item should be a heavy rounded container. Input fields, chips, and small controls use the smaller radii for a more grounded feel.

## Elevation and surface tokens

The app keeps the surface hierarchy subtle and controlled.

- flat: 0
- subtle: 1-2
- raised: 4
- floating: 6

EDEN relies more on spacing, background contrast, and borders than on heavy shadows. High-emphasis surfaces are usually created with stronger background contrast or clearer color separation rather than with decorative shadowing.

## Icon rules

- Standard app and navigation icons: 20-24px
- Small utility icons: 16-18px
- Navigation icons: 22-24px
- Semantic icons: match the action or state they express
- Fill vs outline should remain semantically consistent within a surface and not be mixed randomly
- Destructive actions should use a clear error color treatment without being visually noisy

## Button rules

EDEN supports a small but consistent button system built on Material 3.

- Filled buttons: primary actions and committed actions
- Outlined buttons: secondary or lower-emphasis actions
- Text buttons: tertiary actions, confirmations, or inline actions
- Icon buttons: compact actions with a clear tooltip and accessible label
- Compact actions: use smaller padding, consistent icon spacing, and clear target size

Primary actions must feel consistently primary across the app. Secondary actions remain low-visual-emphasis but still legible. Disabled states must be visually clear without being ambiguous.

## Input rules

Inputs follow a single design language:

- filled or tinted surfaces with rounded corners
- clear focus outline or color change
- readable label text and hint text
- consistent form field padding
- error styling communicates the issue without overwhelming the form

The system does not change validation logic; it only makes the presentation consistent.

## Section rules

Sections use clear hierarchy instead of decorative framing.

- section header: label + optional supporting text + optional trailing action
- grouped content: uses spacing and surface changes to show relationship
- standalone content: can remain on a neutral surface when a card would be visually noisy

A section is not automatically a card. The app should distinguish between grouped information and content that truly needs separation.

## State components

The app now includes shared foundational state widgets:

- EdenLoadingState
- EdenEmptyState
- EdenErrorState

These support a consistent loading/empty/error approach without forcing every screen into a single visual pattern.

## Navigation rules

The shell remains route-stable and destination-stable. The app maintains the original five shell destinations:

- Home
- Bible
- Eden AI
- Settings
- Profile

The implemented shell uses a Material 3 navigation system with a calm, premium surface treatment and no floating action button visual overload. The actual shell rules are:

- compact phones use a rounded bottom navigation bar with five primary destinations
- wider layouts switch to a left-side navigation rail while keeping the same destination set
- selected items use the Eden primary container treatment; unselected items stay in the muted surface text system
- Eden AI remains the special center/featured destination but is intentionally integrated into the same destination system rather than acting as a floating decorative button
- safe-area spacing is preserved above and below the navigation surface to avoid clipping content or the Android gesture area
- icon and label sizing remain consistent across light and dark surfaces

The design system standardizes the visual treatment for:

- selected/unselected state
- navigation icon sizing
- material surface treatment
- shell spacing and safe-area behavior
- responsive shell adaptation for compact and wide layouts

The center AI destination remains visually prominent but not decorative or unrelated to the rest of the product.

## App bar rules

App bars should remain simple and purposeful.

- title uses product or section hierarchy
- trailing actions remain explicit and compact
- contribution to content hierarchy is clear
- minimal elevation or border separation when needed
- app bar treatment must respect the shell system and not be visually random from screen to screen

## Accessibility rules

- minimum touch targets remain large enough for finger use
- icons use tooltips or labels where they are the only visible treatment
- text and controls remain legible with large text scaling
- contrast is maintained in both light and dark theme
- disabled states are visually distinctive and not silent
- forms include clear labels and error messaging without relying on color alone

## Dark-mode rules

Dark mode uses the same semantic roles and the same purpose-driven system, not a simple inversion of light-mode colors.

Dark surfaces are deeper and calmer, while text remains readable and semantic roles remain clear. The goal is a coherent dark mode that feels intentional rather than simply black-and-white high-contrast.

## Responsive foundation

The app remains mobile-first, and the shell pattern remains intentionally simple. The foundation now includes the ability to use a constrained content width on larger screens without forcing complex tablet layouts. The goal is readability and consistency, not a complete responsive redesign.

## Component usage rules

- Use semantic surfaces before decorative containers.
- Prefer semantic content hierarchy over random visual emphasis.
- Use cards where they improve grouping; do not turn every block into a card.
- Reuse shared primitives rather than local repetition.
- Do not create fake content or decorative placeholder states.

## Home screen rules

The Home screen is the front door of EDEN BIBLE and follows a Scripture-first hierarchy:

- identity and greeting establish orientation without promotional language
- Daily Verse is the strongest content surface and uses readable theme typography with a restrained primary accent
- Continue Reading presents the stored reading position as a lightweight bordered row
- Study groups existing Bible, search, research, AI, and notification actions without making every destination a large card
- Eden AI remains a distinct tinted entry point beneath Scripture and continues to use the existing authenticated route and gating
- recommendation, saved-study summary, and unavailable explorer content remain supporting information

Home section headers use the shared `HomeSectionTitle` pattern with consistent tokenized spacing and title-medium typography. Cards are reserved for content that benefits from grouping; the Daily Verse uses a flat surface with an accent rule, while Continue Reading and empty states use borders or subtle surface contrast instead of elevation.

Home content is constrained to a readable maximum width on wider layouts and keeps one vertical flow on compact layouts. Horizontal action groups wrap naturally for narrow screens, and bottom content retains shell-safe padding.

Home uses the shared loading and error state widgets. Offline status is communicated as quiet supporting text with an icon. Empty and unavailable states remain concise and preserve their existing meaning and actions. Scripture, controls, references, disabled states, and supporting text use semantic theme colors so the same hierarchy works in light and dark mode. Existing tooltips remain on icon-only verse actions for accessibility.

## Bible Reader and Search rules

The Bible reader and search screens now follow a calm, Scripture-first hierarchy that keeps the text as the visual center while preserving the full feature set and data flow.

### Bible Reader

- book and chapter are kept visible as the primary location context in a compact header above the reading area
- chapter selection and text-size controls remain available without competing with the verse text itself
- the reading area uses a safe, readable text rhythm with an intentionally restrained max width on wide layouts so long passages remain comfortable to read
- verse numbers remain secondary and compact, using the semantic primary color rather than a decorative highlight
- the verse list remains a single-column flow with generous line spacing and carefully separated blocks instead of card-like verse containers
- study tools remain collapsible and contextual rather than permanently dominating the page
- long-press verse actions remain exactly as the current feature set defines: AI, research, bookmark, highlight, and notes
- reader loading, empty, and error states remain faithful to the current repository behavior while using the same calm EDEN state treatment

### Bible Search

- the search field remains the first interaction and is styled as a purposeful research input, not a generic banner or floating card
- result items prioritize the verse reference, then the Scripture text, then the matching term emphasis
- results remain list-based and readable, with spacing and separators rather than oversized cards
- matching terms stay readable in both light and dark mode without overly saturated highlighting
- empty states explain what was searched and why no result was found instead of using generic filler copy
- loading and error states use the shared EDEN state components so the interface stays stable while search runs
- the real SQLite/FTS search engine and result semantics are preserved; the redesign only improves the visual hierarchy and scanning speed

### Deep Research and Scripture Explorer

- Deep Research emphasizes the trust model first, then discovered table domains, and only then the detailed metadata it can show from the local edition
- domain cards remain data-driven and readable, with neutral borders and a clear available/unavailable state rather than a noisy card stack
- verse provenance is explained in plain language so users understand whether a table is source-derived or unavailable without needing specialized schema knowledge
- Scripture Explorer centers the selected verse and frames surrounding context as a readable passage, not a dense list of undifferentiated metadata
- context sections keep a visible hierarchy: selected verse > surrounding passage > verified domains > AI-ready action
- AI CTA remains clearly action-oriented and does not compete with the Scripture itself
- the underlying runtime data, route behavior, and database metadata model are preserved; the design only improves scanning, hierarchy, and trust cues

### Responsive and accessibility behavior

- wide layouts use a constrained reading width rather than stretching entire chapters to the full viewport
- compact phone layouts preserve a clear reading column and supported controls without crowding the text
- text scaling remains supported without fixed-height clipping or stacked controls that obscure Scripture
- semantic labels and tooltips are retained for icon-only actions so the reader remains accessible
- dark mode continues to rely on the same semantic color roles rather than a blanket inverted design

## Anti-patterns

The following patterns are avoided in the foundation:

- random hardcoded colors
- arbitrary spacing values
- scattered inline text styles without hierarchy
- card-heavy surfaces with no purpose
- decorative gradients without meaning
- overuse of shadows and floating elements
- visual noise from oversized or repeated emphasis
- global dark mode inversion without semantic mapping

## Implementation status

This Phase 1 design-system foundation is intended to preserve the current app behavior while normalizing the project’s visual foundation. It does not redesign the feature screens individually. It creates the input, surface, spacing, shell, and state patterns that later screens can inherit.
