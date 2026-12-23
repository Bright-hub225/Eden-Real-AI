import assert from 'node:assert/strict';
import test from 'node:test';

import {
  buildEvidenceLedger,
  buildReviewMessages,
  buildCorrectionMessages,
  parseAnswerReview,
} from '../dist/answer_review.js';
import {
  createAuthoritativeConversationState,
  createWorkflowPlan,
  planTaskUnderstanding,
} from '../dist/orchestration.js';
import { buildProviderMessages, parseEdenRequest } from '../dist/request.js';
import {
  buildTheologicalReasoningGuidance,
  createSemanticTaskPlan,
  createTheologicalReasoningPlan,
} from '../dist/semantic_intelligence.js';

const signal = new AbortController().signal;

function request(question, mode = 'ask', options = {}) {
  return parseEdenRequest({
    mode,
    question,
    ...(options.previousMessages
      ? { previousMessages: options.previousMessages }
      : {}),
    ...(options.context ? { context: options.context } : {}),
    ...(options.bibleRetrievalStatus
      ? { bibleRetrievalStatus: options.bibleRetrievalStatus }
      : {}),
  });
}

test('selects passage and genre checks without imposing a fixed hermeneutical checklist', () => {
  const epistle = createTheologicalReasoningPlan(
    request('Interpret Romans 9 in its immediate literary context.'),
  );
  assert.equal(epistle.applicable, true);
  assert.ok(epistle.interpretiveChecks.includes('immediate_literary_context'));
  assert.ok(epistle.interpretiveChecks.includes(
    'identify_genre_before_applying_genre_specific_methods',
  ));
  assert.ok(!epistle.interpretiveChecks.includes(
    'literal_and_figurative_language_in_context',
  ));
  assert.ok(!epistle.interpretiveChecks.includes(
    'original_situation_before_contemporary_application',
  ));

  const vision = createTheologicalReasoningPlan(
    request('How should the symbols in Revelation 13 be read in this apocalyptic vision?'),
    createSemanticTaskPlan(
      request('How should the symbols in Revelation 13 be read in this apocalyptic vision?'),
    ),
  );
  assert.ok(vision.interpretiveChecks.includes(
    'literal_and_figurative_language_in_context',
  ));
  assert.ok(!vision.interpretiveChecks.includes(
    'grammatical_context_using_supplied_records',
  ));
});

test('selects historical, grammatical, canonical, descriptive, and application checks when relevant', () => {
  const historical = createTheologicalReasoningPlan(
    request('Explain the original audience and historical setting of Galatians 3.'),
  );
  assert.ok(historical.interpretiveChecks.includes(
    'historical_setting_author_audience',
  ));

  const grammatical = createTheologicalReasoningPlan(
    request('Explain the Greek wording and grammar in Romans 4:5.'),
  );
  assert.ok(grammatical.interpretiveChecks.includes(
    'grammatical_context_using_supplied_records',
  ));

  const canonical = createTheologicalReasoningPlan(
    request('How does the temple theme develop across Scripture from Genesis to Revelation?'),
  );
  assert.ok(canonical.canonicalThemes.includes('temple_and_presence'));
  assert.ok(canonical.interpretiveChecks.includes(
    'canonical_links_with_relationships_distinguished',
  ));

  const application = createTheologicalReasoningPlan(
    request('What does this narrative describe, and how should Christians apply it today?'),
  );
  assert.ok(application.interpretiveChecks.includes('descriptive_and_prescriptive_use'));
  assert.ok(application.interpretiveChecks.includes(
    'original_situation_before_contemporary_application',
  ));
});

test('classifies doctrinal domains and preserves text-to-application distinctions', () => {
  const trinity = createTheologicalReasoningPlan(request('What does the Trinity mean?'));
  assert.ok(trinity.domains.includes('theology_proper'));
  assert.ok(trinity.distinctions.includes('explicit_text'));
  assert.ok(trinity.distinctions.includes('reasonable_inference'));
  assert.ok(trinity.distinctions.includes('theological_interpretation'));
  assert.ok(trinity.distinctions.includes('doctrinal_conclusion'));
  assert.ok(trinity.distinctions.includes('application'));
  assert.equal(trinity.requiresModelAssistance, false);

  const multipleSubjects = createTheologicalReasoningPlan(
    request('How do Christology, the Holy Spirit, and salvation relate in Christian doctrine?'),
  );
  assert.ok(multipleSubjects.domains.includes('christology'));
  assert.ok(multipleSubjects.domains.includes('pneumatology'));
  assert.ok(multipleSubjects.domains.includes('soteriology'));
  assert.equal(multipleSubjects.questionType, 'mixed');
});

