# Bible app UX research

This is a product-pattern review, not a copy of another app's branding or UI. Sources reviewed: YouVersion Bible App, Logos, Blue Letter Bible, Olive Tree Bible, and Bible Gateway public product pages and known product workflows.

| Feature | App | What it does well | Why users need it | Eden decision | Eden implementation |
|---|---|---|---|---|---|
| Daily Scripture | YouVersion | Makes opening the app immediately useful with daily engagement | Gives readers a simple first action | Implement | Date-stable weighted-random local Bible verse (70% Pauline epistles, 15% Old Testament, 15% other New Testament) with reference and open-reader action |
| Bible plans | YouVersion, Bible Gateway | Turns reading into a repeatable habit | Helps users know what to read next | Defer until local plan store exists | Add local plan repository and progress model before showing percentages |
| Deep study and linked resources | Logos, Blue Letter Bible | Progressive access to lexical and study resources | Supports serious study without removing simple reading | Implement progressively | Study Mode and Deep Research expose only detected database-backed domains |
| Strong's and original languages | Blue Letter Bible, Logos | Connects words, lemmas, definitions, and occurrences | Helps users investigate word meaning | Defer detail views until schema is verified | Build adapters from actual Strong's/lexicon/morphology tables |
| Offline reading | YouVersion Lite, Olive Tree | Keeps the core Bible available with limited connectivity | Bible reading should not depend on a network | Implement | Read-only bundled SQLite database and local repository |
| Notes, highlights, bookmarks | YouVersion, Olive Tree | Lets users turn reading into personal study | Preserves discoveries for later | Defer UI until local user database exists | Separate user-data store with sync metadata |
| Search and discovery | Bible Gateway, YouVersion, Blue Letter Bible | Fast reference, phrase, and topic discovery | Readers often arrive with a passage or question | Implement after schema audit | FTS/repository search with reference parsing and pagination |
| Audio and prayer | YouVersion | Extends Bible habit beyond text | Supports different contexts and reflection | Defer | Do not show playback or prayer claims until data/services exist |
| AI assistance | Current Bible products and research tools | Provides guided questions and synthesis | Helps users move from reading to inquiry | Implement with guardrails | Authenticated Eden AI gateway grounded by local retrieval; no client secret |
| Accessibility and readability | Leading apps broadly | Font controls, clear hierarchy, and touch-friendly controls | Bible reading must remain comfortable | Implement | Scalable reader text, Material semantics, high contrast, progressive disclosure |

## Eden direction
Eden's differentiator is the sequence READ -> STUDY -> RESEARCH -> ASK. Home should prioritize a real next action, show the local Daily Scripture, and expose only capabilities that are implemented or clearly marked unavailable. The interface should feel like a Bible command center, not a feature catalog.
