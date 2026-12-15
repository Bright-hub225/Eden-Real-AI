import { describe, expect, it } from 'vitest';
import { extractUploadedDocuments } from './document_extraction.js';

describe('uploaded document extraction', () => {
  it('extracts UTF-8 text without saving the uploaded bytes', async () => {
    const bytes = Buffer.from('The attached notes describe the project.');
    const documents = await extractUploadedDocuments([{
      name: 'notes.txt',
      mimeType: 'text/plain',
      bytes,
    }]);

    expect(documents).toEqual([{
      name: 'notes.txt',
      text: 'The attached notes describe the project.',
      truncated: false,
      status: 'read',
    }]);
  });
});