test('recognizes the supported theological subject taxonomy', () => {
  const cases = [
    ['theology_proper', 'What does the Trinity teach about God’s nature?'],
    ['christology', 'What does Christian Christology teach about Jesus?'],
    ['pneumatology', 'What is the work of the Holy Spirit in Christian theology?'],
    ['bibliology', 'What is the biblical canon?'],
    ['anthropology', 'What does the image of God mean for human nature?'],
    ['hamartiology', 'What is the doctrine of original sin?'],
    ['soteriology', 'How does justification by faith relate to salvation?'],
    ['ecclesiology', 'What does the church teach about baptism?'],
    ['eschatology', 'Compare Christian eschatology and the second coming.'],
    ['angelology', 'What does Christian angelology say about angels?'],
    ['covenant_theology', 'Explain covenant theology in the Bible.'],
    ['biblical_theology', 'What is biblical theology?'],
    ['systematic_theology', 'What is systematic theology?'],
    ['sacramental_theology', 'Explain sacramental theology.'],
    ['law_grace_faith_works', 'How do law, grace, faith, and works relate in Christian theology?'],
    ['kingdom_of_god', 'Trace the kingdom of God through Scripture.'],
  ];
  for (const [domain, question] of cases) {
    assert.ok(
      createTheologicalReasoningPlan(request(question, 'study')).domains.includes(domain),
      `${domain} was not detected`,
    );
  }
});

test('recognizes the major canonical themes without equating every shared image', () => {
  const cases = [
    ['creation_and_new_creation', 'Trace creation and new creation across Scripture.'],
    ['covenant', 'Trace the covenant theme across Scripture.'],
    ['kingdom', 'Trace the kingdom of God across Scripture.'],
    ['temple_and_presence', 'Trace temple and divine presence across Scripture.'],
    ['sacrifice_and_atonement', 'Trace sacrifice and atonement across Scripture.'],
    ['priesthood', 'Trace priesthood across Scripture.'],
    ['exile_and_restoration', 'Trace exile and restoration across Scripture.'],
    ['promise_and_fulfillment', 'Trace promise and fulfillment across Scripture.'],
    ['messiah', 'Trace the Messiah theme across Scripture.'],
    ['resurrection', 'Trace resurrection across Scripture.'],
    ['holy_spirit', 'Trace the Holy Spirit theme across Scripture.'],
    ['people_of_god', 'Trace the people of God theme across Scripture.'],
    ['judgment_and_salvation', 'Trace judgment and salvation across Scripture.'],
  ];
  for (const [theme, question] of cases) {
    assert.ok(
      createTheologicalReasoningPlan(request(question, 'study')).canonicalThemes.includes(theme),
      `${theme} was not detected`,
    );
  }
});

test('recognizes named competing positions, including three eschatological views', () => {
  const twoViews = createTheologicalReasoningPlan(
    request('Compare Calvinism and Arminianism on salvation.'),
  );
  assert.equal(twoViews.comparisonRequested, true);
  assert.equal(twoViews.requiresModelAssistance, true);
  assert.equal(twoViews.namedPositions.length, 2);

  const eschatology = createTheologicalReasoningPlan(
    request('Compare amillennialism, premillennialism, and postmillennialism.'),
    undefined,
  );
  assert.equal(eschatology.namedPositions.length, 3);
  assert.ok(eschatology.domains.includes('eschatology'));
});

test('honors a requested tradition without treating it as universal consensus', () => {
  const plan = createTheologicalReasoningPlan(
    request('Explain salvation from a Catholic perspective.'),
  );
  assert.equal(plan.requestedPerspective, 'Catholic');
  assert.equal(
    createTheologicalReasoningPlan(
      request('According to Catholic teaching, how is salvation understood?'),
    ).requestedPerspective,
    'Catholic',
  );
  const guidance = buildTheologicalReasoningGuidance(plan);
  assert.match(guidance, /Requested perspective: Catholic/);
  assert.match(guidance, /universal consensus/);
});

