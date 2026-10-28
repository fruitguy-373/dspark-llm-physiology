import { AlignmentType, Document, HeadingLevel, Packer, PageBreak, Paragraph, TextRun } from 'docx';
import * as XLSX from 'xlsx';
import { BatchAnswerRecord, ComparisonRecord, MODEL_PROVIDERS, ModelProvider } from '../types';

const MODEL_CODES: Record<ModelProvider, string> = {
  [ModelProvider.GPT4O]: 'Model A',
  [ModelProvider.GEMINI_PRO]: 'Model B',
  [ModelProvider.CLAUDE_SONNET]: 'Model C',
};

const escapeCSV = (value: string | number) =>
  `"${String(value ?? '').replace(/"/g, '""')}"`;

const saveBlob = (blob: Blob, filename: string) => {
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.setAttribute('href', url);
  link.setAttribute('download', filename);
  link.style.visibility = 'hidden';
  document.body.appendChild(link);
  link.click();
  document.body.removeChild(link);
  URL.revokeObjectURL(url);
};

const sortedBatchRecords = (records: BatchAnswerRecord[]) =>
  [...records].sort((a, b) => {
    const questionOrder = a.question_id.localeCompare(b.question_id, undefined, {
      numeric: true,
      sensitivity: 'base',
    });
    if (questionOrder !== 0) return questionOrder;
    return MODEL_PROVIDERS.indexOf(a.model) - MODEL_PROVIDERS.indexOf(b.model);
  });

