import { performance } from 'node:perf_hooks';
import type { EdenMode } from './request.js';
import { recordRequestStage } from './performance_telemetry.js';
import { extractPassageTargets } from './semantic_intelligence.js';

export type RetrievedSource = {
  id: string;
  title: string;
  url: string;
  publisher?: string;
  author?: string;
  publishedAt?: string;
  excerpt: string;
  sourceFormat?: 'search_snippet' | 'full_document' | 'partial_document' | 'section' | 'abstract' | 'inaccessible';
  documentId?: string;
  section?: string;
  pageStart?: number;
  pageEnd?: number;
  retrievalCheckpoint?: string;
  relevance?: {
    score: number;
    signals: string[];
  };
  sourceCategory?:
    | 'primary_candidate'
    | 'secondary_candidate'
    | 'tertiary_candidate'
    | 'institutional'
    | 'unknown';
};

export type SourceLookup = {
  status: 'not_requested' | 'not_configured' | 'available' | 'partial' | 'no_results' | 'failed';
  checkedAt?: string;
  sources: RetrievedSource[];
  pagination?: {
    providerPageSize: number;
    pagesChecked: number;
    recordsSeen: number;
    exhausted: boolean;
    duplicateRecordsRemoved: number;
    providerLimitation?: string;
  };
};

export function rankRelevantSources(
  sources: RetrievedSource[],
  query: string,
): RetrievedSource[] {
  const references = extractPassageTargets(query);
  const terms = [...new Set(
    query.toLowerCase()
      .replace(/[^a-z0-9\s]/gi, ' ')
      .split(/\s+/)
      .filter((term) => term.length >= 4 && !RANKING_STOP_WORDS.has(term)),
  )];
  return sources
    .map((source, originalIndex) => {
      const title = `${source.title} ${source.section ?? ''}`.toLowerCase();
      const excerpt = source.excerpt.toLowerCase();
      const metadata = `${source.publisher ?? ''} ${source.author ?? ''} ${source.url}`.toLowerCase();
      const haystack = `${title} ${excerpt} ${metadata}`;
      const sourceReferences = extractPassageTargets(haystack);
      let score = 0;
      const signals: string[] = [];
      if (references.some((reference) =>
        sourceReferences.some((sourceReference) =>
          normalizeReference(reference) === normalizeReference(sourceReference),
        ),
      )) {
        score += 1000;
        signals.push('exact_biblical_reference');
      } else if (references.some((reference) =>
        sourceReferences.some((sourceReference) =>
          referenceBookChapter(reference) === referenceBookChapter(sourceReference),
        ),
      )) {
        score += 100;
        signals.push('related_biblical_passage');
      }
      const titleMatches = terms.filter((term) => title.includes(term)).length;
      const excerptMatches = terms.filter((term) => excerpt.includes(term)).length;
      const metadataMatches = terms.filter((term) => metadata.includes(term)).length;
      if (titleMatches + excerptMatches + metadataMatches > 0) {
        score += titleMatches * 4 + excerptMatches * 2 + metadataMatches;
        signals.push('lexical_context_match');
      }
      const entityMatches = terms.filter((term) =>
        BIBLICAL_ENTITY_TERMS.has(term) && haystack.includes(term),
      ).length;
      if (entityMatches > 0) {
        score += entityMatches * 3;
        signals.push('entity_match');
      }
      const historicalTerms = terms.filter((term) =>
        HISTORICAL_CONTEXT_TERMS.has(term),
      );
      if (historicalTerms.some((term) => haystack.includes(term))) {
        score += 2;
        signals.push('historical_context_match');
      }
      if (
        source.sourceCategory === 'primary_candidate' ||
        source.sourceCategory === 'institutional'
      ) {
        score += 2;
        signals.push('source_category_metadata');
      }
      if (source.sourceFormat === 'full_document') {
        score += 3;
        signals.push('full_document_completeness');
      } else if (source.sourceFormat === 'section') {
        score += 2;
        signals.push('section_completeness');
      } else if (source.sourceFormat === 'search_snippet') {
        signals.push('search_snippet_only');
      }
      return {
        source: {
          ...source,
          relevance: { score, signals },
        },
        originalIndex,
        score,
      };
    })
    .sort((a, b) =>
      b.score - a.score ||
      a.originalIndex - b.originalIndex,
    )
    .map((item) => item.source);
}

