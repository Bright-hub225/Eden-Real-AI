import { describe, expect, it, vi } from 'vitest';
import {
  findUnmatchedSourceMarkers,
  mergeSourceLookups,
  planSearchQueries,
  extractDocumentSections,
  retrieveSources,
  shouldRetrieveSources,
} from './source_retrieval.js';

const config = {
  tavilyApiKey: 'server-secret',
  tavilyBaseUrl: 'https://search.example.test',
};

describe('Eden AI external source retrieval', () => {
  it('paginates stable result pages and stops without duplicate evidence', async () => {
    let callCount = 0;
    const fetcher = vi.fn(async (_input: string | URL | Request, init?: RequestInit) => {
      callCount += 1;
      const body = JSON.parse(String(init?.body)) as { offset: number };
      expect(body.offset).toBe(callCount === 1 ? 0 : 20);
      return new Response(JSON.stringify({
        results: callCount === 1
          ? Array.from({ length: 20 }, (_, index) => ({
              title: `Source ${index + 1}`,
              url: `https://example.org/page-source-${index + 1}`,
              content: `Evidence ${index + 1}`,
            }))
          : [],
      }), { status: 200 });
    });

    const lookup = await retrieveSources(
      'ask',
      'What is the latest historical evidence?',
      config,
      fetcher,
      undefined,
      { requiresCurrentInformation: true, queries: ['latest historical evidence'] },
    );

    expect(lookup.sources).toHaveLength(20);
    expect(new Set(lookup.sources.map((source) => source.url)).size).toBe(20);
    expect(lookup.pagination?.pagesChecked).toBe(2);
    expect(lookup.pagination?.exhausted).toBe(true);
  });

  it('retrieves extractable full documents and records pagination checkpoints', async () => {
    const fetcher = vi.fn(async (
      _input: string | URL | Request,
      init?: RequestInit,
    ) => {
      const body = JSON.parse(String(init?.body)) as Record<string, unknown>;
      expect(body.urls).toEqual(['https://example.org/document']);
      return new Response(JSON.stringify({
        results: [{
          url: 'https://example.org/document',
          raw_content: 'A'.repeat(17000),
        }],
        failed_results: [],
      }), { status: 200 });
    });
    const lookup = await extractDocumentSections([{
      id: 'S1',
      title: 'Document',
      url: 'https://example.org/document',
      excerpt: 'Search snippet',
      sourceFormat: 'search_snippet',
    }], config, fetcher);

    expect(lookup.status).toBe('available');
    expect(lookup.sources).toHaveLength(2);
    expect(lookup.sources.map((source) => source.sourceFormat)).toEqual([
      'section',
      'section',
    ]);
    expect(lookup.sources[0]?.section).toBe('section-1');
    expect(lookup.sources[1]?.retrievalCheckpoint).toBe(
      'url:https://example.org/document:section:2',
    );
  });

  it('uses a bounded multi-query search plan only for deep Study investigations', () => {
    const planned = planSearchQueries(
      'study',
      'Investigate the Dead Sea Scrolls and textual criticism.',
      [
        'Dead Sea Scrolls manuscript discoveries',
        'Dead Sea Scrolls textual variants',
        'Masoretic text comparison',
      ],
    );

    expect(planned).toHaveLength(3);
    expect(planned[0]).toContain('Dead Sea Scrolls');
    expect(planSearchQueries(
      'ask',
      'What is history?',
      ['first useful search', 'second useful search'],
    )).toEqual(['first useful search']);
    expect(shouldRetrieveSources(
      'study',
      'Explain the Dead Sea Scrolls manuscript tradition.',
    )).toBe(true);
    expect(shouldRetrieveSources(
      'ask',
      'Explain the Dead Sea Scrolls manuscript tradition.',
    )).toBe(false);
  });

  it('flags source markers that do not map to retrieved results', () => {
    expect(findUnmatchedSourceMarkers(
      'Supported claim [S1], unsupported marker [S2], repeated [S2].',
      [{
        id: 'S1',
        title: 'Source',
        url: 'https://example.org/source',
        excerpt: 'Evidence',
      }],
    )).toEqual(['S2']);
  });

  it('merges exact duplicate excerpts and preserves distinct evidence from the same URL', () => {
    const merged = mergeSourceLookups(
      {
        status: 'available',
        sources: [
          { id: 'S1', title: 'First', url: 'https://example.org/1', excerpt: 'First evidence.' },
          { id: 'S2', title: 'Duplicate', url: 'https://example.org/2', excerpt: 'Existing evidence.' },
        ],
      },
      {
        status: 'available',
        sources: [
          { id: 'S1', title: 'Same URL', url: 'https://example.org/2', excerpt: 'Duplicate evidence.' },
          { id: 'S2', title: 'Follow-up', url: 'https://example.org/3', excerpt: 'Additional evidence.' },
        ],
      },
    );

    expect(merged.status).toBe('available');
    expect(merged.sources.map((source) => source.id)).toEqual([
      'S1',
      'S2',
      'S3',
      'S4',
    ]);
    expect(merged.sources.map((source) => source.url)).toEqual([
      'https://example.org/1',
      'https://example.org/2',
      'https://example.org/2',
      'https://example.org/3',
    ]);
  });

  it('retrieves the provider-supported result page without truncating to an application source count', async () => {
    const fetcher = vi.fn(async (
      _input: string | URL | Request,
      _init?: RequestInit,
    ) => new Response(JSON.stringify({
      results: Array.from({ length: 20 }, (_, index) => ({
        title: `Source ${index + 1}`,
        url: `https://example.org/${index + 1}`,
        content: `Evidence ${index + 1}`,
      })),
    }), { status: 200 }));

    const lookup = await retrieveSources(
      'research',
      'Investigate the historical evidence.',
      config,
      fetcher,
      undefined,
      { queries: ['primary historical evidence for the topic'] },
    );

    expect(lookup.sources).toHaveLength(20);
    expect(JSON.parse(String(fetcher.mock.calls[0]?.[1]?.body))).toMatchObject({
      max_results: 20,
    });
  });

  it('does not impose a cumulative source cap when merging follow-up evidence', () => {
    const primarySources = Array.from({ length: 6 }, (_, index) => ({
      id: `S${index + 1}`,
      title: `Initial source ${index + 1}`,
      url: `https://example.org/initial-${index + 1}`,
      excerpt: `Initial evidence ${index + 1}.`,
    }));
    const merged = mergeSourceLookups(
      { status: 'available', sources: primarySources },
      {
        status: 'available',
        sources: [{
          id: 'S1',
          title: 'Follow-up source',
          url: 'https://example.org/follow-up',
          excerpt: 'Additional evidence from a follow-up query.',
        }],
      },
    );

    expect(merged.sources).toHaveLength(7);
    expect(merged.sources[1]?.title).toBe('Follow-up source');
    expect(merged.sources.map((source) => source.id)).toEqual([
      'S1',
      'S2',
      'S3',
      'S4',
      'S5',
      'S6',
      'S7',
    ]);
  });

  it('marks a missed follow-up as partial without fabricating source failures', () => {
    const merged = mergeSourceLookups(
      {
        status: 'available',
        sources: [{
          id: 'S1',
          title: 'Initial source',
          url: 'https://example.org/1',
          excerpt: 'Initial evidence.',
        }],
      },
      { status: 'no_results', sources: [] },
    );

    expect(merged.status).toBe('partial');
    expect(merged.sources).toHaveLength(1);
  });

  it('searches Research automatically and returns validated HTTPS sources', async () => {
    const fetcher = vi.fn(async (_input: string | URL | Request, init?: RequestInit) => {
      expect(init?.headers).toEqual({ 'content-type': 'application/json' });
      const body = JSON.parse(String(init?.body)) as Record<string, unknown>;
      expect(body.api_key).toBe('server-secret');
      expect(body.search_depth).toBe('advanced');
      expect(body.query).toContain('primary sources');
      return new Response(JSON.stringify({
        results: [
          {
            title: 'Source title',
            url: 'https://archive.example.org/item/1',
            content: 'Relevant retrieved excerpt.',
            published_date: '2024-01-02',
          },
          {
            title: 'Insecure result',
            url: 'http://example.org/not-https',
            content: 'Do not expose.',
          },
          { title: 'Missing content', url: 'https://example.org/2' },
        ],
      }), { status: 200 });
    });

    const result = await retrieveSources(
      'research',
      'Research early church history',
      config,
      fetcher,
    );

    expect(result.status).toBe('available');
    expect(result.sources).toEqual([{
      id: 'S1',
      title: 'Source title',
      url: 'https://archive.example.org/item/1',
      publisher: 'archive.example.org',
      publishedAt: '2024-01-02',
      excerpt: 'Relevant retrieved excerpt.',
      sourceFormat: 'search_snippet',
      sourceCategory: 'institutional',
    }]);
  });

  it('reports absent configuration and failed retrieval instead of inventing sources', async () => {
    await expect(retrieveSources(
      'research',
      'Compare interpretations',
      { tavilyBaseUrl: config.tavilyBaseUrl },
    )).resolves.toMatchObject({ status: 'not_configured', sources: [] });

    await expect(retrieveSources(
      'research',
      'Compare interpretations',
      config,
      async () => { throw new Error('network failure'); },
    )).resolves.toMatchObject({ status: 'failed', sources: [] });
  });

  it('searches distinct periods for a historical research question and deduplicates results', async () => {
    const queries: string[] = [];
    const fetcher = vi.fn(async (_input: string | URL | Request, init?: RequestInit) => {
      const body = JSON.parse(String(init?.body)) as { query: string };
      queries.push(body.query);
      return new Response(JSON.stringify({
        results: [{
          title: body.query,
          url: body.query.includes('modern')
            ? 'https://archive.example.org/modern'
            : 'https://archive.example.org/apostolic',
          content: `Evidence for ${body.query}.`,
        }],
      }), { status: 200 });
    });

    const result = await retrieveSources(
      'research',
      'Trace the development of church leadership from the apostolic period to the modern church',
      config,
      fetcher,
    );

    expect(queries).toHaveLength(3);
    expect(queries.some((query) => query.includes('apostolic period'))).toBe(true);
    expect(queries.some((query) => query.includes('modern church'))).toBe(true);
    expect(result.status).toBe('available');
    expect(result.sources.map((source) => source.id)).toEqual(['S1', 'S2']);
    expect(new Set(result.sources.map((source) => source.url)).size).toBe(2);
  });

  it('balances Research results across planned search queries', async () => {
    const queries: string[] = [];
    const fetcher = vi.fn(async (_input: string | URL | Request, init?: RequestInit) => {
      const query = (JSON.parse(String(init?.body)) as { query: string }).query;
      queries.push(query);
      const queryIndex = queries.length - 1;
      return new Response(JSON.stringify({
        results: Array.from({ length: 6 }, (_, index) => ({
          title: `Query ${queryIndex} source ${index}`,
          url: `https://example.org/query-${queryIndex}-source-${index}`,
          content: `Evidence from query ${queryIndex}, result ${index}.`,
        })),
      }), { status: 200 });
    });

    const result = await retrieveSources(
      'research',
      'Research church history.',
      config,
      fetcher,
      undefined,
      {
        queries: [
          'ancient church primary sources',
          'modern church scholarship',
          'early Christian interpretation',
          'modern church practice',
        ],
      },
    );

    expect(queries).toHaveLength(5);
    expect(result.sources.map((source) => source.title)).toEqual([
      'Query 0 source 0',
      'Query 1 source 0',
      'Query 2 source 0',
      'Query 3 source 0',
      'Query 4 source 0',
      'Query 0 source 1',
    ]);
  });

  it('marks available results as partial when a planned search fails', async () => {
    const fetcher = vi.fn(async (_input: string | URL | Request, init?: RequestInit) => {
      const body = JSON.parse(String(init?.body)) as { query: string };
      if (body.query.includes('modern church')) {
        return new Response('Unavailable', { status: 503 });
      }
      return new Response(JSON.stringify({
        results: [{
          title: 'Retrieved source',
          url: 'https://archive.example.org/source',
          content: 'Retrieved evidence.',
        }],
      }), { status: 200 });
    });

    const result = await retrieveSources(
      'research',
      'Trace the development of church leadership from the apostolic period to the modern church',
      config,
      fetcher,
    );

    expect(result.status).toBe('partial');
    expect(result.sources).toHaveLength(1);
  });

  it('automatically searches non-Research modes only for evidence-sensitive questions', () => {
    expect(shouldRetrieveSources('research', 'What is a simple definition?')).toBe(true);
    expect(shouldRetrieveSources('ask', 'What is the latest inflation rate?')).toBe(true);
    expect(shouldRetrieveSources('ask', 'Explain a changing scientific topic.', true)).toBe(true);
    expect(shouldRetrieveSources('ask', 'What do historians say about Jesus?')).toBe(true);
    expect(shouldRetrieveSources('ask', 'What is the academic consensus?')).toBe(true);
    expect(shouldRetrieveSources('ask', 'Analyze scholarly views on this passage.')).toBe(true);
    expect(shouldRetrieveSources('ask', 'Discuss scholarly disagreements about this passage.')).toBe(true);
    expect(shouldRetrieveSources('ask', 'How do scholars differ on this claim?')).toBe(true);
    expect(shouldRetrieveSources('ask', 'How do scholars disagree about justification?')).toBe(true);
    expect(shouldRetrieveSources('ask', 'Scholarly disagreement over authorship remains.')).toBe(true);
    expect(shouldRetrieveSources('ask', 'How do academics differ on this claim?')).toBe(true);
    expect(shouldRetrieveSources('ask', 'What do biblical scholars disagree about?')).toBe(true);
    expect(shouldRetrieveSources('ask', 'Evaluate the scholarly arguments.')).toBe(true);
    expect(shouldRetrieveSources('ask', 'What does historical research say about this claim?')).toBe(true);
    expect(shouldRetrieveSources('ask', 'What are the main interpretations of predestination?')).toBe(true);
    expect(shouldRetrieveSources('ask', 'Who was Abraham?')).toBe(false);
    expect(shouldRetrieveSources('ask', 'What is grace?')).toBe(false);
    expect(shouldRetrieveSources('ask', 'Explain grace.')).toBe(false);
    expect(shouldRetrieveSources('ask', 'What does the Greek word mean here?')).toBe(true);
    expect(shouldRetrieveSources('ask', "Compare different interpretations of Daniel's prophecy.")).toBe(true);
    expect(shouldRetrieveSources('ask', 'What is love?')).toBe(false);
    expect(shouldRetrieveSources('ask', 'How are you today?')).toBe(false);
    expect(shouldRetrieveSources('study', 'Explain John 3:16')).toBe(false);
  });

  it('does not force external research for writing-only requests in Research mode', async () => {
    expect(shouldRetrieveSources(
      'research',
      'Write a Facebook post about my new bakery.',
    )).toBe(false);
    expect(shouldRetrieveSources(
      'research',
      'Improve my English in this paragraph.',
    )).toBe(false);
    expect(shouldRetrieveSources(
      'research',
      'Write a documentary about the history of the early church.',
    )).toBe(true);

    await expect(retrieveSources(
      'research',
      'Write a Facebook post about my new bakery.',
      { tavilyBaseUrl: config.tavilyBaseUrl },
    )).resolves.toMatchObject({ status: 'not_requested', sources: [] });
  });

  it('executes all distinct planned queries across provider-supported search requests', async () => {
    const queries: string[] = [];
    const fetcher = vi.fn(async (_input: string | URL | Request, init?: RequestInit) => {
      queries.push((JSON.parse(String(init?.body)) as { query: string }).query);
      return new Response(JSON.stringify({ results: [] }), { status: 200 });
    });

    await retrieveSources(
      'research',
      'Investigate the subject.',
      config,
      fetcher,
      undefined,
      {
        queries: Array.from({ length: 8 }, (_, index) =>
          `distinct evidence dimension ${index + 1} for the subject`),
      },
    );

    expect(queries).toHaveLength(9);
    expect(queries[0]).toContain('Investigate the subject.');
    expect(queries).toContain('distinct evidence dimension 8 for the subject');
  });
});
