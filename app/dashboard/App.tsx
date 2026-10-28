import React, { useEffect, useMemo, useState } from 'react';
import {
  BatchAnswerRecord,
  BatchProgress,
  ComparisonRecord,
  MODEL_PROVIDERS,
  ModelProvider,
  ResearchQuestion,
} from './types';
import { fetchModelResponse } from './services/modelService';
import {
  exportBatchResultsToCSV,
  exportBatchResultsToXLSX,
  exportEvaluationDocx,
  exportToCSV,
  getBlindedModelCode,
} from './utils/exportUtils';
import ComparisonCard from './components/ComparisonCard';

const ALL_FILTER = 'All';

const emptyResponses: Record<ModelProvider, string> = {
  [ModelProvider.GPT4O]: '',
  [ModelProvider.GEMINI_PRO]: '',
  [ModelProvider.CLAUDE_SONNET]: '',
};

const emptyLoadingStates: Record<ModelProvider, boolean> = {
  [ModelProvider.GPT4O]: false,
  [ModelProvider.GEMINI_PRO]: false,
  [ModelProvider.CLAUDE_SONNET]: false,
};

const initialProgress: BatchProgress = {
  isRunning: false,
  currentIndex: 0,
  totalQuestions: 0,
  completedAnswers: 0,
  failedAnswers: 0,
  currentQuestionId: '',
};

const buildQuestionPrompt = (item: ResearchQuestion | string) => {
  if (typeof item === 'string') return item;

  const sections = [
    `[Question Type]: ${item.question_type}`,
    `[Question ID]: ${item.question_id}`,
    `[Part]: ${item.part}`,
    `[Question]: ${item.question}`,
  ];

  if (item.choices.trim()) {
    sections.push(`[Choices]:\n${item.choices}`);
  }

  return sections.join('\n\n');
};