test('flags argument evaluation, proof-texting, circular reasoning, and unresolved conflict', () => {
  for (const question of [
    'Does this proof-text establish the doctrine?',
    'Is this a circular argument about salvation?',
    'Is this Bible passage being used out of context?',
    'Do Romans 4 and James 2 contradict each other?',
  ]) {
    const plan = createTheologicalReasoningPlan(request(question));
    assert.equal(plan.argumentEvaluationRequired, true, question);
    assert.ok(plan.interpretiveChecks.includes(
      'evaluate_claims_and_counterarguments_from_context',
    ));
  }
});

test('theological planning respects follow-ups, corrections, and topic changes', () => {
  const prior = request('Explain Paul’s argument about justification in Romans 4.');
  prior.conversationState = createAuthoritativeConversationState(prior);
  const followUp = request(
    'How does that relate to faith and works?',
    'study',
    { previousMessages: [{ role: 'user', content: prior.question }] },
  );
  followUp.conversationState = prior.conversationState;
  const followUpPlan = createTheologicalReasoningPlan(
    followUp,
    createSemanticTaskPlan(
      followUp,
      undefined,
      followUp.conversationState,
    ),
  );
  assert.equal(followUpPlan.applicable, true);
  assert.ok(followUpPlan.domains.includes('soteriology'));
  assert.equal(followUpPlan.evidence.bibleRetrievalStatus, 'not_reported');

  const corrected = request('I meant Romans 8:1, not Romans 8:2.');
  const correctedSemantic = createSemanticTaskPlan(corrected);
  assert.deepEqual(correctedSemantic.passageTargets, ['Romans 8:1']);
  assert.equal(
    createTheologicalReasoningPlan(corrected, correctedSemantic).evidence.scriptureTextCount,
    0,
  );

  const unrelated = request(
    'What is quantum entanglement?',
    'ask',
    { previousMessages: [{ role: 'user', content: prior.question }] },
  );
  assert.equal(createTheologicalReasoningPlan(unrelated).applicable, false);
});

test('reports only evidence actually supplied and preserves retrieval limitations', () => {
  const missing = request(
    'What does John 3:16 say?',
    'study',
    { bibleRetrievalStatus: 'unavailable' },
  );
  missing.sourceLookupStatus = 'not_configured';
  const missingPlan = createTheologicalReasoningPlan(missing);
  assert.equal(missingPlan.evidence.scriptureTextCount, 0);
  assert.equal(missingPlan.evidence.bibleRetrievalStatus, 'unavailable');
  assert.equal(missingPlan.evidence.sourceLookupStatus, 'not_configured');
  assert.match(
    buildTheologicalReasoningGuidance(missingPlan),
    /Scripture text supplied=0/,
  );
  assert.match(
    buildTheologicalReasoningGuidance(missingPlan),
    /historical attributions/,
  );

  const supplied = request('Explain John 3:16.', 'study', {
    context: [
      {
        sourceType: 'scripture',
        label: 'John 3:16',
        content: 'For God so loved the world.',
        verified: true,
      },
      {
        sourceType: 'scripture',
        label: 'John 3:17',
        content: 'For God sent not his Son into the world to condemn the world.',
        verified: false,
      },
    ],
  });
  const suppliedPlan = createTheologicalReasoningPlan(supplied);
  assert.equal(suppliedPlan.evidence.scriptureTextCount, 2);
  assert.equal(suppliedPlan.evidence.verifiedScriptureTextCount, 1);
  assert.doesNotMatch(
    buildTheologicalReasoningGuidance(suppliedPlan),
    /both supplied passages are verified/,
  );
});

