import { describe, expect, it } from 'vitest';
import {
  buildProviderMessages,
  EDEN_MODE_CONTRACTS,
  EDEN_RESEARCH_CONTRACTS,
  parseEdenRequest,
} from './request.js';
import type { TaskUnderstanding } from './orchestration.js';

describe('Eden request contract', () => {
  it('accepts versioned evidence and removes malformed evidence envelopes', () => {
    const valid = parseEdenRequest({
      mode: 'ask',
      question: 'Explain John 3:16.',
      context: [{
        sourceType: 'scripture',
        label: 'John 3:16',
        content: 'For God so loved the world.',
        translation: 'KJV',
        verified: true,
        evidence: {
          contractVersion: 1,
          id: 'EV1-1234567890abcdef',
          category: 'scripture',
          provenance: {
            sourceIdentity: 'local_bible_database',
            sourceName: 'Bundled KJV Bible',
          },
          retrieval: {
            method: 'passage_retrieval',
            status: 'retrieved',
          },
          verification: 'locally_verified',
          completeness: 'full_record',
          relatedEntities: [],
          relatedPassages: ['John 3:16'],
          limitations: [],
          sourceSpecific: { translation: 'KJV' },
          evaluation: {
            contractVersion: 1,
            totalScore: 82,
            relevanceScore: 40,
            provenanceScore: 18,
            verificationScore: 20,
            completenessScore: 15,
            qualityScore: 15,
            temporalScore: 0,
            reasons: ['relevance:40'],
          },
          conflicts: [{
            contractVersion: 1,
            id: 'EC1-test',
            status: 'insufficient_information',
            evidenceIds: ['EV1-1234567890abcdef', 'EV1-other'],
            reason: 'Insufficient evidence to establish a contradiction.',
            relatedPassages: ['John 3:16'],
            provenance: ['local_bible_database'],
          }],
        },
      }],
    });
    expect(valid.context?.[0]?.evidence?.id).toBe('EV1-1234567890abcdef');
    expect(valid.context?.[0]?.evidence?.completeness).toBe('full_record');
    expect(valid.context?.[0]?.evidence?.evaluation?.totalScore).toBe(82);
    expect(valid.context?.[0]?.evidence?.conflicts).toHaveLength(1);

    const malformed = parseEdenRequest({
      mode: 'ask',
      question: 'Explain John 3:16.',
      context: [{
        sourceType: 'scripture',
        label: 'John 3:16',
        content: 'For God so loved the world.',
        evidence: {
          contractVersion: 99,
          id: 'EV1-invalid',
        },
      }],
    });
    expect(malformed.context?.[0]?.evidence).toBeUndefined();
  });

  it('accepts and forwards typed local Bible retrieval outcomes', () => {
    for (const status of [
      'not_requested',
      'unavailable',
      'failed',
      'empty',
      'partial',
      'complete',
    ] as const) {
      const request = parseEdenRequest({
        mode: 'ask',
        question: 'Explain Genesis 6:1.',
        bibleRetrievalStatus: status,
      });
      expect(request.bibleRetrievalStatus).toBe(status);
      const prompt = buildProviderMessages(request)[0].content;
      expect(prompt).not.toContain('No Scripture retrieved.');
      expect(prompt).not.toContain('Answer / Scripture / Brief Explanation');
    }
  });

  it('parses the structured relevant-Scripture omission signal', () => {
    const request = parseEdenRequest({
      mode: 'ask',
      question: 'Explain John 3:16.',
      relevantScriptureContextIncomplete: true,
    });
    expect(request.relevantScriptureContextIncomplete).toBe(true);
    expect(() => parseEdenRequest({
      mode: 'ask',
      question: 'Explain John 3:16.',
      relevantScriptureContextIncomplete: 'true',
    })).toThrow('relevantScriptureContextIncomplete is invalid');
  });

  it('accepts bounded structured conversation state', () => {
    const request = parseEdenRequest({
      mode: 'study',
      question: 'Compare it with the first word.',
      previousMessages: [
        { role: 'user', content: 'Explain parousia.' },
        { role: 'assistant', content: 'Parousia means presence or arrival.' },
        { role: 'user', content: 'Now explain epiphaneia.' },
      ],
      conversationState: {
        activeSubject: 'epiphaneia',
        activeEntities: ['parousia', 'epiphaneia'],
        activePassages: [],
        relatedSubjects: ['parousia'],
        recentSubjects: ['epiphaneia', 'parousia'],
        openQuestions: [],
        relevantConstraints: [],
        establishedClaims: [],
        evidenceReferences: [],
        topicLifecycle: 'continuing',
        resolution: {
          status: 'resolved',
          originalExpression: 'first word',
          candidates: ['parousia', 'epiphaneia'],
          selectedEntity: 'parousia',
          basis: 'ordinal_reference',
          confidence: 'high',
          clarificationRequired: false,
        },
      },
    });

    expect(request.conversationState?.activeSubject).toBe('epiphaneia');
    expect(request.conversationState?.resolution?.selectedEntity).toBe('parousia');
  });

  it('accepts valid preliminary interpretation and rejects malformed interpretation', () => {
    const valid = parseEdenRequest({
      mode: 'ask',
      question: 'Explain Romans 8:28 in one sentence.',
      preliminaryInterpretation: {
        primaryIntent: 'passage_study',
        secondaryIntents: [],
        subject: 'Romans 8:28',
        resolvedEntities: ['Romans 8:28'],
        knowledgeDomains: ['biblical'],
        taskCategory: 'passage_study',
        explicitConstraints: ['one_sentence'],
        responseFormat: 'one_sentence',
        requestedDepth: 'standard',
        passageTargets: ['Romans 8:28'],
        followUpStatus: 'none',
        requiredEvidence: ['bible_context'],
        ambiguities: [],
        confidence: 0.9,
        clarificationRequired: false,
        source: 'flutter_preliminary',
      },
    });
    expect(valid.preliminaryInterpretation?.source).toBe('flutter_preliminary');
    expect(valid.preliminaryInterpretation?.passageTargets).toContain('Romans 8:28');

    const malformed = parseEdenRequest({
      mode: 'ask',
      question: 'What is photosynthesis?',
      preliminaryInterpretation: {
        primaryIntent: '',
        confidence: Number.NaN,
      },
    });
    expect(malformed.preliminaryInterpretation).toBeUndefined();
  });

  it('rejects invalid typed local Bible retrieval outcomes', () => {
    expect(() => parseEdenRequest({
      mode: 'ask',
      question: 'Explain Genesis 6:1.',
      bibleRetrievalStatus: 'missing',
    })).toThrow('bibleRetrievalStatus is invalid');
  });

  it('describes each Ask Scripture retrieval outcome accurately', () => {
    const cases = [
      ['not_requested', 'not requested for this question'],
      ['unavailable', 'translation is unavailable'],
      ['failed', 'operational failure'],
      ['empty', 'returned no matching local record'],
      ['partial', 'only partial evidence'],
      ['complete', 'retrieval completed successfully'],
    ] as const;
    for (const [status, expectedText] of cases) {
      const prompt = buildProviderMessages(parseEdenRequest({
        mode: 'ask',
        question: 'Explain Genesis 6:1.',
        bibleRetrievalStatus: status,
      }))[0].content;
      expect(prompt).toContain(expectedText);
    }
  });

  it('keeps Study retrieval failures distinct from Scripture availability', () => {
    const cases = [
      ['not_requested', 'not evidence that relevant Scripture is unavailable'],
      ['unavailable', 'does not prevent a biblical explanation'],
      ['failed', 'Do not say that Scripture is unavailable or that no passage exists'],
      ['empty', 'does not establish that Scripture is absent or unavailable'],
      ['partial', 'Local Scripture retrieval was partial'],
      ['complete', 'Use supplied Scripture text for exact quotations'],
    ] as const;

    for (const [status, expectedText] of cases) {
      const prompt = buildProviderMessages(parseEdenRequest({
        mode: 'study',
        question: 'Explain John 3:16.',
        bibleRetrievalStatus: status,
      }))[0]?.content ?? '';

      expect(prompt).toContain(expectedText);
      expect(prompt).not.toContain(
        'If requested translation text is unavailable, say so and provide references',
      );
    }
  });

  it.each(Object.entries(EDEN_MODE_CONTRACTS))(
    'applies the distinct %s methodology and answer contract',
    (mode, contract) => {
      const request = parseEdenRequest({
        mode,
        question: `Test ${mode}`,
        ...(mode === 'research' ? { researchOption: 'compare' } : {}),
      });
      const systemPrompt = buildProviderMessages(request)[0].content;

      expect(systemPrompt).toContain(`Selected mode: ${mode}`);
      expect(systemPrompt).toContain(`Purpose: ${contract.purpose}`);
      expect(systemPrompt).toContain(`Method: ${contract.method}`);
      expect(systemPrompt).toContain(`Answer structure: ${contract.structure}`);
      expect(systemPrompt).toContain(`Evidence rules: ${contract.evidence}`);
      expect(systemPrompt).toContain(`Citation rules: ${contract.citations}`);
      expect(systemPrompt).toContain(`Uncertainty: ${contract.uncertainty}`);
      expect(systemPrompt).toContain(`Do not: ${contract.mustNot}`);
      if (mode === 'ask') {
        expect(systemPrompt).toContain(
          'Respect an explicitly requested translation',
        );
        expect(systemPrompt).toContain(
          'Any mode may fulfill an appropriate writing or communication request.',
        );
        expect(systemPrompt).not.toContain(
          'Quote Bible wording only when its exact text appears in supplied context',
        );
      } else {
        expect(systemPrompt).toContain(
          'Respect the user\'s explicitly requested translation or the selected translation',
        );
        expect(systemPrompt).toContain(
          'Do not default to, cite, or describe KJV unless the user asks for it',
        );
        expect(systemPrompt).toContain(
          'do not force Scripture or theology into unrelated educational',
        );
      }
      expect(buildProviderMessages(request).at(-1)?.content).toBe(`Test ${mode}`);
    },
  );

  it.each(Object.keys(EDEN_MODE_CONTRACTS))(
    'identifies Eden AI and preserves model-disclosure rules in %s mode',
    (mode) => {
      const request = parseEdenRequest({
        mode,
        question: 'Who are you?',
      });
      const systemPrompt = buildProviderMessages(request)[0].content;

      expect(systemPrompt).toContain(
        'Identify yourself as Eden AI only when',
      );
      expect(systemPrompt).toContain(
        'Do not begin ordinary answers with',
      );
      expect(systemPrompt).toContain(
        'I’m Eden AI. I don’t disclose the underlying model or provider.',
      );
      expect(systemPrompt).not.toContain('Pishon Tech');
      expect(systemPrompt).not.toContain('Awakening Christian Gathering');
      expect(systemPrompt).not.toContain('Bright Thomas');
    },
  );

  it('does not include organizational promotion in unrelated prompts', () => {
    const request = parseEdenRequest({
      mode: 'ask',
      question: 'What is photosynthesis?',
    });
    const systemPrompt = buildProviderMessages(request)[0].content;

    expect(systemPrompt).not.toContain('Pishon Tech');
    expect(systemPrompt).not.toContain('Awakening Christian Gathering');
    expect(systemPrompt).not.toContain('Bright Thomas');
  });

  it('includes organizational details only for identity-related questions', () => {
    const request = parseEdenRequest({
      mode: 'research',
      question: 'Who founded Eden AI and what ministry is Pishon Tech connected to?',
    });
    const systemPrompt = buildProviderMessages(request)[0].content;

    expect(systemPrompt).toContain('Eden AI is a product of Pishon Tech.');
    expect(systemPrompt).toContain('Awakening Christian Gathering');
    expect(systemPrompt).toContain('Bright Thomas');
  });

  it.each([
    'What company made Eden?',
    'Who owns Eden?',
    'Which organization is behind Eden?',
    'Who developed Eden AI?',
    'What ministry is connected to Eden?',
    'How can I contact Eden?',
  ])('includes organizational details for Eden identity question: %s', (question) => {
    const systemPrompt = buildProviderMessages(parseEdenRequest({
      mode: 'ask',
      question,
    }))[0].content;

    expect(systemPrompt).toContain('Eden AI is a product of Pishon Tech.');
  });

  it('includes organization contact details for a resolved Eden follow-up', () => {
    const systemPrompt = buildProviderMessages(parseEdenRequest({
      mode: 'ask',
      question: 'How can I contact the organization?',
      previousMessages: [{
        role: 'assistant',
        content: 'Eden AI is a product of Pishon Tech.',
      }],
    }))[0].content;

    expect(systemPrompt).toContain('For more information, users can tap the Contact button');
  });

  it.each([
    'What is a church ministry?',
    'What company is mentioned in Revelation?',
    'Which ministry is described in Acts 6?',
  ])('does not include organizational details for unrelated question: %s', (question) => {
    const systemPrompt = buildProviderMessages(parseEdenRequest({
      mode: 'study',
      question,
    }))[0].content;

    expect(systemPrompt).not.toContain('Pishon Tech');
    expect(systemPrompt).not.toContain('Awakening Christian Gathering');
    expect(systemPrompt).not.toContain('Bright Thomas');
  });

  it('adapts Study depth without requiring a response template', () => {
    const focused = buildProviderMessages(parseEdenRequest({
      mode: 'study',
      question: 'Who was Moses?',
      depth: 'standard',
    }))[0]?.content ?? '';
    const deep = buildProviderMessages(parseEdenRequest({
      mode: 'study',
      question: 'Investigate the Exodus across history and archaeology.',
      depth: 'deep',
    }))[0]?.content ?? '';

    expect(EDEN_MODE_CONTRACTS.study.structure).toContain(
      'There is no required Study outline',
    );
    expect(focused).toContain('Study depth: Give a focused but developed explanation.');
    expect(deep).toContain('Study depth: Develop the reasoning and relevant evidence');
    expect(focused).toContain(
      'Treat investigation dimensions and planned subquestions as internal coverage aids',
    );
    expect(focused).toContain('Do not expose the plan');
    expect(focused).toContain(
      'Never use those five elements as a repeating answer formula',
    );
    expect(focused).toContain(
      'Do not append a standard “No Bible translation was selected”',
    );
  });

  it('exposes only the four supported canonical modes', () => {
    expect(Object.keys(EDEN_MODE_CONTRACTS)).toEqual([
      'ask',
      'study',
      'research',
      'compare',
    ]);
  });

  it('respects an explicitly selected response depth', () => {
    expect(parseEdenRequest({
      mode: 'study',
      question: 'Explain this briefly.',
      depth: 'standard',
    }).depth).toBe('standard');
    expect(parseEdenRequest({
      mode: 'ask',
      question: 'Compare these interpretations.',
      depth: 'deep',
    }).depth).toBe('deep');
  });

  it('adds Study investigation guidance for language, history, theology and geography', () => {
    const prompt = buildProviderMessages(parseEdenRequest({
      mode: 'study',
      question:
        'Explain John 8:58 with its Greek wording, historical setting and interpretive positions.',
      depth: 'deep',
    }))[0].content;

    expect(prompt).toContain('Study investigation guidance');
    expect(prompt).toContain('Do not use every available dimension');
    expect(prompt).toContain('distinguish biblical testimony');
    expect(prompt).toContain('Do not present a Strong number');
  });

  it('adds deeper Study guidance and incorporates a Study plan without changing other modes', () => {
    const request = parseEdenRequest({
      mode: 'study',
      question: 'Study John 3:16 in context.',
      depth: 'deep',
    });
    const studyPlan: TaskUnderstanding = {
      taskCategory: 'biblical_study',
      objective: 'Explain the passage in its context',
      subject: 'John 3:16',
      deliverable: 'study_guide',
      audience: 'general',
      style: 'instructional',
      requiredEvidence: ['bible_context'],
      requiresCurrentInformation: false,
      subQuestions: ['How does the surrounding conversation shape the verse?'],
      searchQueries: [],
      complexity: 2,
      source: 'model',
    };
    const studyPrompt = buildProviderMessages(request, studyPlan)[0]?.content ?? '';
    const askPrompt = buildProviderMessages(parseEdenRequest({
      mode: 'ask',
      question: 'What is John 3:16 about?',
    }), studyPlan)[0]?.content ?? '';

    expect(studyPrompt).toContain('Study depth: Develop the reasoning, not just the length.');
    expect(studyPrompt).toContain('"studyPlan"');
    expect(studyPrompt).toContain('How does the surrounding conversation shape the verse?');
    expect(studyPrompt).toContain('not as mandatory headings');
    expect(askPrompt).not.toContain('"studyPlan"');
    expect(askPrompt).not.toContain('Study depth:');
  });

  it('discloses incomplete external research instead of implying full coverage', () => {
    const request = parseEdenRequest({
      mode: 'research',
      question: 'Investigate the historical evidence.',
    });
    request.sourceLookupStatus = 'partial';
    request.externalSources = [{
      id: 'S1',
      title: 'Retrieved source',
      url: 'https://example.org/source',
      excerpt: 'A source excerpt.',
    }];

    expect(buildProviderMessages(request)[0].content).toContain(
      'one or more planned searches failed or returned no usable results',
    );
    expect(buildProviderMessages(request)[0].content).toContain(
      'state that coverage is incomplete',
    );
  });

  it('builds an adaptive Research prompt without mandatory report sections', () => {
    const request = parseEdenRequest({
      mode: 'research',
      question: 'What are the key themes in Acts 13:10?',
      researchOption: 'theme_analysis',
      bibleRetrievalStatus: 'unavailable',
      context: [{
        sourceType: 'scripture',
        label: 'Selected verse and surrounding passage',
        content: [
          'Acts 13:9: Then Saul, (who also is called Paul,) filled with the Holy Ghost...',
          '[selected verse] Acts 13:10: And said, O full of all subtilty and all mischief...',
          'Acts 13:11: And now, behold, the hand of the Lord is upon thee...',
        ].join('\n'),
        source: 'local Bible database; reader-selected text',
      }],
    });
    const prompt = buildProviderMessages(request)[0].content;

    expect(prompt).toContain('No compulsory response template or headings.');
    expect(prompt).toContain(
      'A focused, meaningful response to a focused question',
    );
    expect(prompt).toContain(
      'No translation-specific lookup was available, but supplied Scripture text is present in context',
    );
    expect(prompt).toContain('Acts 13:10: And said, O full of all subtilty');
    expect(prompt).toContain(
      'Quote Bible wording only when its exact text appears in supplied context',
    );
    expect(prompt).not.toContain('References section containing four to five');
    expect(prompt).not.toContain('Research question and scope; Thesis;');
    expect(prompt).not.toContain(
      'No Bible translation was selected, so the verse text could not be retrieved',
    );
  });

  it('does not turn a missing translation into a claim that biblical analysis is impossible', () => {
    const request = parseEdenRequest({
      mode: 'research',
      question: 'What is the significance of Acts 13:10?',
      bibleRetrievalStatus: 'unavailable',
    });
    const prompt = buildProviderMessages(request)[0].content;

    expect(prompt).toContain(
      'This does not prevent careful biblical analysis from general knowledge',
    );
    expect(prompt).toContain('do not claim a retrieved quotation or invent exact wording');
  });

  it('handles an unavailable exact Scripture quotation without inventing one', () => {
    const request = parseEdenRequest({
      mode: 'research',
      question: 'Quote Acts 13:10 word for word.',
      bibleRetrievalStatus: 'unavailable',
    });
    const prompt = buildProviderMessages(request)[0].content;

    expect(prompt).toContain(
      'do not claim a retrieved quotation or invent exact wording',
    );
    expect(prompt).toContain(
      'If exact requested wording is unavailable, briefly explain that limitation',
    );
    expect(prompt).not.toContain('No Bible translation is currently selected, so I cannot supply verified citation text.');
  });

  it('discloses when complex Research planning stages fall back', () => {
    const request = parseEdenRequest({
      mode: 'research',
      question: 'Investigate the historical development of a doctrine across several periods.',
    });
    request.researchPlanningStatus = 'fallback';
    request.researchGapAnalysisStatus = 'fallback';

    const systemPrompt = buildProviderMessages(request)[0].content;
    expect(systemPrompt).toContain('do not imply that model-assisted decomposition succeeded');
    expect(systemPrompt).toContain('coverage may be incomplete');
  });

  it('gives each mode a different methodology', () => {
    const methods = Object.values(EDEN_MODE_CONTRACTS).map(
      (contract) => contract.method,
    );
    expect(new Set(methods).size).toBe(methods.length);
  });

  it('validates and turns supplied Bible context into provider messages', () => {
    const request = parseEdenRequest({
      mode: 'study',
      question: 'What does this mean?',
      context: [{
        sourceType: 'scripture',
        label: 'John 3:16',
        content: 'For God so loved the world...',
        translation: 'KJV',
      }],
    });
    expect(buildProviderMessages(request)[0].content).toContain('John 3:16');
    expect(request.translation).toBeUndefined();
  });

  it('preserves retrieval method and classification in provider context', () => {
    const request = parseEdenRequest({
      mode: 'study',
      question: 'What does this passage show?',
      context: [{
        sourceType: 'scripture',
        label: 'Romans 5:1',
        content: 'Therefore being justified by faith...',
        retrievalMethod: 'KJV phrase/full-text search',
        retrievalClassification: 'phrase',
      }],
    });

    expect(buildProviderMessages(request)[0].content).toContain(
      '[scripture - retrieval method: KJV phrase/full-text search - retrieval classification: phrase] Romans 5:1',
    );
  });

  it('instructs the model to distinguish saved user memory from inference', () => {
    const request = parseEdenRequest({
      mode: 'ask',
      question: 'What do I enjoy?',
      context: [{
        sourceType: 'database',
        label: 'Long-term user study memory',
        content: 'Repeated topic: gardening.',
        source: 'Saved Eden AI conversation history',
      }],
    });
    const systemMessage = buildProviderMessages(request)[0].content;

    expect(systemMessage).toContain(
      'Only direct self-descriptions support claims about likes, dislikes, or goals',
    );
    expect(systemMessage).toContain('never invent confidence percentages');
  });

  it('does not present a client verification flag as trusted metadata', () => {
    const request = parseEdenRequest({
      mode: 'study',
      question: 'Explain this verse',
      context: [{
        sourceType: 'scripture',
        label: 'John 3:16',
        content: 'Supplied text',
        source: 'local Bible database',
        translation: 'KJV',
        verified: true,
        subject: 'anchor passage',
      }],
    });
    const systemMessage = buildProviderMessages(request)[0].content;

    expect(systemMessage).toContain(
      '[scripture - local Bible database - KJV - subject: anchor passage] John 3:16',
    );
    expect(systemMessage).toContain('Treat supplied material as evidence provided with the request');
    expect(systemMessage).not.toContain('KJV - verified');
  });

  it('adds source-provenance and uncertainty guidance to Research prompts', () => {
    const prompt = buildProviderMessages(parseEdenRequest({
      mode: 'research',
      question: 'Investigate Babylonian archaeology and manuscript transmission.',
      depth: 'deep',
      externalSources: [{
        id: 'S1',
        title: 'Institutional archaeology record',
        url: 'https://museum.example.org/item',
        excerpt: 'A museum overview.',
        sourceFormat: 'search_snippet',
        sourceCategory: 'institutional',
      }],
    }))[0].content;

    expect(prompt).toContain('Candidate source category: institutional');
    expect(prompt).toContain('Source format: search_snippet');
    expect(prompt).toContain('not full-text publication reading');
  });

  it('keeps Ask broad, conversational, and open to non-religious questions', () => {
    const request = parseEdenRequest({
      mode: 'ask',
      question: 'How does photosynthesis work?',
    });
    const systemMessage = buildProviderMessages(request)[0].content;

    expect(systemMessage).toContain(
      'friendly, conversational, general-purpose assistant',
    );
    expect(systemMessage).toContain('science, technology, health, finance');
    expect(systemMessage).toContain('Do not assume a religious or biblical frame');
    expect(systemMessage).toContain('Continue the conversation using its context');
    expect(systemMessage).toContain('Do not force headings or a fixed template');
    expect(systemMessage).toContain(
      'Use Scripture only when the user asks for it or it genuinely helps',
    );
    expect(systemMessage).toContain(
      'Explicit constraints such as “one sentence,” “one line,” or “three bullets” take priority',
    );
    expect(systemMessage).toContain(
      'For historical or source-backed questions, ground claims in supplied search results',
    );
    expect(systemMessage).not.toContain(
      'The Christian convictions Eden AI upholds',
    );
  });

  it('guides Ask toward natural, question-specific organization', () => {
    const prompt = buildProviderMessages(parseEdenRequest({
      mode: 'ask',
      question: 'Why did Noah drink wine?',
      bibleRetrievalStatus: 'unavailable',
    }))[0].content;

    expect(prompt).not.toContain('Answer:');
    expect(prompt).not.toContain('Scripture:');
    expect(prompt).not.toContain('Brief Explanation');
    expect(prompt).not.toContain('No Bible translation is currently selected');
    expect(prompt).not.toContain('cannot supply verified citation text');
    expect(prompt).toContain('Use natural conversational prose and answer directly');
    expect(prompt).toContain(
      'Add a paragraph, example, list, reference, or descriptive heading only when it improves this particular answer',
    );
    expect(prompt).not.toContain('three-part answer structure');
  });

  it('does not add a standard translation warning for Ask', () => {
    const prompt = buildProviderMessages(parseEdenRequest({
      mode: 'ask',
      question: 'Explain Genesis 9:20-21.',
      bibleRetrievalStatus: 'empty',
    }))[0].content;

    expect(prompt).not.toContain('Select an available translation');
    expect(prompt).not.toContain('No Bible translation is currently selected');
    expect(prompt).toContain('do not add a standard no-Scripture message');
  });

  it('adds adaptive conversation guidance only to Ask mode', () => {
    const askPrompt = buildProviderMessages(parseEdenRequest({
      mode: 'ask',
      question: 'In one sentence, what does the Bible say about forgiveness?',
    }))[0].content;
    const studyPrompt = buildProviderMessages(parseEdenRequest({
      mode: 'study',
      question: 'In one sentence, what does the Bible say about forgiveness?',
    }))[0].content;

    expect(askPrompt).toContain('Use a short paragraph as the default');
    expect(askPrompt).toContain(
      'For Bible or theology questions, weave relevant Scripture into the answer when it helps',
    );
    expect(askPrompt).toContain(
      'Use conversation history to resolve pronouns and references',
    );
    expect(studyPrompt).not.toContain('Ask interaction rules');
    expect(studyPrompt).not.toContain('a scripture list, or extra explanation');
    expect(systemMessage).toContain('External search was not needed for this request.');
  });

  it('answers translation questions without claiming unsupplied source access', () => {
    const request = parseEdenRequest({
      mode: 'ask',
      question: 'How does the ESV translate this phrase?',
    });
    const systemMessage = buildProviderMessages(request)[0].content;

    expect(systemMessage).toContain('never silently substitute another');
    expect(systemMessage).toContain(
      'if exact wording or a reference is uncertain, paraphrase or say so',
    );
    expect(systemMessage).toContain('Do not claim live-source retrieval.');
  });

  it('keeps Study structured without requiring Scripture for general subjects', () => {
    const request = parseEdenRequest({
      mode: 'study',
      question: 'Teach me the basics of astronomy',
    });
    const systemMessage = buildProviderMessages(request)[0].content;

    expect(systemMessage).toContain('Provide a thorough, structured study of a passage or topic.');
  });

  it('reports a local Bible retrieval failure without treating it as no evidence', () => {
    const request = parseEdenRequest({
      mode: 'ask',
      question: 'Who is Jesus?',
      bibleRetrievalFailed: true,
    });
    const systemMessage = buildProviderMessages(request)[0].content;

    expect(systemMessage).toContain('Local Scripture retrieval failed');
    expect(systemMessage).not.toContain('Local KJV Bible retrieval failed');
    expect(systemMessage).toContain('Do not treat that as evidence that no relevant passage exists');
  });

  it('reports local research retrieval failures explicitly', () => {
    const request = parseEdenRequest({
      mode: 'research',
      question: 'Word study of love',
      researchRetrievalFailed: true,
    });
    expect(buildProviderMessages(request)[0].content).toContain(
      'A local research-data query failed.',
    );
  });

  it('allows Research to choose its approach automatically without a sub-option', () => {
    const request = parseEdenRequest({
      mode: 'research',
      question: 'Compare Jesus’ message',
    });
    const systemMessage = buildProviderMessages(request)[0].content;

    expect(systemMessage).toContain('Automatically choose useful search and comparison strategies.');
    expect(request.researchOption).toBeUndefined();
  });

  it('sets an adaptive, evidence-led Research response contract', () => {
    const request = parseEdenRequest({
      mode: 'research',
      question: 'Investigate the history of the early church.',
    });
    const systemPrompt = buildProviderMessages(request)[0]?.content ?? '';

    expect(systemPrompt).toContain(
      'Research depth: Adapt the answer to the task',
    );
    expect(systemPrompt).toContain(
      'Give a focused, meaningful response to a focused question',
    );
    expect(systemPrompt).toContain(
      'Do not require headings, a conclusion, a References section',
    );
    expect(systemPrompt).toContain(
      'For an explicitly requested Hebrew, Aramaic or Greek word study',
    );
    expect(systemPrompt).not.toContain('Study depth:');
  });

  it('Research grounds explicit original-language questions in supplied evidence', () => {
    const request = parseEdenRequest({
      mode: 'research',
      question: 'Explain the Greek word λόγος in John 1:1.',
    });
    const systemPrompt = buildProviderMessages(request)[0]?.content ?? '';

    expect(systemPrompt).toContain('attested form, lemma, morphology');
    expect(systemPrompt).toContain('distinguish source-reported data from your interpretation');
    expect(systemPrompt).toContain('rather than from etymology alone');
  });

  it('applies the selected Theme Analysis strategy to the provider prompt', () => {
    const request = parseEdenRequest({
      mode: 'research',
      researchOption: 'theme_analysis',
      question: 'Analyze the themes in John 3:16',
    });
    const systemMessage = buildProviderMessages(request)[0].content;
    const strategy = EDEN_RESEARCH_CONTRACTS.theme_analysis;

    expect(systemMessage).toContain(
      `Selected research strategy: ${strategy.label}`,
    );
    expect(systemMessage).toContain(`Strategy method: ${strategy.method}`);
    expect(systemMessage).toContain(
      `Strategy answer structure: ${strategy.structure}`,
    );
    expect(buildProviderMessages(request).at(-1)?.content).toBe(
      'Analyze the themes in John 3:16',
    );
  });

  it('accepts Research without a sub-option and validates legacy sub-options', () => {
    expect(() => parseEdenRequest({
      mode: 'research',
      question: 'Find related passages for John 3:16',
    })).not.toThrow();
    expect(() => parseEdenRequest({
      mode: 'research',
      researchOption: 'invalid',
      question: 'Question',
    })).toThrow('researchOption is invalid');
    expect(() => parseEdenRequest({
      mode: 'ask',
      researchOption: 'compare',
      question: 'Question',
    })).toThrow('researchOption is only valid for Research mode');
  });

  it('uses the bounded response depth selected by the client', () => {
    const standard = parseEdenRequest({
      mode: 'ask',
      question: 'Study John 3:16',
      depth: 'deep',
    });
    const deep = parseEdenRequest({
      mode: 'study',
      question: 'Study John 3:16',
      depth: 'standard',
    });
    expect(standard.depth).toBe('deep');
    expect(deep.depth).toBe('standard');
    expect(buildProviderMessages(standard)[0].content).toContain('Automatic depth: deep');
    expect(buildProviderMessages(deep)[0].content).toContain('Automatic depth: standard');
    expect(buildProviderMessages(deep)[0].content).toContain('focused response');
    expect(() => parseEdenRequest({
      mode: 'study',
      question: 'Study John 3:16',
      depth: 'exhaustive',
    })).toThrow('depth is invalid');
  });

  it('rejects empty questions, unsupported modes, and unsupported source types', () => {
    expect(() => parseEdenRequest({ mode: 'ask', question: ' ' })).toThrow(
      'question is required',
    );
    expect(parseEdenRequest({
      mode: 'compare',
      question: 'Compare John 3:16 and Romans 8:1',
    }).mode).toBe('compare');
    for (const mode of ['word_study', 'deep_study']) {
      expect(() => parseEdenRequest({
        mode,
        question: 'Investigate the biblical understanding of grace',
      })).toThrow('mode is invalid');
    }
    expect(() => parseEdenRequest({
      mode: 'ask',
      question: 'Question',
      context: [{ sourceType: 'web', label: 'Source', content: 'Text' }],
    })).toThrow('context is invalid');
  });

  it('accepts selected translations in requests and supplied Scripture', () => {
    const request = parseEdenRequest({
      mode: 'ask',
      question: 'Who is Jesus?',
      translation: 'ESV',
      context: [{
        sourceType: 'scripture',
        label: 'John 3:16',
        content: 'Text',
        translation: 'ESV',
      }],
    });
    expect(request.translation).toBe('ESV');
    expect(buildProviderMessages(request)[0].content).toContain(
      'Respect an explicitly requested translation (ESV)',
    );
    expect(() => parseEdenRequest({
      mode: 'ask',
      question: 'Who is Jesus?',
      context: [{
        sourceType: 'scripture',
        label: 'John 3:16',
        content: 'Text',
        translation: 'ESV',
      }],
    })).not.toThrow();
  });

  it('rejects oversized context collections and malformed conversation IDs', () => {
    const context = Array.from({ length: 17 }, (_, index) => ({
      sourceType: 'scripture',
      label: `John 3:${index + 1}`,
      content: 'Text',
    }));
    expect(() => parseEdenRequest({
      mode: 'ask',
      question: 'Question',
      context,
    })).toThrow('context is invalid');
    expect(() => parseEdenRequest({
      mode: 'ask',
      question: 'Question',
      conversationId: 'not-a-uuid',
    })).toThrow('conversationId is invalid');
  });

  it('accepts a positive replacement sequence only for a saved conversation', () => {
    const request = parseEdenRequest({
      mode: 'ask',
      question: 'Edited question',
      conversationId: '00000000-0000-4000-8000-000000000001',
      replaceSequenceNumber: 3,
    });

    expect(request.replaceSequenceNumber).toBe(3);
    expect(() => parseEdenRequest({
      mode: 'ask',
      question: 'Edited question',
      replaceSequenceNumber: 3,
    })).toThrow('replaceSequenceNumber is invalid');
    expect(() => parseEdenRequest({
      mode: 'ask',
      question: 'Edited question',
      conversationId: '00000000-0000-4000-8000-000000000001',
      replaceSequenceNumber: 0,
    })).toThrow('replaceSequenceNumber is invalid');
  });

  it('bounds history and includes prior messages in the provider contract', () => {
    const request = parseEdenRequest({
      mode: 'study',
      question: 'Continue',
      previousMessages: [
        { role: 'user', content: 'Earlier question' },
        { role: 'assistant', content: 'Earlier answer' },
      ],
    });
    const messages = buildProviderMessages(request);

    expect(request.depth).toBe('deep');
    expect(messages[0].content).toContain('Automatic depth: deep');
    expect(messages.map((message) => message.content)).toContain('Earlier answer');
    expect(messages[0].content).toContain(
      `Answer structure: ${EDEN_MODE_CONTRACTS.study.structure}`,
    );
    const tooMuchHistory = Array.from({ length: 13 }, () => ({
      role: 'user',
      content: 'Earlier question',
    }));
    expect(() => parseEdenRequest({
      mode: 'ask',
      question: 'Question',
      previousMessages: tooMuchHistory,
    })).toThrow('previousMessages is invalid');
  });

  it('accepts consented study sources without treating them as Scripture', () => {
    const request = parseEdenRequest({
      mode: 'study',
      question: 'What have I noticed?',
      context: [
        { sourceType: 'note', label: 'John 3:16', content: 'My private note', source: 'your note' },
        { sourceType: 'bookmark', label: 'John 3:16', content: 'Bookmarked Scripture', source: 'your bookmark' },
        { sourceType: 'highlight', label: 'John 3:16', content: 'Highlighted Scripture', source: 'your highlight' },
      ],
    });
    const systemMessage = buildProviderMessages(request)[0].content;

    expect(systemMessage).toContain('[note - your note] John 3:16');
    expect(systemMessage).toContain('[bookmark - your bookmark] John 3:16');
    expect(systemMessage).toContain('[highlight - your highlight] John 3:16');
    expect(systemMessage).toContain(
      'Treat user notes, bookmarks, and highlights as user-provided study material, not independently verified Scripture.',
    );
  });

  it('validates attachment MIME types and content signatures on the server', () => {
    const text = Buffer.from('A note to review.');
    const request = parseEdenRequest({
      mode: 'ask',
      question: 'Summarize this.',
      attachments: [{
        name: 'notes.txt',
        mimeType: 'text/plain',
        sizeBytes: text.length,
        base64: text.toString('base64'),
      }],
    });

    expect(request.attachments?.[0].bytes).toEqual(text);
    expect(() => parseEdenRequest({
      mode: 'ask',
      question: 'Read this.',
      attachments: [{
        name: 'notes.txt',
        mimeType: 'application/pdf',
        sizeBytes: text.length,
        base64: text.toString('base64'),
      }],
    })).toThrow('Attach only PDF, DOCX, TXT, JPG, JPEG, or PNG files.');
    expect(() => parseEdenRequest({
      mode: 'ask',
      question: 'Read this.',
      attachments: [{
        name: 'image.png',
        mimeType: 'image/png',
        sizeBytes: 4,
        base64: Buffer.from('nope').toString('base64'),
      }],
    })).toThrow('The selected file is not a valid PNG image.');
  });

  it('grounds provider context in extracted attachments and marks extraction limits', () => {
    const request = parseEdenRequest({
      mode: 'ask',
      question: 'What does this document say?',
    });
    request.documents = [{
      name: 'notes.txt',
      text: 'The report states that the river flooded.',
      truncated: true,
      status: 'partial',
      error: 'Some content was omitted.',
    }];
    const messages = buildProviderMessages(request);

    expect(messages[0].content).toContain(
      '[user attachment: notes.txt; partially extracted: Some content was omitted.; extracted content was truncated]',
    );
    expect(messages[0].content).toContain(
      'If an attached document is marked as unreadable or partially extracted, disclose that clearly',
    );
    expect(messages[0].content).toContain(
      'An attached file was received. Treat the extracted text below as the supplied file content',
    );
    expect(messages[0].content).toContain(
      'The report states that the river flooded.',
    );
    expect(messages.at(-1)?.content).toBe('What does this document say?');
  });

  it('requires KJV-grounded JSON for Bible diagram requests', () => {
    const request = parseEdenRequest({
      mode: 'study',
      question: 'Draw the tabernacle from Exodus 26.',
      diagramRequest: true,
      translation: 'KJV',
      context: [{
        sourceType: 'scripture',
        label: 'Exodus 26:1',
        content: 'Make the tabernacle with ten curtains.',
        translation: 'KJV',
        verified: true,
        source: 'local Bible database',
      }],
    });
    const systemPrompt = buildProviderMessages(request)[0].content;

    expect(request.diagramRequest).toBe(true);
    expect(systemPrompt).toContain('Bible diagram output contract');
    expect(systemPrompt).toContain('Every reference must exactly match a supplied KJV context label.');
    expect(systemPrompt).toContain('"evidence":"explicit|estimated|inferred"');
    expect(() => parseEdenRequest({
      mode: 'ask',
      question: 'Draw this.',
      diagramRequest: 'yes',
    })).toThrow('diagramRequest is invalid');
  });
});
