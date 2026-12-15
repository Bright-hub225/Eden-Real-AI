import { createCanvas } from '@napi-rs/canvas';
import { imageSize } from 'image-size';
import mammoth from 'mammoth';
import { getDocument } from 'pdfjs-dist/legacy/build/pdf.mjs';
import { createWorker } from 'tesseract.js';
import type { ExtractedDocument, UploadedDocument } from './request.js';

const MIN_PDF_TEXT_CHARACTERS_FOR_OCR = 100;
const MAX_OCR_IMAGE_PIXELS = 16_000_000;

export async function extractUploadedDocuments(
  files: UploadedDocument[],
): Promise<ExtractedDocument[]> {
  const extracted: ExtractedDocument[] = [];
  let ocrWorker: ReturnType<typeof createWorker> | undefined;
  const getOcrWorker = () => {
    ocrWorker ??= createWorker(
      'eng',
      undefined,
      process.env.TESSDATA_PATH?.trim()
        ? { langPath: process.env.TESSDATA_PATH.trim() }
        : undefined,
    );
    return ocrWorker;
  };

  try {
    for (const file of files) {
      let result: ExtractedDocument;
      try {
        result = await extractDocument(file, getOcrWorker);
      } catch (error) {
        console.error(JSON.stringify({
          type: 'document_extraction_failed',
          errorType: error instanceof Error ? error.name : 'unknown',
        }));
        result = {
          name: file.name,
          text: '',
          truncated: false,
          status: 'unreadable',
          error: 'The file could not be read. Try a valid, unencrypted file.',
        };
      }

      extracted.push(result);
    }
  } finally {
    if (ocrWorker) {
      try {
        await (await ocrWorker).terminate();
      } catch (error) {
        console.error(JSON.stringify({
          type: 'document_ocr_cleanup_failed',
          errorType: error instanceof Error ? error.name : 'unknown',
        }));
      }
    }
  }
  return extracted;
}

async function extractDocument(
  file: UploadedDocument,
  getOcrWorker: () => ReturnType<typeof createWorker>,
): Promise<ExtractedDocument> {
  const extension = file.name.split('.').at(-1)?.toLowerCase();
  if (extension === 'txt') {
    return readResult(file.name, new TextDecoder('utf-8', { fatal: true }).decode(file.bytes));
  }
  if (extension === 'docx') {
    const result = await mammoth.extractRawText({ buffer: Buffer.from(file.bytes) });
    return readResult(file.name, result.value);
  }
  if (extension === 'jpg' || extension === 'jpeg' || extension === 'png') {
    const text = await recognizeText(file.bytes, getOcrWorker);
    return text.trim()
      ? readResult(file.name, text)
      : {
        name: file.name,
        text: '',
        truncated: false,
        status: 'unreadable',
        error: 'No readable text was detected in this image.',
      };
  }
  if (extension === 'pdf') return extractPdf(file, getOcrWorker);
  return {
    name: file.name,
    text: '',
    truncated: false,
    status: 'unreadable',
    error: 'This file type is not supported.',
  };
}

async function extractPdf(
  file: UploadedDocument,
  getOcrWorker: () => ReturnType<typeof createWorker>,
): Promise<ExtractedDocument> {
  const pdf = await getDocument({
    data: new Uint8Array(file.bytes),
    useSystemFonts: true,
  }).promise;
  const textPages: string[] = [];
  let ocrFailed = false;

  try {
    for (let pageNumber = 1; pageNumber <= pdf.numPages; pageNumber++) {
      const page = await pdf.getPage(pageNumber);
      const textContent = await page.getTextContent();
      const pageText = textContent.items
        .map((item) => 'str' in item ? item.str : '')
        .join(' ')
        .trim();
      if (pageText.length >= MIN_PDF_TEXT_CHARACTERS_FOR_OCR) {
        textPages.push(pageText);
        continue;
      }

      try {
        const ocrText = await recognizePdfPage(page, getOcrWorker);
        if (ocrText.trim()) {
          textPages.push(ocrText);
        } else {
          ocrFailed = true;
          if (pageText) textPages.push(pageText);
        }
      } catch {
        ocrFailed = true;
        if (pageText) textPages.push(pageText);
      }
    }
  } finally {
    await pdf.destroy();
  }

  const text = textPages.join('\n\n').trim();
  if (!text) {
    return {
      name: file.name,
      text: '',
      truncated: false,
      status: 'unreadable',
      error: ocrFailed
        ? 'No text could be extracted and OCR could not be completed. Check the server OCR language-data configuration.'
        : 'No readable text was found in this PDF.',
    };
  }
  const result = readResult(file.name, text);
  if (ocrFailed) {
    result.status = 'partial';
    result.error = 'Some scanned pages could not be read by OCR.';
  }
  return result;
}

async function recognizePdfPage(
  page: Awaited<ReturnType<Awaited<ReturnType<typeof getDocument>['promise']>['getPage']>>,
  getOcrWorker: () => ReturnType<typeof createWorker>,
): Promise<string> {
  const initialViewport = page.getViewport({ scale: 1 });
  const scale = Math.min(1.5, 2400 / Math.max(initialViewport.width, initialViewport.height));
  const viewport = page.getViewport({ scale });
  const canvas = createCanvas(Math.ceil(viewport.width), Math.ceil(viewport.height));
  const context = canvas.getContext('2d');
  await page.render({
    canvas: canvas as unknown as HTMLCanvasElement,
    canvasContext: context as unknown as CanvasRenderingContext2D,
    viewport,
  }).promise;
  return recognizeText(await canvas.encode('png'), getOcrWorker);
}

async function recognizeText(
  image: Uint8Array,
  getOcrWorker: () => ReturnType<typeof createWorker>,
): Promise<string> {
  const dimensions = imageSize(Buffer.from(image));
  if (
    !dimensions.width ||
    !dimensions.height ||
    dimensions.width * dimensions.height > MAX_OCR_IMAGE_PIXELS
  ) {
    throw new Error('Image exceeds the OCR pixel limit');
  }
  const result = await (await getOcrWorker()).recognize(Buffer.from(image));
  return result.data.text;
}

function readResult(name: string, value: string): ExtractedDocument {
  const normalized = value.replace(/\u0000/g, '').replace(/[ \t]+\n/g, '\n').trim();
  return {
    name,
    text: normalized,
    truncated: false,
    status: normalized ? 'read' : 'unreadable',
    ...(normalized ? {} : { error: 'No readable text was found in this file.' }),
  };
}
