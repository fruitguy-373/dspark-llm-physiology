import { ModelProvider } from '../types';

interface ModelResponsePayload {
  provider: ModelProvider;
  answer: string;
}

export const fetchModelResponse = async (
  provider: ModelProvider,
  question: string,
): Promise<string> => {
  try {
    const response = await fetch('/api/model-response', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ provider, question }),
    });

    const payload = await response.json() as Partial<ModelResponsePayload> & { error?: string };

    if (!response.ok) {
      return `Error: ${payload.error || response.statusText}`;
    }

    return payload.answer || 'No response received.';
  } catch (error) {
    return `Error: ${error instanceof Error ? error.message : 'Unknown error'}`;
  }
};