const RANKING_STOP_WORDS = new Set([
  'about', 'after', 'also', 'among', 'because', 'been', 'being', 'between',
  'could', 'does', 'from', 'have', 'into', 'more', 'most', 'other', 'should',
  'that', 'their', 'there', 'these', 'they', 'this', 'those', 'through',
  'under', 'very', 'what', 'when', 'where', 'which', 'while', 'with', 'would',
]);
const BIBLICAL_ENTITY_TERMS = new Set([
  'abraham', 'antioch', 'babylon', 'david', 'elijah', 'isaac', 'jacob',
  'jerusalem', 'jesus', 'john', 'mary', 'moses', 'nineveh', 'paul', 'peter',
  'rome', 'solomon',
]);
const HISTORICAL_CONTEXT_TERMS = new Set([
  'archaeology', 'archaeological', 'chronology', 'empire', 'exile', 'historical',
  'inscription', 'kingdom', 'manuscript',
]);

function normalizeReference(reference: string): string {
  return reference.toLowerCase().replace(/[^a-z0-9]/g, '');
}

function referenceBookChapter(reference: string): string {
  const match = reference.match(/^(.+?)\s+(\d{1,3})/);
  return match
    ? `${match[1]?.toLowerCase().replace(/[^a-z0-9]/g, '')}${match[2]}`
    : normalizeReference(reference);
}

type SourceConfig = {
  tavilyApiKey?: string;
  tavilyBaseUrl: string;
};

const LOOKUP_TIMEOUT_MS = 7000;
const MAX_RESULTS_PER_TAVILY_REQUEST = 20;

const WRITING_REQUEST_PATTERN =
  /\b(write|draft|create|compose|prepare|craft|edit|proofread|correct|rewrite|polish|revise|improve|summari[sz]e|translate|transform|turn)\b|\bmake\s+(this|it|the following)\s+(sound|more|clear|professional|natural)\b/i;
const WRITING_EVIDENCE_PATTERN =
  /\b(research|source|citation|cite|histor(?:y|ical)|academic|scholarly|current|latest|evidence|bible|scripture|theolog|documentary|thesis|dissertation|verify|fact[- ]check)\b/i;