test('review payload checks theology without becoming a second answer author', () => {
  const current = request(
    'Compare Calvinism and Arminianism and assess the strongest counterarguments.',
    'research',
  );
  current.externalSources = [
    {
      id: 'S1',
      title: 'Study excerpt',
      url: 'https://example.test/theology',
      excerpt: 'An excerpt about the competing interpretations.',
      sourceFormat: 'search_snippet',
    },
  ];
  current.sourceLookupStatus = 'available';
  current.authoritativeInterpretation = {
    primaryIntent: 'comparison',
    secondaryIntents: ['comparison'],
    subject: 'Salvation',
    resolvedEntities: [],
    knowledgeDomains: ['theological'],
    taskCategory: 'theology',
    explicitConstraints: [],
    responseFormat: 'comparison',
    requestedDepth: 'deep',
    passageTargets: [],
    followUpStatus: 'none',
    requiredEvidence: ['comparative_evidence'],
    ambiguities: [],
    confidence: 0.9,
    clarificationRequired: false,
    source: 'backend_authoritative',
    theologicalReasoning: createTheologicalReasoningPlan(current),
  };
  const plan = createWorkflowPlan(current);
  const evidence = buildEvidenceLedger(current, current.externalSources);
  const messages = buildReviewMessages(current, plan, 'A draft answer.', evidence);
  const payload = JSON.parse(messages[1].content);
  assert.equal(payload.theologicalReasoning.comparisonRequested, true);
  assert.equal(payload.theologicalReasoning.evidence.externalSourceCount, 1);
  assert.match(messages[0].content, /counterarguments/);
  assert.match(messages[0].content, /Recommend a correction only for a material defect/);
  assert.match(messages[0].content, /Do not write the user-facing answer/);

  const generation = buildProviderMessages(current)[0].content;
  assert.match(generation, /Theological reasoning plan/);
  assert.match(generation, /search excerpts as snippet evidence/i);
  assert.match(generation, /Do not expose private chain-of-thought/);
});

test('review catches mismatched quotations and preserves conflicting evidence records', () => {
  const current = request('What does John 3:16 teach?', 'study', {
    context: [
      {
        sourceType: 'scripture',
        label: 'John 3:16 — supplied reading A',
        content: 'The passage is read as emphasizing divine love.',
      },
      {
        sourceType: 'scripture',
        label: 'John 3:16 — supplied reading B',
        content: 'The passage is read as emphasizing belief and eternal life.',
      },
    ],
  });
  const ledger = buildEvidenceLedger(current, []);
  assert.equal(ledger.length, 2);

  const result = parseAnswerReview(JSON.stringify({
    claims: [{
      text: 'This quotation is directly stated.',
      category: 'direct_quote',
      sourceIds: ['C9'],
      evidenceQuotes: [{
        sourceId: 'C9',
        quote: 'An exact quotation absent from the supplied evidence.',
      }],
      status: 'supported',
      explanation: 'The source supports this quotation.',
    }],
    dimensions: [
      {
        name: 'intent_satisfaction',
        status: 'met',
        explanation: 'The question was answered.',
      },
      {
        name: 'text_inference_distinction',
        status: 'missed',
        explanation: 'A paraphrase was presented as a quote.',
      },
    ],
    deficiencies: ['The quotation does not match supplied text.'],
    retryJustified: true,
    deliverComplete: false,
  }), ledger, 'A fabricated quotation.');
  assert.equal(result?.claims[0]?.status, 'unsupported');
  assert.equal(result?.dimensions[1]?.name, 'text_inference_distinction');
});

test('ASK, STUDY, RESEARCH, and COMPARE retain distinct theological guidance', () => {
  const question = 'How should Romans 9 be interpreted?';
  const ask = createTheologicalReasoningPlan(request(question, 'ask'));
  const study = createTheologicalReasoningPlan(request(question, 'study'));
  const research = createTheologicalReasoningPlan(request(question, 'research'));
  const compare = createTheologicalReasoningPlan(request(question, 'compare'));

  assert.match(ask.modeGuidance.join(' '), /conversationally/);
  assert.match(study.modeGuidance.join(' '), /textual and theological context/);
  assert.match(research.modeGuidance.join(' '), /significant positions/);
  assert.match(compare.modeGuidance.join(' '), /Compare each requested position/);
  assert.notDeepEqual(ask.modeGuidance, study.modeGuidance);
  assert.notDeepEqual(study.modeGuidance, research.modeGuidance);

  assert.equal(createWorkflowPlan(request(question, 'ask')).retrievalStrategy, 'direct');
  assert.equal(createWorkflowPlan(request(question, 'study')).retrievalStrategy, 'contextual');
  assert.equal(createWorkflowPlan(request(question, 'research')).retrievalStrategy, 'evidence_gathering');
  assert.equal(createWorkflowPlan(request(question, 'compare')).retrievalStrategy, 'evidence_gathering');
});