const cleanModelAnswer = (value: string) =>
  value
    .replace(/\*\*(.*?)\*\*/g, '$1')
    .replace(/__(.*?)__/g, '$1')
    .replace(/`([^`]+)`/g, '$1')
    .replace(/^#{1,6}\s+/gm, '');

const recordToQuestion = (record: BatchAnswerRecord): ResearchQuestion => ({
  question_id: record.question_id,
  question_type: record.question_type,
  part: record.part,
  question: record.question,
  choices: record.choices,
  source_file: '',
});

const App: React.FC = () => {
  const [question, setQuestion] = useState('');
  const [questions, setQuestions] = useState<ResearchQuestion[]>([]);
  const [selectedQuestionId, setSelectedQuestionId] = useState('');
  const [partFilter, setPartFilter] = useState(ALL_FILTER);
  const [typeFilter, setTypeFilter] = useState(ALL_FILTER);
  const [questionLoadError, setQuestionLoadError] = useState('');
  const [history, setHistory] = useState<ComparisonRecord[]>([]);
  const [batchResults, setBatchResults] = useState<BatchAnswerRecord[]>([]);
  const [progress, setProgress] = useState<BatchProgress>(initialProgress);
  const [isProcessing, setIsProcessing] = useState(false);
  const [currentResponses, setCurrentResponses] = useState<Record<ModelProvider, string>>(emptyResponses);
  const [loadingStates, setLoadingStates] = useState<Record<ModelProvider, boolean>>(emptyLoadingStates);

  useEffect(() => {
    const loadQuestions = async () => {
      try {
        const response = await fetch('/api/questions');
        const payload = await response.json() as { questions?: ResearchQuestion[]; error?: string };
        if (!response.ok) {
          throw new Error(payload.error || response.statusText);
        }
        const loadedQuestions = payload.questions || [];
        setQuestions(loadedQuestions);
        setSelectedQuestionId(loadedQuestions[0]?.question_id || '');
      } catch (error) {
        setQuestionLoadError(error instanceof Error ? error.message : 'Unknown question loading error.');
      }
    };

    loadQuestions();
  }, []);

  const parts = useMemo(
    () => [ALL_FILTER, ...Array.from(new Set(questions.map(item => item.part).filter(Boolean)))],
    [questions],
  );

  const questionTypes = useMemo(
    () => [ALL_FILTER, ...Array.from(new Set(questions.map(item => item.question_type).filter(Boolean)))],
    [questions],
  );

  const filteredQuestions = useMemo(
    () => questions.filter(item =>
      (partFilter === ALL_FILTER || item.part === partFilter) &&
      (typeFilter === ALL_FILTER || item.question_type === typeFilter)
    ),
    [partFilter, questions, typeFilter],
  );

  const selectedQuestion = useMemo(
    () => questions.find(item => item.question_id === selectedQuestionId),
    [questions, selectedQuestionId],
  );

  const completedResultCount = batchResults.filter(record => record.status === 'completed').length;
  const failedResultCount = batchResults.filter(record => record.status === 'error').length;
  const totalAnswers = questions.length * MODEL_PROVIDERS.length;
  const finishedAnswers = batchResults.length || progress.completedAnswers + progress.failedAnswers;

  const runPrompt = async (
    prompt: string,
    metadata?: ResearchQuestion,
  ): Promise<Record<ModelProvider, string>> => {
    setIsProcessing(true);
    setCurrentResponses(emptyResponses);
    setLoadingStates(MODEL_PROVIDERS.reduce(
      (acc, provider) => ({ ...acc, [provider]: true }),
      {} as Record<ModelProvider, boolean>,
    ));

    const responses: Record<ModelProvider, string> = { ...emptyResponses };
    const timestamp = new Date().toLocaleString();

    await Promise.all(MODEL_PROVIDERS.map(async (provider) => {
      const answer = cleanModelAnswer(await fetchModelResponse(provider, prompt));
      const status = answer.startsWith('Error:') ? 'error' : 'completed';
      responses[provider] = answer;
      setCurrentResponses(prev => ({ ...prev, [provider]: answer }));
      setLoadingStates(prev => ({ ...prev, [provider]: false }));

      if (metadata) {
        setBatchResults(prev => [
          ...prev,
          {
            id: crypto.randomUUID(),
            run_number: 1,
            question_id: metadata.question_id,
            question_type: metadata.question_type,
            part: metadata.part,
            question: metadata.question,
            choices: metadata.choices,
            model: provider,
            answer,
            status,
            timestamp,
          },
        ]);
      }
    }));

    if (!metadata) {
      setHistory(prev => [
        {
          id: crypto.randomUUID(),
          question: prompt,
          responses,
          timestamp,
        },
        ...prev,
      ]);
    }

    setIsProcessing(false);
    return responses;
  };

  const runSingleModelForRecord = async (record: BatchAnswerRecord) => {
    const prompt = buildQuestionPrompt(recordToQuestion(record));

    setIsProcessing(true);
    setCurrentResponses(prev => ({ ...prev, [record.model]: '' }));
    setLoadingStates(prev => ({ ...prev, [record.model]: true }));

    const answer = cleanModelAnswer(await fetchModelResponse(record.model, prompt));
    const status = answer.startsWith('Error:') ? 'error' : 'completed';
    const timestamp = new Date().toLocaleString();

    setCurrentResponses(prev => ({ ...prev, [record.model]: answer }));
    setLoadingStates(prev => ({ ...prev, [record.model]: false }));
    setBatchResults(prev => prev.map(item =>
      item.id === record.id
        ? { ...item, answer, status, timestamp }
        : item
    ));
    setIsProcessing(false);

    return status;
  };

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!question.trim() || isProcessing || progress.isRunning) return;
    await runPrompt(question);
  };

  const handleRunSelectedQuestion = async () => {
    if (!selectedQuestion || isProcessing || progress.isRunning) return;
    await runPrompt(buildQuestionPrompt(selectedQuestion), selectedQuestion);
  };

  const handleRunAllQuestions = async () => {
    if (questions.length === 0 || isProcessing || progress.isRunning) return;

    setBatchResults([]);
    let completedAnswers = 0;
    let failedAnswers = 0;

    setProgress({
      isRunning: true,
      currentIndex: 0,
      totalQuestions: questions.length,
      completedAnswers,
      failedAnswers,
      currentQuestionId: '',
    });

    for (const [index, item] of questions.entries()) {
      setProgress(prev => ({
        ...prev,
        currentIndex: index + 1,
        currentQuestionId: item.question_id,
      }));

      const responses = await runPrompt(buildQuestionPrompt(item), item);
      MODEL_PROVIDERS.forEach(provider => {
        if (responses[provider].startsWith('Error:')) {
          failedAnswers += 1;
        } else {
          completedAnswers += 1;
        }
      });

      setProgress(prev => ({
        ...prev,
        completedAnswers,
        failedAnswers,
      }));
    }

    setProgress(prev => ({
      ...prev,
      isRunning: false,
      currentQuestionId: '',
    }));
  };

  const handleRetryFailed = async () => {
    const failedRecords = batchResults.filter(record => record.status === 'error');
    if (failedRecords.length === 0 || isProcessing || progress.isRunning) return;

    let completedAnswers = 0;
    let failedAnswers = 0;

    setProgress({
      isRunning: true,
      currentIndex: 0,
      totalQuestions: failedRecords.length,
      completedAnswers,
      failedAnswers,
      currentQuestionId: '',
    });

    for (const [index, record] of failedRecords.entries()) {
      setProgress(prev => ({
        ...prev,
        currentIndex: index + 1,
        currentQuestionId: `${record.question_id} / ${record.model}`,
      }));

      const status = await runSingleModelForRecord(record);
      if (status === 'completed') {
        completedAnswers += 1;
      } else {
        failedAnswers += 1;
      }

      setProgress(prev => ({
        ...prev,
        completedAnswers,
        failedAnswers,
      }));
    }

    setProgress(prev => ({
      ...prev,
      isRunning: false,
      currentQuestionId: '',
    }));
  };

  const selectedPreview = selectedQuestion ? buildQuestionPrompt(selectedQuestion) : '';

  return (
    <div className="min-h-screen flex flex-col bg-slate-50">
      <header className="bg-white border-b border-gray-200 sticky top-0 z-10">
        <div className="max-w-7xl mx-auto px-4 h-16 flex items-center justify-between">
          <div>
            <h1 className="text-xl font-bold text-gray-900">D-SPARK Physiology Multi-LLM Benchmark</h1>
            <p className="text-xs text-gray-500 font-medium">35-question batch runner for GPT-4o, Gemini 3 Pro, and Claude Sonnet 4.5</p>
          </div>
          <div className="flex flex-wrap justify-end gap-3">
            <button
              onClick={() => exportBatchResultsToXLSX(batchResults)}
              disabled={batchResults.length === 0 || progress.isRunning}
              className="px-4 py-2 bg-emerald-600 hover:bg-emerald-700 disabled:bg-gray-300 text-white rounded-lg text-sm font-semibold transition-colors"
            >
              Export XLSX
            </button>
            <button
              onClick={() => exportBatchResultsToCSV(batchResults)}
              disabled={batchResults.length === 0 || progress.isRunning}
              className="px-4 py-2 bg-emerald-700 hover:bg-emerald-800 disabled:bg-gray-300 text-white rounded-lg text-sm font-semibold transition-colors"
            >
              Export CSV
            </button>
            <button
              onClick={() => exportEvaluationDocx(batchResults, { blinded: true })}
              disabled={batchResults.length === 0 || progress.isRunning}
              className="px-4 py-2 bg-indigo-600 hover:bg-indigo-700 disabled:bg-gray-300 text-white rounded-lg text-sm font-semibold transition-colors"
            >
              Word Blinded
            </button>
            <button
              onClick={() => exportEvaluationDocx(batchResults, { blinded: false })}
              disabled={batchResults.length === 0 || progress.isRunning}
              className="px-4 py-2 bg-indigo-700 hover:bg-indigo-800 disabled:bg-gray-300 text-white rounded-lg text-sm font-semibold transition-colors"
            >
              Word Named
            </button>
            <button
              onClick={() => exportToCSV(history)}
              disabled={history.length === 0}
              className="px-4 py-2 bg-gray-700 hover:bg-gray-800 disabled:bg-gray-300 text-white rounded-lg text-sm font-semibold transition-colors"
            >
              Export Manual CSV
            </button>
          </div>
        </div>
      </header>

      <main className="flex-1 max-w-7xl mx-auto w-full p-4 lg:p-8 space-y-6">
        <section className="bg-white rounded-xl shadow-sm border border-gray-200 p-6">
          <div className="flex flex-col lg:flex-row lg:items-center lg:justify-between gap-4">
            <div>
              <h2 className="text-lg font-bold text-gray-900">Question Set</h2>
              <p className="text-sm text-gray-500">
                Loaded {questions.length} questions. Batch target: {totalAnswers} model answers.
              </p>
              {questionLoadError && (
                <p className="text-sm text-red-600 mt-2">{questionLoadError}</p>
              )}
            </div>
            <div className="flex flex-wrap gap-3">
              <select
                value={partFilter}
                onChange={(e) => setPartFilter(e.target.value)}
                className="px-3 py-2 border border-gray-300 rounded-lg text-sm"
              >
                {parts.map(part => <option key={part} value={part}>{part}</option>)}
              </select>
              <select
                value={typeFilter}
                onChange={(e) => setTypeFilter(e.target.value)}
                className="px-3 py-2 border border-gray-300 rounded-lg text-sm"
              >
                {questionTypes.map(type => <option key={type} value={type}>{type}</option>)}
              </select>
              <button
                onClick={handleRunAllQuestions}
                disabled={questions.length === 0 || isProcessing || progress.isRunning}
                className="px-5 py-2 bg-blue-600 hover:bg-blue-700 disabled:bg-gray-300 text-white rounded-lg text-sm font-bold transition-colors"
              >
                Run All 35 Questions
              </button>
              <button
                onClick={handleRetryFailed}
                disabled={failedResultCount === 0 || isProcessing || progress.isRunning}
                className="px-5 py-2 bg-amber-600 hover:bg-amber-700 disabled:bg-gray-300 text-white rounded-lg text-sm font-bold transition-colors"
              >
                Retry Failed ({failedResultCount})
              </button>
            </div>
          </div>

          <div className="mt-5 grid grid-cols-1 lg:grid-cols-[360px_1fr] gap-5">
            <div className="border border-gray-200 rounded-lg overflow-hidden">
              <div className="px-4 py-3 bg-gray-50 border-b border-gray-200 text-sm font-bold text-gray-700">
                Questions ({filteredQuestions.length})
              </div>
              <div className="max-h-[420px] overflow-y-auto divide-y divide-gray-100">
                {filteredQuestions.map(item => (
                  <button
                    key={item.question_id}
                    onClick={() => setSelectedQuestionId(item.question_id)}
                    className={`w-full text-left px-4 py-3 hover:bg-blue-50 transition-colors ${
                      selectedQuestionId === item.question_id ? 'bg-blue-50' : 'bg-white'
                    }`}
                  >
                    <div className="flex items-center justify-between gap-2">
                      <span className="text-sm font-bold text-gray-900">{item.question_id}</span>
                      <span className="text-xs text-gray-500">{item.part} / {item.question_type}</span>
                    </div>
                    <p className="text-sm text-gray-700 mt-1 line-clamp-2">{item.question}</p>
                  </button>
                ))}
              </div>
            </div>

            <div className="border border-gray-200 rounded-lg p-4">
              <div className="flex items-start justify-between gap-4">
                <div>
                  <h3 className="text-base font-bold text-gray-900">
                    {selectedQuestion ? `${selectedQuestion.question_id} ${selectedQuestion.part} ${selectedQuestion.question_type}` : 'No question selected'}
                  </h3>
                  <p className="text-sm text-gray-500 mt-1">Selected question can be run before the full batch.</p>
                </div>
                <button
                  onClick={handleRunSelectedQuestion}
                  disabled={!selectedQuestion || isProcessing || progress.isRunning}
                  className="px-4 py-2 bg-indigo-600 hover:bg-indigo-700 disabled:bg-gray-300 text-white rounded-lg text-sm font-semibold transition-colors"
                >
                  Run Selected
                </button>
              </div>
              <pre className="mt-4 whitespace-pre-wrap text-sm leading-6 text-gray-800 bg-gray-50 border border-gray-200 rounded-lg p-4 max-h-[300px] overflow-y-auto">
                {selectedPreview || 'Waiting for questions...'}
              </pre>
            </div>
          </div>
        </section>

        <section className="bg-white rounded-xl shadow-sm border border-gray-200 p-6">
          <div className="flex flex-col lg:flex-row lg:items-center lg:justify-between gap-4">
            <div>
              <h2 className="text-lg font-bold text-gray-900">Batch Progress</h2>
              <p className="text-sm text-gray-500">
                {progress.isRunning
                  ? `Running ${progress.currentQuestionId} (${progress.currentIndex}/${progress.totalQuestions})`
                  : batchResults.length > 0
                    ? 'Batch or selected-question results are ready.'
                    : 'No batch run yet.'}
              </p>
            </div>
            <div className="grid grid-cols-3 gap-3 text-center">
              <div className="px-4 py-2 bg-gray-50 rounded-lg border border-gray-200">
                <div className="text-lg font-bold text-gray-900">{finishedAnswers}</div>
                <div className="text-xs text-gray-500">Finished</div>
              </div>
              <div className="px-4 py-2 bg-emerald-50 rounded-lg border border-emerald-100">
                <div className="text-lg font-bold text-emerald-700">{completedResultCount}</div>
                <div className="text-xs text-emerald-700">Completed</div>
              </div>
              <div className="px-4 py-2 bg-red-50 rounded-lg border border-red-100">
                <div className="text-lg font-bold text-red-700">{failedResultCount}</div>
                <div className="text-xs text-red-700">Failed</div>
              </div>
            </div>
          </div>
          <div className="mt-4 h-3 bg-gray-100 rounded-full overflow-hidden">
            <div
              className="h-full bg-blue-600 transition-all"
              style={{
                width: totalAnswers > 0 ? `${Math.min(100, (finishedAnswers / totalAnswers) * 100)}%` : '0%',
              }}
            />
          </div>
        </section>

        <section className="bg-white rounded-xl shadow-sm border border-gray-200 p-6">
          <form onSubmit={handleSubmit} className="space-y-4">
            <div className="flex flex-col gap-2">
              <label htmlFor="question" className="text-sm font-semibold text-gray-700">
                Manual Test Question
              </label>
              <textarea
                id="question"
                rows={3}
                placeholder="e.g., Explain the Frank-Starling mechanism for medical students."
                className="w-full p-4 border border-gray-300 rounded-lg focus:ring-2 focus:ring-blue-500 focus:border-blue-500 resize-none outline-none text-gray-800"
                value={question}
                onChange={(e) => setQuestion(e.target.value)}
              />
            </div>
            <div className="flex justify-end">
              <button
                type="submit"
                disabled={!question.trim() || isProcessing || progress.isRunning}
                className="px-6 py-3 bg-gray-900 hover:bg-black disabled:bg-gray-300 text-white font-bold rounded-lg transition-colors"
              >
                Analyze Manual Question
              </button>
            </div>
          </form>
        </section>

        <section className="grid grid-cols-1 md:grid-cols-3 gap-6">
          {MODEL_PROVIDERS.map((provider) => (
            <ComparisonCard
              key={provider}
              provider={provider}
              answer={currentResponses[provider]}
              isLoading={loadingStates[provider]}
            />
          ))}
        </section>

        {batchResults.length > 0 && (
          <section className="bg-white rounded-xl shadow-sm border border-gray-200 overflow-hidden">
            <div className="px-6 py-4 bg-gray-50 border-b border-gray-200 flex justify-between items-center">
              <h2 className="text-lg font-bold text-gray-800">Result Log ({batchResults.length})</h2>
              <span className="text-xs text-gray-500 uppercase font-bold">Long Format</span>
            </div>
            <div className="overflow-x-auto max-h-[420px]">
              <table className="w-full text-left text-sm">
                <thead className="bg-gray-50 text-gray-600 font-semibold uppercase text-xs sticky top-0">
                  <tr>
                    <th className="px-4 py-3">Question</th>
                    <th className="px-4 py-3">Part</th>
                    <th className="px-4 py-3">Model</th>
                    <th className="px-4 py-3">Blind Code</th>
                    <th className="px-4 py-3">Status</th>
                    <th className="px-4 py-3">Answer Preview</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-gray-100">
                  {batchResults.slice().reverse().map((record) => (
                    <tr key={record.id} className="hover:bg-gray-50 transition-colors">
                      <td className="px-4 py-3 font-medium text-gray-800 whitespace-nowrap">{record.question_id}</td>
                      <td className="px-4 py-3 text-gray-600 whitespace-nowrap">{record.part}</td>
                      <td className="px-4 py-3 text-gray-600 whitespace-nowrap">{record.model}</td>
                      <td className="px-4 py-3 text-gray-600 whitespace-nowrap">{getBlindedModelCode(record.model)}</td>
                      <td className={`px-4 py-3 font-semibold whitespace-nowrap ${
                        record.status === 'completed' ? 'text-emerald-700' : 'text-red-700'
                      }`}>
                        {record.status}
                      </td>
                      <td className="px-4 py-3 text-gray-700 max-w-xl truncate">{record.answer}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </section>
        )}
      </main>

      <footer className="bg-white border-t border-gray-200 py-6 mt-12">
        <div className="max-w-7xl mx-auto px-4 text-center">
          <p className="text-sm text-gray-500">
            Powered by GPT-4o, Gemini 3 Pro, and Claude Sonnet 4.5 for Physiology Research
          </p>
        </div>
      </footer>
    </div>
  );
};

export default App;
