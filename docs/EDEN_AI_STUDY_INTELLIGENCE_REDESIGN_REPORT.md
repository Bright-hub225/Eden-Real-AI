# Eden AI Study Intelligence Redesign — Implementation Report

## Executive summary

Study Mode now adapts its investigation effort to the question instead of defaulting nearly every request to the deep path. The change evolves the existing Flutter planner, local Bible/research retrieval, server task planner, Tavily integration, and answer-review pipeline. It does not add a provider, database, external API, or replacement architecture.

The reported fixed Study outline was not inserted by Flutter or a response schema. It was encouraged by a combination of Study prompt framing and a static server completion rubric. A separate retrieval-status path could also encourage the model to report that no Scripture was retrieved. These paths are now addressed independently.

## Baseline findings and root causes

### Response structure

- The prior Study mode contract described its purpose as a “thorough, structured study” and directed the model to organize around context, observations, interpretation, evidence, cross-references, implications, and limits. It did not literally require the example headings, but it created a repeatable outline bias.
- The server’s Study completion criteria were unconditional: they included contextual interpretation, original-language analysis, cross-references, and historical/theological/archaeological distinctions even for questions where those dimensions did not apply. This could make answer review and correction reward unnecessary sections.
- Study task planning already supported multiple evidence needs and subquestions. The planner guidance called them a coverage aid, but the fixed completion criteria could still make the final answer feel templated.
- Flutter’s Markdown renderer styles headings supplied by the model; it does not insert “Summary,” “Observation,” “Biblical Meaning,” “Key Scriptures,” or “Application.” The Study response path has no schema requiring those fields.
- The earlier [Phase 2 Study report](./EDEN_AI_PHASE_2_STUDY_IMPLEMENTATION_REPORT.md) described depth as adaptive. Inspection of the actual planner found that the non-concise, non-focused Study branch selected `deep` in both sides of its final conditional. Most ordinary Study requests therefore inherited deep retrieval/planning, regardless of complexity.

### Scripture-retrieval disclosure

- Flutter preserves typed Scripture retrieval outcomes and may add status context when a translation is unavailable, retrieval fails, returns no record, or is partial.
- Ask and Research had explicit status-aware instructions. Study did not. Its shared translation guidance said to report when requested translation text was unavailable, which could encourage a retrieval caveat even when it did not prevent a useful explanation.
- No Study response formatter hard-coded “no Scripture retrieved.” The behavior was a prompt/context interaction, not a Flutter-generated answer.

### Existing architecture retained

The current path remains:

```text
Flutter request/history
  -> Study workflow and depth assessment
  -> bounded local Bible and research retrieval
  -> existing Eden API request
  -> server task understanding and eligible external search
  -> provider generation
  -> evidence review/correction
  -> existing response, persistence, and Flutter rendering
```

Relevant existing components include [the Study workflow planner](../lib/features/eden_ai/domain/eden_ai_mode_workflow.dart), [the context builder](../lib/features/eden_ai/domain/ai_context_builder.dart), [server orchestration](../server/src/orchestration.ts), [provider prompt construction](../server/src/request.ts), [external retrieval](../server/src/source_retrieval.ts), and [answer review](../server/src/answer_review.ts).

## Implemented changes

### 1. Adaptive Study effort

- Study now defaults to a focused-but-developed response path rather than unconditionally selecting deep.
- Concise and focused lexical questions remain standard. Explicit deep/comprehensive requests, long requests, and questions spanning multiple investigative dimensions select deep.
- The server’s existing four-level complexity assessment now distinguishes concise/direct requests, focused studies, deep analysis, and extensive or multi-domain investigations. It uses this assessment to decide whether model-assisted task planning is justified.
- Study mode selection now starts at standard depth; the question-specific planner promotes requests when needed. Ask, Research, and Compare depth selection was not changed.

### 2. Question-specific planning and review

- The Study prompt now directs the model to identify intent, subject, conversation context, and requested depth, and to choose relevant domains rather than follow a fixed outline.
- Internal subquestions and domain labels are explicitly planning aids. They are not required answer headings and should not be exposed as procedural text.
- Server completion criteria are generated from the request’s evidence needs. Original-language, cross-reference, historical, geographical, archaeological, theological, and source-provenance criteria are included only when relevant.
- Study review and correction guidance now rejects compulsory section sequences and avoids adding generic lookup disclaimers or irrelevant dimensions.

### 3. More relevant retrieval

- Study investigation classification now includes manuscript and textual-criticism requests. Those classifications are preserved even when local Bible retrieval is not applicable.
- Complex Study requests can use up to three bounded external search queries through the existing Tavily integration; standard Study remains capped at one. Existing Research limits and query behavior remain unchanged.
- External lookup is eligible for complex Study investigations even when the question is not an explicitly biblical-history query. Writing requests retain their existing evidence gating.
- Short referential Study follow-ups can reuse recent user-question context for local Bible retrieval and server source search. The resolver is bounded, only applies to short follow-ups, and does not carry prior topics into unrelated new questions.

### 4. Retrieval-status accuracy

- Study now has mode-specific guidance for `not_requested`, `unavailable`, `failed`, `empty`, `partial`, and `complete` Bible lookup outcomes.
- Failed or empty local retrieval is explicitly not evidence that Scripture is absent or unavailable. The answer can proceed using supplied context and careful general knowledge; a lookup limitation should be mentioned only when it materially affects the exact request.
- Exact Bible quotations remain restricted to text supplied in context. Ask and Research retrieval-status behavior was not changed.

### 5. Compatibility and preservation

- No request fields, database schemas, provider contracts, authentication, persistence, or streaming interfaces were replaced.
- No new dataset, map service, scholarly API, or other unavailable capability is claimed.
- No changes were made to the Flutter Markdown renderer, Ask response contract, or Research response contract.
- Existing staged, unstaged, and untracked work was preserved. Nothing was staged or committed.

## Verification

- `flutter test test/unit/ai_context_builder_test.dart test/unit/eden_ai_controller_test.dart` — **81 tests passed**.
- `flutter analyze` on the changed Flutter planner, controller, and context-builder test — **no issues found**.
- Added focused regression cases for Study depth selection, manuscript/textual-criticism classification, follow-up retrieval, unrelated-topic isolation, bounded Study search planning, and Study Scripture-retrieval disclosures.
- Backend Vitest tests and TypeScript build could not be run: the repository defines `npm test` as `vitest run`, but Node.js/npm are unavailable in this environment. VS Code test discovery also found no matching backend test items.
- No live model or external search evaluation was run. Prompt behavior still needs evaluation against the configured provider and representative real conversations.

## Remaining limitations

- There are no dedicated Eden corpora for archaeology, historical documents, manuscript catalogues, academic publications, church history, or historical geography. External evidence depends on configured Tavily search and is limited to returned excerpts/snippets; source-category labels are heuristic candidates, not scholarly verification.
- Local Bible, Strong’s, lexicon, morphology, occurrence, concept, and cross-reference resources remain bounded by the existing datasets and context budget. They should not be described as exhaustive.
- The new follow-up retrieval resolver is intentionally heuristic and limited to short referential follow-ups. The model still receives conversation history for broader continuity, but complex coreference may not always produce optimal retrieval queries.
- Flutter still renders basic Markdown text rather than semantic tables, timelines, or grounded maps. The existing schematic feature is not a general map or historical-geography renderer.
- The backend continues to buffer the provider draft for review/correction before emitting the final answer. This redesign does not change the existing streaming lifecycle or impose a new output-token limit.
- Since backend tests and live provider evaluation were unavailable, backend changes require `npm test` and `npm run build` in a Node.js 20.16+ environment before release.
