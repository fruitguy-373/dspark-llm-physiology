
export enum ModelProvider {
  GPT4O = 'GPT-4o',
  GEMINI_PRO = 'Gemini 3 Pro',
  CLAUDE_SONNET = 'Claude Sonnet 4.5'
}

export const MODEL_PROVIDERS: ModelProvider[] = [
  ModelProvider.GPT4O,
  ModelProvider.GEMINI_PRO,
  ModelProvider.CLAUDE_SONNET,
];

export interface ModelResponse {
  id: string;
  question: string;
  provider: ModelProvider;
  answer: string;
  timestamp: string;
  status: 'pending' | 'completed' | 'error';
}

export interface ComparisonRecord {
  id: string;
  question: string;
  responses: Record<ModelProvider, string>;
  timestamp: string;
}

export interface ResearchQuestion {
  question_id: string;
  question_type: string;
  part: string;
  question: string;
  choices: string;
  source_file: string;
  source_values?: string;
}

export interface BatchAnswerRecord {
  id: string;
  run_number: number;
  question_id: string;
  question_type: string;
  part: string;
  question: string;
  choices: string;
  model: ModelProvider;
  answer: string;
  status: 'completed' | 'error';
  timestamp: string;
}

export interface BatchProgress {
  isRunning: boolean;
  currentIndex: number;
  totalQuestions: number;
  completedAnswers: number;
  failedAnswers: number;
  currentQuestionId: string;
}