const ASK_EVIDENCE_REQUEST_PATTERN =
  /\b(?:historians?|historical(?:ly)?|historical research|primary sources?|source[- ]backed|with sources|with citations|cite(?: your| the)? sources|provide sources|external sources?|according to (?:researchers|historians|scholars|studies)|what do (?:researchers|historians|scholars|studies) say|what does the evidence show|how do we know|back (?:this|that|it) up|strong(?:'s)?\s*(?:#?\s*[gh]\d+|number|identifier|concordance|reference|definition)|lexicon|lemma|morpholog(?:y|ical)|original[- ]language|(?:greek|hebrew|aramaic)\s+(?:word|meaning|term|lemma|language|lexicon|morphology)|(?:word|term|lemma)\b.{0,60}\b(?:greek|hebrew|aramaic)|academic consensus|scholarly consensus|academic research|academic disagreements?|scholarly disagreements?|scholarly disagreement|(?:academics?|scholars?)\s+(?:differ|disagree|debate|contest)|(?:academics?|scholars?)\b.{0,80}\b(?:differ|disagree|debate|contest)|scholarly (?:views?|interpretations?|arguments?|research|analysis)|what do (?:biblical )?scholars? (?:disagree|debate|argue|say|think)|what does (?:historical )?research say|scholarly arguments?|disputed doctrine|(?:disputed|contested)\s+(?:theological|doctrinal|biblical)?\s*(?:claim|question|issue|doctrine|interpretation)|(?:claim|doctrine|interpretation)\b.{0,40}\b(?:disputed|contested|debated)|(?:different|competing|conflicting|divergent|main|major|various) interpretations?)\b/i;
const ASK_CASUAL_GREETING_PATTERN =
  /^\s*(?:(?:hi|hello|hey)[,!\s]+)?(?:hi|hello|hey|good (?:morning|afternoon|evening)|how are you(?: doing)?(?: today)?|what(?:'s| is) up|how(?:'s| is) it going)[.!?]?\s*$/i;

export function shouldRetrieveSources(
  mode: EdenMode,
  question: string,
  requiresCurrentInformation = false,
): boolean {
  if (
    !requiresCurrentInformation &&
    WRITING_REQUEST_PATTERN.test(question) &&
    !WRITING_EVIDENCE_PATTERN.test(question)
  ) return false;
  if (mode === 'ask' && ASK_CASUAL_GREETING_PATTERN.test(question)) return false;
  if (mode === 'research') return true;
  if (mode === 'compare') {
    return WRITING_EVIDENCE_PATTERN.test(question) ||
      /\b(history|historical|scholar|academic|source|evidence)\b/i.test(question);
  }
  if (requiresCurrentInformation) return true;
  if (mode === 'ask' && ASK_EVIDENCE_REQUEST_PATTERN.test(question)) return true;
  if (mode === 'ask') {
    return /\b(?:when did|when was|where did|biography|born|died|archaeolog(?:y|ical)|chronolog(?:y|ical)|manuscript|citation|cite|source|evidence|research|current|latest|recent|today|this year|20\d{2})\b/i.test(question) ||
      /\b(who is|what is|what are)\b.{0,80}\b(president|prime minister|monarch|king|queen|leader|ceo|weather|stock price|exchange rate|population)\b/i.test(question);
  }
  if (
    mode === 'study' &&
    /\b(?:manuscript|dead sea scrolls?|septuagint|masoretic|textual criticism|textual variant|doctrine|denomination|church history|patristic|church father)\b/i.test(question)
  ) return true;
  return /\b(current|today|latest|recent|now|this year|20\d{2}|history|historical|archaeology|archaeological|geography|geographical|chronology|chronological|empire|kingdom|civilization|exile|migration|scholar(?:ly)?|academic|commentar(?:y|ies)|church fathers?|primary source|evidence|studies|research|according to|cite|citation|source|who was|when did|where did|biography|born|died)\b/i.test(question) ||
    /\b(who is|what is|what are)\b.{0,80}\b(president|prime minister|monarch|king|queen|leader|ceo|weather|stock price|exchange rate|population)\b/i.test(question);
}

export function findUnmatchedSourceMarkers(
  answer: string,
  sources: RetrievedSource[],
): string[] {
  const supplied = new Set(sources.map((source) => source.id));
  const unmatched = new Set<string>();
  for (const match of answer.matchAll(/\[(S\d+)\]/g)) {
    const marker = match[1];
    if (marker && !supplied.has(marker)) unmatched.add(marker);
  }
  return [...unmatched];
}

export function mergeSourceLookups(primary: SourceLookup, followUp: SourceLookup): SourceLookup {
  const sources: RetrievedSource[] = [];
  const seenSources = new Set<string>();
  for (const source of interleaveSources([primary.sources, followUp.sources])) {
    const identity = `${source.url}\u0000${source.excerpt}`;
    if (seenSources.has(identity)) continue;
    seenSources.add(identity);
    sources.push({ ...source, id: `S${sources.length + 1}` });
  }
  const hadFailure = primary.status === 'partial' ||
    primary.status === 'failed' ||
    followUp.status === 'partial' ||
    followUp.status === 'failed';
  const missedFollowUp = primary.sources.length > 0 && followUp.status === 'no_results';
  return {
    status: sources.length
      ? hadFailure || missedFollowUp ? 'partial' : 'available'
      : hadFailure ? 'failed' : 'no_results',
    checkedAt: followUp.checkedAt ?? primary.checkedAt,
    sources,
    pagination: primary.pagination || followUp.pagination
      ? {
          providerPageSize: MAX_RESULTS_PER_TAVILY_REQUEST,
          pagesChecked: (primary.pagination?.pagesChecked ?? 0) +
            (followUp.pagination?.pagesChecked ?? 0),
          recordsSeen: (primary.pagination?.recordsSeen ?? 0) +
            (followUp.pagination?.recordsSeen ?? 0),
          exhausted: Boolean(primary.pagination?.exhausted) &&
            Boolean(followUp.pagination?.exhausted),
          duplicateRecordsRemoved: (primary.pagination?.duplicateRecordsRemoved ?? 0) +
            (followUp.pagination?.duplicateRecordsRemoved ?? 0),
          providerLimitation: [...new Set([
            primary.pagination?.providerLimitation,
            followUp.pagination?.providerLimitation,
          ].filter((value): value is string => Boolean(value)))].join(' ') || undefined,
        }
      : undefined,
  };
}

export async function retrieveSources(
  mode: EdenMode,
  question: string,
  config: SourceConfig,
  fetcher: typeof fetch = fetch,
  requestSignal?: AbortSignal,
  searchPlan?: { requiresCurrentInformation?: boolean; queries?: string[] },
): Promise<SourceLookup> {
  if (!shouldRetrieveSources(mode, question, searchPlan?.requiresCurrentInformation)) {
    return { status: 'not_requested', sources: [] };
  }
  if (!config.tavilyApiKey) {
    return { status: 'not_configured', sources: [] };
  }

  const controller = new AbortController();
  const abortFromRequest = () => controller.abort();
  if (requestSignal?.aborted) controller.abort();
  else requestSignal?.addEventListener('abort', abortFromRequest, { once: true });
  const timeout = setTimeout(() => controller.abort(), LOOKUP_TIMEOUT_MS);
  const searchStartedAt = performance.now();
  let searchQueryCount = 0;
  let searchResultCount = 0;
  let searchRecorded = false;
  try {
    const queries = planSearchQueries(mode, question, searchPlan?.queries);
    searchQueryCount = queries.length;
    if (queries.length > 0) {
      recordRequestStage('external_search_started', undefined, {
        mode,
        queryCount: queries.length,
      });
    } else {
      searchRecorded = true;
    }
    const results = await Promise.all(queries.map(async (query) => {
      try {
        const querySources: RetrievedSource[] = [];
        const seenIdentities = new Set<string>();
        let duplicateRecordsRemoved = 0;
        let pagesChecked = 0;
        let recordsSeen = 0;
        let exhausted = false;
        for (let offset = 0; ; offset += MAX_RESULTS_PER_TAVILY_REQUEST) {
          const response = await fetcher(`${config.tavilyBaseUrl}/search`, {
            method: 'POST',
            signal: controller.signal,
            headers: { 'content-type': 'application/json' },
            body: JSON.stringify({
              api_key: config.tavilyApiKey,
              query,
              search_depth: mode === 'research' ? 'advanced' : 'basic',
              max_results: MAX_RESULTS_PER_TAVILY_REQUEST,
              offset,
              include_answer: false,
              include_raw_content: false,
            }),
          });
          pagesChecked += 1;
          if (!response.ok) {
            return {
              failed: true,
              sources: querySources,
              pagination: {
                providerPageSize: MAX_RESULTS_PER_TAVILY_REQUEST,
                pagesChecked,
                recordsSeen,
                exhausted: false,
                duplicateRecordsRemoved,
                providerLimitation: 'Tavily returned an unsuccessful provider page.',
              },
            };
          }
          const payload: unknown = await response.json();
          const page = parseResults(payload);
          recordsSeen += page.length;
          let added = 0;
          for (const source of page) {
            const identity = `${source.url}\u0000${source.excerpt}`;
            if (seenIdentities.has(identity)) {
              duplicateRecordsRemoved += 1;
              continue;
            }
            seenIdentities.add(identity);
            querySources.push({ ...source, id: `S${querySources.length + 1}` });
            added += 1;
          }
          if (page.length < MAX_RESULTS_PER_TAVILY_REQUEST) {
            exhausted = true;
            break;
          }
          if (added === 0) {
            exhausted = false;
            break;
          }
          if (controller.signal.aborted) break;
        }
        return {
          failed: false,
          sources: querySources,
          pagination: {
            providerPageSize: MAX_RESULTS_PER_TAVILY_REQUEST,
            pagesChecked,
            recordsSeen,
            exhausted,
            duplicateRecordsRemoved,
            providerLimitation: exhausted
              ? undefined
              : 'The provider page contained repeated records; Eden stopped to avoid an infinite pagination loop.',
          },
        };
      } catch {
        return {
          failed: true,
          sources: [] as RetrievedSource[],
          pagination: {
            providerPageSize: MAX_RESULTS_PER_TAVILY_REQUEST,
            pagesChecked: 0,
            recordsSeen: 0,
            exhausted: false,
            duplicateRecordsRemoved: 0,
            providerLimitation: 'Tavily retrieval failed before pagination could complete.',
          },
        };
      }
    }));
    const sources: RetrievedSource[] = [];
    const seenRecords = new Set<string>();
    const sourceGroups = results.map((result) => result.sources);
    const candidates = mode === 'research'
      ? interleaveSources(sourceGroups)
      : sourceGroups.flat();
    const rankedCandidates = rankRelevantSources(
      candidates,
      question,
    );
    for (const source of rankedCandidates) {
      const identity = `${source.url}\u0000${source.excerpt.trim().toLowerCase()}`;
      if (seenRecords.has(identity)) continue;
      seenRecords.add(identity);
      sources.push({ ...source, id: `S${sources.length + 1}` });
    }
    const hasFailures = results.some((result) => result.failed);
    const paginationResults = results.map((result) => result.pagination);
    const pagination = {
      providerPageSize: MAX_RESULTS_PER_TAVILY_REQUEST,
      pagesChecked: paginationResults.reduce((sum, item) => sum + item.pagesChecked, 0),
      recordsSeen: paginationResults.reduce((sum, item) => sum + item.recordsSeen, 0),
      exhausted: paginationResults.length > 0 &&
        paginationResults.every((item) => item.exhausted),
      duplicateRecordsRemoved: paginationResults.reduce(
        (sum, item) => sum + item.duplicateRecordsRemoved,
        0,
      ),
      providerLimitation: [...new Set(
        paginationResults
          .map((item) => item.providerLimitation)
          .filter((value): value is string => Boolean(value)),
      )].join(' ') || undefined,
    };
    const searchLookup: SourceLookup = {
      status: sources.length
        ? hasFailures ? 'partial' : 'available'
        : hasFailures ? 'failed' : 'no_results',
      checkedAt: new Date().toISOString(),
      sources,
      pagination,
    };
    searchResultCount = sources.length;
    if (searchQueryCount > 0) {
      recordRequestStage(
        'external_search_completed',
        performance.now() - searchStartedAt,
        {
          mode,
          queryCount: searchQueryCount,
          sourceCount: searchResultCount,
          status: searchLookup.status,
          success: searchLookup.status !== 'failed',
        },
      );
    }
    searchRecorded = true;
    if (mode === 'research' && sources.length > 0) {
      const extractionStartedAt = performance.now();
      recordRequestStage('external_extraction_started', undefined, {
        mode,
        sourceCount: sources.length,
      });
      const documentLookup = await extractDocumentSections(
        sources,
        config,
        fetcher,
        requestSignal,
      );
      recordRequestStage(
        'external_extraction_completed',
        performance.now() - extractionStartedAt,
        {
          mode,
          sourceCount: documentLookup.sources.length,
          status: documentLookup.status,
          success: documentLookup.status !== 'failed',
        },
      );
      if (documentLookup.sources.length > 0) {
        return mergeSourceLookups(searchLookup, documentLookup);
      }
    }
    return searchLookup;
  } catch {
    if (!searchRecorded && searchQueryCount > 0) {
      recordRequestStage(
        'external_search_completed',
        performance.now() - searchStartedAt,
        {
          mode,
          queryCount: searchQueryCount,
          sourceCount: searchResultCount,
          status: 'failed',
          success: false,
        },
      );
    }
    return { status: 'failed', sources: [] };
  } finally {
    clearTimeout(timeout);
    requestSignal?.removeEventListener('abort', abortFromRequest);
  }
}

export async function extractDocumentSections(
  sources: RetrievedSource[],
  config: SourceConfig,
  fetcher: typeof fetch = fetch,
  requestSignal?: AbortSignal,
): Promise<SourceLookup> {
  if (!config.tavilyApiKey || sources.length === 0) {
    return { status: sources.length === 0 ? 'no_results' : 'not_configured', sources: [] };
  }
  const controller = new AbortController();
  const abortFromRequest = () => controller.abort();
  if (requestSignal?.aborted) controller.abort();
  else requestSignal?.addEventListener('abort', abortFromRequest, { once: true });
  const timeout = setTimeout(() => controller.abort(), LOOKUP_TIMEOUT_MS);
  const extracted: RetrievedSource[] = [];
  let failed = false;
  try {
    for (let offset = 0; offset < sources.length; offset += 20) {
      const batch = sources.slice(offset, offset + 20);
      try {
        const response = await fetcher(`${config.tavilyBaseUrl}/extract`, {
          method: 'POST',
          signal: controller.signal,
          headers: { 'content-type': 'application/json' },
          body: JSON.stringify({
            api_key: config.tavilyApiKey,
            urls: batch.map((source) => source.url),
          }),
        });
        if (!response.ok) {
          failed = true;
          continue;
        }
        const payload: unknown = await response.json();
        if (!payload || typeof payload !== 'object' || Array.isArray(payload)) {
          failed = true;
          continue;
        }
        const record = payload as Record<string, unknown>;
        const results = Array.isArray(record.results) ? record.results : [];
        const failedResults = Array.isArray(record.failed_results) ? record.failed_results : [];
        if (failedResults.length > 0) failed = true;
        for (const raw of results) {
          if (!raw || typeof raw !== 'object' || Array.isArray(raw)) continue;
          const result = raw as Record<string, unknown>;
          if (typeof result.url !== 'string') continue;
          let url: URL;
          try {
            url = new URL(result.url);
          } catch {
            continue;
          }
          const matched = batch.find((source) => source.url === url.toString()) ??
            batch.find((source) => source.url === result.url);
          if (!matched) continue;
          const rawContent = typeof result.raw_content === 'string'
            ? result.raw_content.trim()
            : '';
          if (!rawContent) {
            failed = true;
            continue;
          }
          const sectionContent = rawContent.replace(/\u0000/g, '').trim();
          const sectionSize = 16000;
          if (sectionContent.length <= sectionSize) {
            extracted.push({
              ...matched,
              excerpt: sectionContent,
              sourceFormat: 'full_document',
              documentId: url.toString(),
              section: 'document',
              retrievalCheckpoint: `url:${url.toString()}:complete`,
            });
          } else {
            for (let start = 0; start < sectionContent.length; start += sectionSize) {
              const end = Math.min(sectionContent.length, start + sectionSize);
              extracted.push({
                ...matched,
                excerpt: sectionContent.slice(start, end),
                sourceFormat: 'section',
                documentId: url.toString(),
                section: `section-${Math.floor(start / sectionSize) + 1}`,
                retrievalCheckpoint: `url:${url.toString()}:section:${Math.floor(start / sectionSize) + 1}`,
              });
            }
          }
        }
      } catch {
        failed = true;
      }
      if (controller.signal.aborted) break;
    }
  } finally {
    clearTimeout(timeout);
    requestSignal?.removeEventListener('abort', abortFromRequest);
  }
  return {
    status: extracted.length > 0
      ? failed ? 'partial' : 'available'
      : failed ? 'failed' : 'no_results',
    checkedAt: new Date().toISOString(),
    sources: extracted,
  };
}

function interleaveSources(sourceGroups: RetrievedSource[][]): RetrievedSource[] {
  const sources: RetrievedSource[] = [];
  const maximumGroupLength = Math.max(0, ...sourceGroups.map((group) => group.length));
  for (let sourceIndex = 0; sourceIndex < maximumGroupLength; sourceIndex++) {
    for (const group of sourceGroups) {
      const source = group[sourceIndex];
      if (source) sources.push(source);
    }
  }
  return sources;
}

function inferSourceCategory(
  hostname: string,
  title: string,
  excerpt: string,
): RetrievedSource['sourceCategory'] {
  const text = `${hostname} ${title} ${excerpt}`.toLowerCase();
  if (/\b(?:museum|archive|archives|library|cathedral|government|nara|loc\.gov)\b/i.test(text)) {
    return 'institutional';
  }
  if (/doi\.org|journal|peer.?review|university|institution|academic|scholar/i.test(text)) {
    return 'secondary_candidate';
  }
  if (/encyclopedia|britannica|reference|dictionary|overview/i.test(text)) {
    return 'tertiary_candidate';
  }
  if (/letter|inscription|manuscript|eyewitness|chronicle|archive|decree|epigraph/i.test(text)) {
    return 'primary_candidate';
  }
  return 'unknown';
}

export function planSearchQueries(
  mode: EdenMode,
  question: string,
  plannedQueries: string[] = [],
): string[] {
  const boundedPlannedQueries = plannedQueries
    .map((query) => query.replace(/\s+/g, ' ').trim().slice(0, 240))
    .filter((query) => query.split(/\s+/).length >= 2);
  if (boundedPlannedQueries.length > 0) {
    if (mode === 'study') {
      const candidates = [question, ...boundedPlannedQueries]
        .map((query) => buildSearchQuery(mode, query))
        .filter((query) => query.split(/\s+/).length >= 2);
      const unique = new Map<string, string>();
      for (const query of candidates) unique.set(query.toLowerCase(), query);
      return [...unique.values()];
    }
    if (mode !== 'research' && mode !== 'compare') {
      return boundedPlannedQueries;
    }
    const candidates = [question, ...boundedPlannedQueries]
      .map((query) => query.replace(/\s+/g, ' ').trim())
      .filter((query) => query.split(/\s+/).length >= 2)
      .map((query) => buildSearchQuery(mode, query));
    const unique = new Map<string, string>();
    for (const query of candidates) unique.set(query.toLowerCase(), query);
    return [...unique.values()];
  }
  const primary = buildSearchQuery(mode, question.trim());
  if (mode !== 'research' && mode !== 'compare') {
    return [primary];
  }

  const candidates = [primary];
  const range = question.match(/\bfrom\s+(.+?)\s+to\s+(.+?)(?:[?.!,;]|$)/i);
  if (range) {
    const beforeRange = question.slice(0, range.index ?? 0).trim();
    const topic = beforeRange
      .replace(/^(?:research|investigate|trace|explain|compare|analy[sz]e)\s+/i, '')
      .replace(/^(?:the\s+)?(?:development|history|relationship)\s+(?:of|between)\s+/i, '')
      .trim();
    for (const period of [range[1], range[2]]) {
      candidates.push([topic, period].filter(Boolean).join(' '));
    }
  } else {
    const comparison = question.match(/\bbetween\s+(.+?)\s+and\s+(.+?)(?:[?.!,;]|$)/i);
    if (comparison) {
      candidates.push(comparison[1], comparison[2]);
    } else {
      const subjects = question
        .replace(/^\s*(?:compare|contrast)\s+/i, '')
        .split(/\s+(?:and|with|versus|vs\.?|compared\s+with|compared\s+to)\s+/i);
      if (subjects.length === 2) candidates.push(...subjects);
    }
  }

  const unique = new Map<string, string>();
  for (const candidate of candidates) {
    if (candidate.trim().split(/\s+/).length < 2) continue;
    const query = buildSearchQuery(mode, candidate);
    if (query.trim()) unique.set(query.toLowerCase(), query);
  }
  return [...unique.values()];
}

function buildSearchQuery(mode: EdenMode, question: string): string {
  const trimmed = question.replace(/\s+/g, ' ').trim().slice(0, mode === 'research' ? 220 : 240);
  if (mode !== 'research') return trimmed;
  if (/\b(history|historical|ancient|archaeology)\b/i.test(trimmed) &&
      !/\bprimary sources?\b/i.test(trimmed)) {
    return `${trimmed} primary sources`;
  }
  if (/\b(scholar(?:ly)?|academic|commentar(?:y|ies)|study|studies|interpretation)\b/i.test(trimmed) &&
      !/\bacademic research\b/i.test(trimmed)) {
    return `${trimmed} academic research`;
  }
  return trimmed;
}

function parseResults(payload: unknown): RetrievedSource[] {
  if (!payload || typeof payload !== 'object' || Array.isArray(payload)) return [];
  const results = (payload as Record<string, unknown>).results;
  if (!Array.isArray(results)) return [];
  const sources: RetrievedSource[] = [];
  for (const result of results) {
    if (!result || typeof result !== 'object' || Array.isArray(result)) continue;
    const item = result as Record<string, unknown>;
    if (typeof item.title !== 'string' || typeof item.url !== 'string' ||
        typeof item.content !== 'string') continue;
    let url: URL;
    try {
      url = new URL(item.url);
    } catch {
      continue;
    }
    if (url.protocol !== 'https:' || !url.hostname || url.username || url.password ||
        url.toString().length > 2048) continue;
    const title = item.title.trim().slice(0, 300);
    const excerpt = item.content.trim().slice(0, 5000);
    if (!title || !excerpt) continue;
    const index = sources.length + 1;
    const category = inferSourceCategory(url.hostname, title, excerpt);
    sources.push({
      id: `S${index}`,
      title,
      url: url.toString(),
      publisher: url.hostname,
      sourceFormat: 'search_snippet',
      sourceCategory: category,
      ...(typeof item.author === 'string' && item.author.trim()
        ? { author: item.author.trim().slice(0, 200) }
        : {}),
      ...(typeof item.published_date === 'string'
        ? { publishedAt: item.published_date.slice(0, 80) }
        : {}),
      excerpt,
    });
    if (sources.length === MAX_RESULTS_PER_TAVILY_REQUEST) break;
  }
  return sources;
}