test('simple theological ASK stays deterministic; explicit multi-position comparison reuses one planner call', async () => {
  let calls = 0;
  const provider = async () => {
    calls += 1;
    return (async function* () {
      yield {
        type: 'token',
        text: JSON.stringify({
          taskCategory: 'theology',
          objective: 'Compare the named theological positions.',
          subject: 'Salvation',
          deliverable: 'comparison',
          audience: 'general',
          style: 'neutral',
          requiredEvidence: ['bible_context', 'comparative_evidence'],
          requiresCurrentInformation: false,
          subQuestions: ['Summarize each position.', 'Evaluate the textual arguments.'],
          searchQueries: [],
          complexity: 3,
          confidence: 0.9,
        }),
      };
    })();
  };
  const providerConfig = {
    apiKey: 'test',
    model: 'test',
    baseUrl: 'https://example.test',
  };

  const simple = request('What does the Trinity mean?');
  const simplePlan = createWorkflowPlan(simple);
  assert.equal(simplePlan.requiresTaskPlanning, false);
  const skipped = await planTaskUnderstanding(
    simple,
    simplePlan,
    provider,
    providerConfig,
    signal,
  );
  assert.equal(skipped.status, 'skipped');
  assert.equal(calls, 0);

  const comparison = request('Compare Calvinism and Arminianism on salvation.');
  const comparisonPlan = createWorkflowPlan(comparison);
  assert.equal(comparisonPlan.requiresTaskPlanning, true);
  const planned = await planTaskUnderstanding(
    comparison,
    comparisonPlan,
    provider,
    providerConfig,
    signal,
    true,
  );
  assert.equal(planned.status, 'planned');
  assert.equal(calls, 1);
});

test('original-language evidence is serialized and bounded by lexical safeguards', () => {
  const current = request('Study the Greek word in John 21:15.', 'study', {
    context: [
      {
        sourceType: 'research',
        label: 'G25',
        content: 'Strong dictionary definition: to love.',
        originalLanguageEvidence: {
          surfaceForm: 'ἀγαπάω',
          originalScript: 'Greek',
          transliteration: 'agapaō',
          lemma: 'ἀγαπάω',
          strongIdentifier: 'G25',
          language: 'Greek',
          strongDefinition: 'to love',
          englishAlignmentGloss: 'love',
          book: 'John',
          chapter: 21,
          verse: 15,
          immediateContext: 'Simon, son of Jonah, do you love me?',
          completeness: 'partial',
          lookupStatus: 'resolved',
          sourceRecordIds: ['STRONGS_WORD:G25'],
        },
      },
    ],
  });

  const generation = buildProviderMessages(current)[0].content;
  assert.match(generation, /originalLanguageEvidence/);
  assert.match(generation, /surface form is not a lemma/i);
  assert.match(generation, /Do not decode or invent morphology/i);
  assert.match(generation, /Do not identify Aramaic/i);
  assert.match(generation, /lemma=ἀγαπάω/);
  assert.match(generation, /strongIdentifier=G25/);
  assert.match(generation, /lookupStatus=resolved/);
  assert.match(generation, /English alignment gloss|englishAlignmentGloss/i);

  const ledger = buildEvidenceLedger(current, []);
  assert.equal(ledger[0].originalLanguageEvidence?.strongIdentifier, 'G25');
  assert.equal(ledger[0].originalLanguageEvidence?.lookupStatus, 'resolved');

  const review = buildReviewMessages(
    current,
    createWorkflowPlan(current),
    'A draft about G25.',
    ledger,
  );
  assert.match(review[0].content, /surfaceForm, lemma, transliteration/i);
  assert.match(review[1].content, /"originalLanguageEvidence"/);

  const correction = buildCorrectionMessages(
    current,
    'A draft with unsupported morphology.',
    {
      available: true,
      status: 'needs_improvement',
      claims: [],
      dimensions: [],
      deficiencies: ['Decoded a stored morphology code.'],
      correctiveAction: 'Preserve the code as undecoded.',
      retryJustified: true,
      deliverComplete: false,
    },
    ledger,
  );
  assert.match(correction[1].content, /"originalLanguageEvidence"/);
  assert.match(correction[0].content, /Do not decode morphology/i);
});

