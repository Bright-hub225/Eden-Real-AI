import { describe, expect, it } from 'vitest';
import {
  buildEvidenceLedger,
  buildCorrectionMessages,
  buildReviewMessages,
  findAskFormatViolations,
  findResearchEvidenceIntegrityViolations,
  findResearchFormatViolations,
  findStudyFormatViolations,
  parseAnswerReview,
  type EvidenceRecord,
} from './answer_review.js';
import { createWorkflowPlan } from './orchestration.js';
import { parseEdenRequest } from './request.js';

const externalEvidence: EvidenceRecord[] = [{
  id: 'S1',
  kind: 'retrieved_source',
  label: 'Archive report',
  content: 'The archive records that the council met in 1642 to discuss the proposed charter.',
  sourceType: 'research',
}];

function review(
  claims: unknown[] = [],
  options: Record<string, unknown> = {},
): string {
  return JSON.stringify({
    claims,
    dimensions: [
      { name: 'intent_satisfaction', status: 'met', explanation: 'Addresses the request.' },
      { name: 'completeness', status: 'met', explanation: 'Covers the requested parts.' },
    ],
    deficiencies: [],
    correctiveAction: null,
    retryJustified: false,
    deliverComplete: true,
    ...options,
  });
}

function claim(
  status: string,
  sourceIds: string[],
  evidenceQuotes: Array<{ sourceId: string; quote: string }>,
  category = 'historical',
) {
  return {
    text: 'The council met in 1642.',
    category,
    sourceIds,
    evidenceQuotes,
    status,
    explanation: 'The cited excerpt is relevant to the claim.',
  };
}

