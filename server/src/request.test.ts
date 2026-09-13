import { describe, expect, it } from 'vitest';
import { buildProviderMessages, parseEdenRequest } from './request.js';

describe('Eden request contract', () => {
  it.each([
    ['ask', 'Answer; Scripture; Brief explanation.'],
    ['study', 'Summary; Observation; Biblical Meaning; Key Scriptures; Application.'],
    ['research', 'Research Question; Relevant Scriptures; Findings; Interpretation; Supporting Evidence; Uncertainty / Limitations.'],
    ['compare', 'Topic A; Topic B; Similarities; Differences; Relevant Scriptures; Conclusion.'],
    ['wordStudy', 'Word or phrase; Available evidence; Scripture context; Limitations. State clearly when original-language data is unavailable.'],
    ['deepStudy', 'Overview; Context; Observation; Interpretation; Cross-Connections; Important Scriptures; Practical Application; Uncertainty.'],
  ])('uses the mode-specific provider contract for %s', (mode, expected) => {
    const request = parseEdenRequest({ mode, question: `Test ${mode}` });
    expect(buildProviderMessages(request)[0].content).toContain(expected);
  });

  it('validates and turns Bible context into provider messages', () => {
    const request = parseEdenRequest({ mode: 'study', question: 'What does this mean?', context: [{ sourceType: 'scripture', label: 'John 3:16', content: 'For God so loved the world...' }] });
    expect(buildProviderMessages(request)[0].content).toContain('John 3:16');
  });

  it('rejects an empty question', () => {
    expect(() => parseEdenRequest({ mode: 'ask', question: ' ' })).toThrow('question is required');
  });

  it('rejects unsupported modes and source types', () => {
    expect(() => parseEdenRequest({ mode: 'chat', question: 'Question' })).toThrow('mode is invalid');
    expect(() => parseEdenRequest({ mode: 'ask', question: 'Question', context: [{ sourceType: 'web', label: 'Source', content: 'Text' }] })).toThrow('context is invalid');
  });

  it('rejects oversized context collections', () => {
    const context = Array.from({ length: 17 }, (_, index) => ({ sourceType: 'scripture', label: `John 3:${index + 1}`, content: 'Text' }));
    expect(() => parseEdenRequest({ mode: 'ask', question: 'Question', context })).toThrow('context is invalid');
  });

  it('rejects malformed conversation IDs', () => {
    expect(() => parseEdenRequest({ mode: 'ask', question: 'Question', conversationId: 'not-a-uuid' })).toThrow('conversationId is invalid');
  });

  it('bounds history and includes translation and prior messages in the provider contract', () => {
    const request = parseEdenRequest({ mode: 'study', question: 'Continue', translation: 'KJV', previousMessages: [{ role: 'user', content: 'Earlier question' }, { role: 'assistant', content: 'Earlier answer' }] });
    const messages = buildProviderMessages(request);

    expect(messages[0].content).toContain('Selected translation: KJV');
    expect(messages.map((message) => message.content)).toContain('Earlier answer');
    expect(messages[0].content).toContain('Summary; Observation; Biblical Meaning');
  });

  it('accepts consented study sources without treating them as verified Scripture', () => {
    const request = parseEdenRequest({ mode: 'study', question: 'What have I noticed?', translation: 'KJV', context: [
      { sourceType: 'note', label: 'John 3:16', content: 'My private note', source: 'your note' },
      { sourceType: 'bookmark', label: 'John 3:16', content: 'Bookmarked Scripture', source: 'your bookmark' },
      { sourceType: 'highlight', label: 'John 3:16', content: 'Highlighted Scripture', source: 'your highlight' },
    ] });
    const systemMessage = buildProviderMessages(request)[0].content;

    expect(systemMessage).toContain('[note - your note] John 3:16');
    expect(systemMessage).toContain('[bookmark - your bookmark] John 3:16');
    expect(systemMessage).toContain('[highlight - your highlight] John 3:16');
    expect(systemMessage).toContain('User study material is private, user-provided evidence, not verified Scripture.');
  });

  it('rejects oversized conversation history', () => {
    const previousMessages = Array.from({ length: 13 }, () => ({ role: 'user', content: 'Earlier question' }));
    expect(() => parseEdenRequest({ mode: 'ask', question: 'Question', previousMessages })).toThrow('previousMessages is invalid');
  });
});