const sanitizeText = (value: string | number) => {
  let text = String(value ?? '');

  text = text
    .replace(/\*\*(.*?)\*\*/g, '$1')
    .replace(/__(.*?)__/g, '$1')
    .replace(/`([^`]+)`/g, '$1')
    .replace(/^#{1,6}\s+/gm, '')
    .replace(/^\s*[-*+]\s+/gm, '')
    .replace(/\[(.*?)\]\((.*?)\)/g, '$1');

  text = text.replace(/\$([^$]+)\$/g, (_, expression: string) => normalizeMath(expression));
  text = text.replace(/\\\((.*?)\\\)/g, (_, expression: string) => normalizeMath(expression));
  text = text.replace(/\\\[(.*?)\\\]/gs, (_, expression: string) => normalizeMath(expression));

  return text;
};

const normalizeMath = (expression: string) =>
  expression
    .replace(/\\mathrm\{([^}]+)\}/g, '$1')
    .replace(/\\text\{([^}]+)\}/g, '$1')
    .replace(/\\left|\\right/g, '')
    .replace(/\\times/g, 'x')
    .replace(/\\cdot/g, '*')
    .replace(/\\Delta/g, 'delta')
    .replace(/\\alpha/g, 'alpha')
    .replace(/\\beta/g, 'beta')
    .replace(/\\gamma/g, 'gamma')
    .replace(/\^\{2\+\}/g, '2+')
    .replace(/\^\{3\+\}/g, '3+')
    .replace(/\^\{([+\-]?\d+)\}/g, '$1')
    .replace(/\^\+/g, '+')
    .replace(/\^-/g, '-')
    .replace(/_\{([^}]+)\}/g, '$1')
    .replace(/\\/g, '')
    .replace(/\{|\}/g, '')
    .replace(/\s+/g, ' ')
    .trim();

const groupByQuestion = (records: BatchAnswerRecord[]) => {
  const groups = new Map<string, BatchAnswerRecord[]>();
  sortedBatchRecords(records).forEach(record => {
    const existing = groups.get(record.question_id) || [];
    existing.push(record);
    groups.set(record.question_id, existing);
  });
  return Array.from(groups.values());
};

const batchRows = (records: BatchAnswerRecord[]) =>
  sortedBatchRecords(records).map(record => ({
    run_number: record.run_number,
    question_id: record.question_id,
    question_type: record.question_type,
    part: record.part,
    question: sanitizeText(record.question),
    choices: sanitizeText(record.choices),
    model: record.model,
    blinded_model_code: MODEL_CODES[record.model],
    answer: sanitizeText(record.answer),
    status: record.status,
    timestamp: record.timestamp,
  }));

const paragraph = (text: string, bold = false, size = 18) =>
  new Paragraph({
    children: [new TextRun({ text: sanitizeText(text), bold, size })],
    spacing: { after: 60, line: 220 },
  });

const splitParagraphs = (text: string) =>
  sanitizeText(text || '').split(/\n+/).map(line => line.trim()).filter(Boolean);

const pageTitle = (text: string) =>
  new Paragraph({
    text: sanitizeText(text),
    heading: HeadingLevel.HEADING_2,
    alignment: AlignmentType.LEFT,
    spacing: { after: 100, line: 220 },
  });

export const getBlindedModelCode = (model: ModelProvider) => MODEL_CODES[model];

export const exportToCSV = (records: ComparisonRecord[]) => {
  if (records.length === 0) return;

  const headers = ['Timestamp', 'Question', ...MODEL_PROVIDERS];
  const rows = records.map(record => [
    record.timestamp,
    escapeCSV(record.question),
    ...MODEL_PROVIDERS.map(provider =>
      escapeCSV(record.responses[provider] || '')
    )
  ]);

  const csvContent = [headers.join(','), ...rows.map(row => row.join(','))].join('\n');
  saveBlob(
    new Blob(["\uFEFF" + csvContent], { type: 'text/csv;charset=utf-8;' }),
    `physiology_comparison_${new Date().toISOString().slice(0, 10)}.csv`,
  );
};

export const exportBatchResultsToCSV = (records: BatchAnswerRecord[]) => {
  if (records.length === 0) return;

  const headers = [
    'run_number',
    'question_id',
    'question_type',
    'part',
    'question',
    'choices',
    'model',
    'blinded_model_code',
    'answer',
    'status',
    'timestamp',
  ];

  const rows = batchRows(records).map(record => [
    record.run_number,
    record.question_id,
    record.question_type,
    record.part,
    record.question,
    record.choices,
    record.model,
    record.blinded_model_code,
    record.answer,
    record.status,
    record.timestamp,
  ].map(escapeCSV));

  const csvContent = [headers.join(','), ...rows.map(row => row.join(','))].join('\n');
  saveBlob(
    new Blob(["\uFEFF" + csvContent], { type: 'text/csv;charset=utf-8;' }),
    `d-spark_batch_results_${new Date().toISOString().slice(0, 10)}.csv`,
  );
};

export const exportBatchResultsToXLSX = (records: BatchAnswerRecord[]) => {
  if (records.length === 0) return;

  const workbook = XLSX.utils.book_new();
  const worksheet = XLSX.utils.json_to_sheet(batchRows(records));
  worksheet['!cols'] = [
    { wch: 12 },
    { wch: 12 },
    { wch: 14 },
    { wch: 12 },
    { wch: 60 },
    { wch: 42 },
    { wch: 22 },
    { wch: 18 },
    { wch: 80 },
    { wch: 12 },
    { wch: 22 },
  ];
  XLSX.utils.book_append_sheet(workbook, worksheet, 'LLM Answers');
  XLSX.writeFile(workbook, `d-spark_batch_results_${new Date().toISOString().slice(0, 10)}.xlsx`);
};

export const exportEvaluationDocx = async (
  records: BatchAnswerRecord[],
  options: { blinded: boolean },
) => {
  if (records.length === 0) return;

  const groups = groupByQuestion(records);
  const children = groups.flatMap((group, groupIndex) => {
    const first = group[0];
    const page: Paragraph[] = [
      pageTitle(`${first.question_id} ${first.part} ${first.question_type}`),
      paragraph('Question', true),
      ...splitParagraphs(first.question).map(line => paragraph(line)),
    ];

    if (first.choices.trim()) {
      page.push(paragraph('Choices', true));
      page.push(...splitParagraphs(first.choices).map(line => paragraph(line)));
    }

    const orderedRecords = [...group].sort(
      (a, b) => MODEL_PROVIDERS.indexOf(a.model) - MODEL_PROVIDERS.indexOf(b.model),
    );

    orderedRecords.forEach(record => {
      const modelLabel = options.blinded ? MODEL_CODES[record.model] : record.model;
      page.push(new Paragraph({ children: [new PageBreak()] }));
      page.push(pageTitle(`${record.question_id} ${record.part} ${record.question_type}`));
      page.push(paragraph(`Answer Source: ${modelLabel}`, true));
      page.push(paragraph('Model Answer', true));
      page.push(...splitParagraphs(record.answer).map(line => paragraph(line, false, 17)));
    });

    if (groupIndex < groups.length - 1) {
      page.push(new Paragraph({ children: [new PageBreak()] }));
    }

    return page;
  });

  const doc = new Document({
    sections: [
      {
        properties: {
          page: {
            margin: {
              top: 360,
              right: 360,
              bottom: 360,
              left: 360,
            },
          },
        },
        children,
      },
    ],
  });

  const blob = await Packer.toBlob(doc);
  saveBlob(
    blob,
    `d-spark_evaluation_${options.blinded ? 'blinded' : 'named'}_${new Date().toISOString().slice(0, 10)}.docx`,
  );
};