describe('answer claim verification and quality evaluation', () => {
  it('processes review output beyond the former 20-claim ceiling', () => {
    const manyClaims = Array.from({ length: 25 }, (_, index) => ({
      ...claim('unsupported', [], [], 'historical'),
      text: `Unverified material claim ${index + 1}.`,
    }));
    const result = parseAnswerReview(review(manyClaims), externalEvidence);

    expect(result?.claims).toHaveLength(25);
  });

  it('accepts a source-backed claim only when its exact excerpt exists', () => {
    const result = parseAnswerReview(review([
      claim('supported', ['S1'], [{
        sourceId: 'S1',
        quote: 'The archive records that the council met in 1642',
      }]),
    ]), externalEvidence);

    expect(result?.claims[0]).toMatchObject({
      status: 'supported',
      sourceIds: ['S1'],
      verificationStrength: 'exact_excerpt_checked',
    });
    expect(result?.status).toBe('pass');
  });

  it('rejects invented source IDs even when the reviewer labels a claim supported', () => {
    const result = parseAnswerReview(review([
      claim('supported', ['S9'], [{
        sourceId: 'S9',
        quote: 'A fabricated quote that is long enough.',
      }]),
    ]), externalEvidence);

    expect(result?.claims[0]).toMatchObject({
      status: 'unsupported',
      sourceIds: [],
      verificationStrength: 'not_checked',
    });
    expect(result?.status).toBe('needs_improvement');
    expect(result?.retryJustified).toBe(true);
  });

  it('requires source markers in the draft to be associated with reviewed claims', () => {
    const result = parseAnswerReview(
      review(),
      externalEvidence,
      'The council met in 1642 [S1].',
    );

    expect(result).toMatchObject({
      status: 'needs_improvement',
      retryJustified: true,
      deliverComplete: false,
    });
    expect(result?.deficiencies).toContain(
      'One or more material claims were not supported by an exact supplied evidence excerpt.',
    );
  });

  it('rejects a genuine source that does not contain the claimed supporting excerpt', () => {
    const result = parseAnswerReview(review([
      claim('supported', ['S1'], [{
        sourceId: 'S1',
        quote: 'The council unanimously approved the charter in 1642.',
      }]),
    ]), externalEvidence);

    expect(result?.claims[0]).toMatchObject({
      status: 'unsupported',
      verificationStrength: 'not_checked',
    });
  });

  it('does not treat an exact topical excerpt as support for a different claim', () => {
    const result = parseAnswerReview(review([
      claim('unsupported', ['S1'], [{
        sourceId: 'S1',
        quote: 'The archive records that the council met in 1642',
      }]),
    ]), externalEvidence);

    expect(result?.claims[0]).toMatchObject({
      status: 'unsupported',
      verificationStrength: 'exact_excerpt_checked',
    });
    expect(result?.status).toBe('needs_improvement');
  });

  it('associates different claims with their own genuine evidence records', () => {
    const evidence = [
      ...externalEvidence,
      {
        id: 'S2',
        kind: 'retrieved_source' as const,
        label: 'Second report',
        content: 'The register lists the archive opening date as 1680.',
        sourceType: 'research',
      },
    ];
    const result = parseAnswerReview(review([
      claim('supported', ['S1'], [{
        sourceId: 'S1',
        quote: 'The archive records that the council met in 1642',
      }]),
      {
        ...claim('unsupported', ['S2'], [{
          sourceId: 'S2',
          quote: 'The register lists the archive opening date as 1680.',
        }]),
        text: 'The archive was founded in 1642.',
      },
    ]), evidence);

    expect(result?.claims.map((item) => item.status)).toEqual([
      'supported',
      'unsupported',
    ]);
    expect(result?.claims.map((item) => item.sourceIds)).toEqual([
      ['S1'],
      ['S2'],
    ]);
  });

  it('preserves partial and conflicting assessments only when exact evidence is present', () => {
    const conflictEvidence = [
      ...externalEvidence,
      {
        ...externalEvidence[0]!,
        id: 'S2',
        content: 'The council did not meet in 1642, according to the surviving attendance register.',
      },
    ];
    const result = parseAnswerReview(review([
      claim('partially_supported', ['S1'], [{
        sourceId: 'S1',
        quote: 'The archive records that the council met in 1642',
      }]),
      claim('contradicted', ['S2'], [{
        sourceId: 'S2',
        quote: 'The council did not meet in 1642',
      }]),
    ], {
      deliverComplete: false,
      deficiencies: ['The supplied records conflict.'],
    }), conflictEvidence);

    expect(result?.claims.map((item) => item.status)).toEqual([
      'partially_supported',
      'contradicted',
    ]);
    expect(result?.status).toBe('needs_improvement');
  });

  it('distinguishes supplied Bible quotations from interpretations and historical claims', () => {
    const request = parseEdenRequest({
      mode: 'study',
      question: 'Explain John 3:16 and its historical interpretation.',
      context: [{
        sourceType: 'scripture',
        label: 'John 3:16',
        content: 'For God so loved the world, that he gave his only begotten Son.',
      }],
    });
    const evidence = buildEvidenceLedger(request, []);
    const result = parseAnswerReview(review([
      claim('supported', ['C1'], [{
        sourceId: 'C1',
        quote: 'For God so loved the world, that he gave his only begotten Son.',
      }], 'direct_quote'),
      {
        ...claim('not_independently_verifiable', [], [], 'theological_inference'),
        text: 'This passage is interpreted in several theological traditions.',
      },
      {
        ...claim('not_independently_verifiable', [], [], 'historical'),
        text: 'The phrase was used in a specific second-century liturgy.',
      },
    ]), evidence);

    expect(result?.claims.map((item) => item.status)).toEqual([
      'supported',
      'not_independently_verifiable',
      'not_independently_verifiable',
    ]);
    expect(result?.status).toBe('pass_with_limitations');
  });

  it('preserves context and external-source provenance in the evidence ledger', () => {
    const request = parseEdenRequest({
      mode: 'research',
      question: 'Compare the supplied Scripture with the archive report.',
      context: [{
        sourceType: 'scripture',
        label: 'John 3:16',
        content: 'For God so loved the world.',
        translation: 'KJV',
        source: 'local Bible database',
        subject: 'Scripture passage',
        retrievalMethod: 'local lookup',
        retrievalClassification: 'verified',
      }],
    });
    const evidence = buildEvidenceLedger(request, [{
      id: 'S1',
      title: 'Archive report',
      url: 'https://archive.example.org/report',
      publisher: 'Archive publisher',
      author: 'A. Researcher',
      publishedAt: '2026-01-02',
      excerpt: 'The archive report records the event.',
      sourceFormat: 'search_snippet',
      documentId: 'archive-report-1',
      section: 'overview',
      pageStart: 2,
      pageEnd: 3,
      retrievalCheckpoint: 'search:1',
      sourceCategory: 'institutional',
    }]);

    expect(evidence[0]).toMatchObject({
      kind: 'request_context',
      displayLabel: 'John 3:16',
      reference: 'John 3:16',
      sourceType: 'scripture',
      source: 'local Bible database',
      translation: 'KJV',
      subject: 'Scripture passage',
      retrievalMethod: 'local lookup',
      retrievalClassification: 'verified',
    });
    expect(evidence[1]).toMatchObject({
      kind: 'retrieved_source',
      displayLabel: 'Archive report',
      reference: 'https://archive.example.org/report',
      sourceType: 'research',
      title: 'Archive report',
      url: 'https://archive.example.org/report',
      publisher: 'Archive publisher',
      author: 'A. Researcher',
      publishedAt: '2026-01-02',
      sourceFormat: 'search_snippet',
      documentId: 'archive-report-1',
      section: 'overview',
      pageStart: 2,
      pageEnd: 3,
      retrievalCheckpoint: 'search:1',
      sourceCategory: 'institutional',
    });
  });

  it('requires a correction action and explicit completeness dimensions before retrying', () => {
    const invalid = parseAnswerReview(JSON.stringify({
      claims: [],
      dimensions: [{ name: 'relevance', status: 'met', explanation: 'Relevant.' }],
      deficiencies: [],
      retryJustified: true,
      deliverComplete: true,
    }), externalEvidence);

    const needsCorrection = parseAnswerReview(review([], {
      dimensions: [
        { name: 'intent_satisfaction', status: 'missed', explanation: 'The comparison is incomplete.' },
        { name: 'completeness', status: 'missed', explanation: 'One requested subject is absent.' },
      ],
      deficiencies: ['The second subject was not discussed.'],
      correctiveAction: 'Add a balanced discussion of the second subject.',
      retryJustified: true,
      deliverComplete: false,
    }), externalEvidence);

    expect(invalid).toBeUndefined();
    expect(needsCorrection).toMatchObject({
      status: 'needs_improvement',
      retryJustified: true,
      correctiveAction: 'Add a balanced discussion of the second subject.',
    });
  });

  it('makes review criteria sensitive to the request and selected workflow', () => {
    const request = parseEdenRequest({
      mode: 'research',
      question: 'What does Strong’s G26 mean in its New Testament contexts?',
    });
    const plan = createWorkflowPlan(request);
    const messages = buildReviewMessages(request, plan, 'A concise draft.', []);

    expect(plan.requiresLexicalEvidence).toBe(true);
    expect(plan.completionCriteria).toContain('answer_the_research_question_and_scope');
    expect(messages[0]?.content).toContain('Concise answers may fully satisfy simple requests');
    expect(messages[0]?.content).toContain('Mode completion criteria: answer_the_research_question_and_scope');
    expect(messages[1]?.content).toContain('"question":"What does Strong’s G26 mean in its New Testament contexts?"');
  });

  it('reviews and corrects Ask answers against requested format without adding templates', () => {
    const request = parseEdenRequest({
      mode: 'ask',
      question: 'In one sentence, tell me how to receive Jesus.',
    });
    const plan = createWorkflowPlan(request);
    const reviewMessages = buildReviewMessages(
      request,
      plan,
      'A longer draft with headings.',
      [],
    );
    const correctionMessages = buildCorrectionMessages(
      request,
      'A longer draft with headings.',
      {
        available: true,
        status: 'needs_improvement',
        claims: [],
        dimensions: [],
        deficiencies: ['It did not follow the requested one-sentence format.'],
        correctiveAction: 'Answer in one sentence without headings.',
        retryJustified: true,
        deliverComplete: false,
      },
      [],
    );

    expect(reviewMessages[0]?.content).toContain(
      'Treat a clear constraint as a requirement, not a preference',
    );
    expect(reviewMessages[0]?.content).toContain(
      'set retryJustified and deliverComplete to false',
    );
    expect(reviewMessages[0]?.content).toContain(
      'Judge whether the chosen presentation is natural and proportionate to the request',
    );
    expect(correctionMessages[0]?.content).toContain(
      'preserve the user’s requested length and format',
    );
    expect(correctionMessages[0]?.content).toContain(
      'Add a descriptive heading, list, or Scripture reference only when requested',
    );
    expect(reviewMessages[1]?.content).toContain(
      '"externalEvidence":{"lookupStatus":"not_requested","suppliedSourceCount":0}',
    );

    const studyRequest = parseEdenRequest({
      mode: 'study',
      question: 'Study John 3:16.',
    });
    const studyMessages = buildReviewMessages(
      studyRequest,
      createWorkflowPlan(studyRequest),
      'A study draft.',
      [],
    );
    expect(studyMessages[0]?.content).not.toContain('For Ask,');
    expect(studyMessages[1]?.content).not.toContain('externalEvidence');
  });

  it('reviews Study original-language and historical accuracy guidance', () => {
    const request = parseEdenRequest({
      mode: 'study',
      question:
        'Explain G26 and its archaeological and theological context in John 21.',
      depth: 'deep',
    });
    const plan = createWorkflowPlan(request);
    const messages = buildReviewMessages(
      request,
      plan,
      'A draft containing unsupported lexical and archaeological claims.',
      [],
    );
    expect(messages[0]?.content).toContain(
      'verify original-script forms',
    );
    expect(messages[0]?.content).toContain(
      'invented borders',
    );
    expect(messages[0]?.content).toContain(
      'significant positions',
    );
  });

  it('reviews Study depth and theological reasoning without requiring a fixed template', () => {
    const request = parseEdenRequest({
      mode: 'study',
      question: 'Study John 3:16 in context.',
      depth: 'deep',
    });
    const plan = {
      ...createWorkflowPlan(request),
      objective: 'Explain the passage in context',
      subject: 'John 3:16',
      subQuestions: ['How does the surrounding conversation shape the verse?'],
      source: 'model' as const,
    };
    const reviewMessages = buildReviewMessages(
      request,
      plan,
      'A study draft.',
      [],
    );
    const correctionMessages = buildCorrectionMessages(
      request,
      'A study draft.',
      {
        available: true,
        status: 'needs_improvement',
        claims: [],
        dimensions: [],
        deficiencies: ['The explanation does not discuss the verse in context.'],
        correctiveAction: 'Explain how the surrounding passage shapes the verse.',
        retryJustified: true,
        deliverComplete: false,
      },
      [],
    );

    expect(plan.completionCriteria).toContain(
      'interpret_relevant_biblical_context',
    );
    expect(reviewMessages[0]?.content).toContain(
      'evaluate depth and theological precision, not length or headings',
    );
    expect(reviewMessages[0]?.content).toContain(
      'do not require narration of a failed or empty local lookup',
    );
    expect(reviewMessages[0]?.content).toContain(
      'Check significant interpretive or denominational differences',
    );
    expect(reviewMessages[1]?.content).toContain(
      'How does the surrounding conversation shape the verse?',
    );
    expect(correctionMessages[0]?.content).toContain(
      'For Study, correct the specific depth or accuracy gaps',
    );
    expect(correctionMessages[0]?.content).toContain(
      'A failed or empty local lookup does not establish that Scripture is unavailable',
    );
    expect(correctionMessages[0]?.content).not.toContain('For Ask,');
  });

  it('keeps Research review adaptive and accepts focused answers with inline citations', () => {
    const request = parseEdenRequest({
      mode: 'research',
      question: 'Research the history of the early church and its modern influence.',
    });
    request.sourceLookupStatus = 'available';
    request.externalSources = Array.from({ length: 5 }, (_, index) => ({
      id: `S${index + 1}`,
      title: `Historical source ${index + 1}`,
      url: `https://example.org/source-${index + 1}`,
      publisher: `publisher-${index + 1}.org`,
      excerpt: `Evidence excerpt for source ${index + 1}.`,
    }));
    const plan = createWorkflowPlan(request);
    const focusedAnswer = 'The supplied evidence supports this focused conclusion [S1][S3].';
    const reviewMessages = buildReviewMessages(
      request,
      plan,
      focusedAnswer,
      buildEvidenceLedger(request, []),
    );
    const correctionMessages = buildCorrectionMessages(
      request,
      focusedAnswer,
      {
        available: true,
        status: 'needs_improvement',
        claims: [],
        dimensions: [],
        deficiencies: [],
        retryJustified: false,
        deliverComplete: true,
      },
      buildEvidenceLedger(request, []),
    );

    expect(reviewMessages[0]?.content).toContain(
      'A focused question may be answered directly and briefly',
    );
    expect(reviewMessages[0]?.content).toContain(
      'do not require a bibliography or a minimum number of sources',
    );
    expect(reviewMessages[0]?.content).not.toContain(
      'require a final References section',
    );
    expect(reviewMessages[1]?.content).toContain(
      '"researchEvidence":{"lookupStatus":"available","suppliedSourceCount":5}',
    );
    expect(correctionMessages[0]?.content).toContain(
      'Do not add a References section unless useful or requested.',
    );
  });

  it('flags Research claims that imply full-text or consensus evidence beyond supplied snippets', () => {
    const request = parseEdenRequest({
      mode: 'research',
      question: 'Investigate the historical relationship between Jerusalem and Rome.',
      externalSources: [{
        id: 'S1',
        title: 'Jerusalem and Rome',
        url: 'https://example.org/rome',
        excerpt: 'A short historical overview.',
        sourceFormat: 'search_snippet',
        sourceCategory: 'unknown',
      }],
    });
    expect(findResearchEvidenceIntegrityViolations(
      request,
      'I read the full article and all scholars agree that the inscription proves the settlement.',
    )).toEqual([
      expect.stringContaining('full-text'),
      expect.stringContaining('scholarly'),
      expect.stringContaining('archaeological'),
    ]);
  });

  it('detects explicit Ask sentence and line limit violations without affecting other modes', () => {
    const oneSentenceAsk = parseEdenRequest({
      mode: 'ask',
      question: 'In one sentence, tell me how to receive Jesus.',
    });
    const oneLineAsk = parseEdenRequest({
      mode: 'ask',
      question: 'Answer in one line: what is gravity?',
    });
    const study = parseEdenRequest({
      mode: 'study',
      question: 'In one sentence, summarize John 3:16.',
    });

    expect(findAskFormatViolations(
      oneSentenceAsk,
      'Trust Jesus as Lord. Confess your faith in him.',
    )).toHaveLength(1);
    expect(findAskFormatViolations(
      oneSentenceAsk,
      'Trust Jesus as Lord and confess your faith in him.',
    )).toEqual([]);
    expect(findAskFormatViolations(
      oneLineAsk,
      'Gravity attracts masses.\nIt shapes planetary orbits.',
    )).toHaveLength(1);
    expect(findAskFormatViolations(
      study,
      'First sentence. Second sentence.',
    )).toEqual([]);
  });

  it('detects rigid Answer, Scripture, and Brief Explanation Ask sections', () => {
    const ask = parseEdenRequest({
      mode: 'ask',
      question: 'What does parousia mean?',
    });

    expect(findAskFormatViolations(
      ask,
      '**Answer:** It means presence or arrival.\n\n**Scripture:**\n- Matthew 24:27\n\n**Brief explanation:** It refers to Christ’s return.',
    )).toEqual([
      expect.stringContaining('rigid Answer / Scripture / Brief Explanation'),
    ]);
  });

  it('detects the reusable Study Summary / Observation / Meaning / Scriptures / Application skeleton', () => {
    const study = parseEdenRequest({
      mode: 'study',
      question: 'Explain the Lion of Judah.',
    });

    expect(findStudyFormatViolations(
      study,
      '**Summary**\nA messianic title.\n\n**Observation**\nIt occurs in Revelation.\n\n**Biblical Meaning**\nIt means royal authority.\n\n**Key Scriptures**\n- Revelation 5:5\n\n**Application**\nWorship Jesus.',
    )).toEqual([
      expect.stringContaining('repeated Summary / Observation / Biblical Meaning'),
    ]);

    expect(findStudyFormatViolations(
      study,
      'Genesis 49:9 presents Judah as a lion in Jacob’s blessing. Revelation 5:5 applies the same royal and victorious image to Jesus, but Revelation 5:6 identifies the conqueror as a slain Lamb.',
    )).toEqual([]);
  });

  it('detects the reusable Research report section pattern', () => {
    const research = parseEdenRequest({
      mode: 'research',
      question: 'What is the biblical significance of the Red Sea?',
    });

    expect(findResearchFormatViolations(
      research,
      '**Research Question**\nWhat is the Red Sea?\n\n**Relevant Scriptures**\nExodus 14\n\n**Findings**\n- It is a place of deliverance.\n\n**Interpretation**\nIt reflects covenant theology.\n\n**Supporting Evidence**\nExodus 15\n\n**Uncertainty / Limitations**\nLocation remains debated.',
    )).toEqual([
      expect.stringContaining('prohibited fixed report headings'),
    ]);

    expect(findResearchFormatViolations(
      research,
      'The Red Sea narrative functions as a pattern of deliverance, judgment, and covenant memory. Its geographical setting remains debated, while the canonical texts consistently present it as YHWH acting to rescue Israel.',
    )).toEqual([]);
  });
});
