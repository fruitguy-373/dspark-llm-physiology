import path from 'path';
import fs from 'fs';
import { defineConfig, loadEnv } from 'vite';
import react from '@vitejs/plugin-react';

type Provider = 'GPT-4o' | 'Gemini 3 Pro' | 'Claude Sonnet 4.5';
type QuestionRow = Record<string, string>;

const MODEL_IDS: Record<Provider, string> = {
  'GPT-4o': 'gpt-4o',
  'Gemini 3 Pro': 'gemini-3-pro-preview',
  'Claude Sonnet 4.5': 'claude-sonnet-4-5-20250929',
};

const readRequestBody = async (req: import('http').IncomingMessage): Promise<string> =>
  new Promise((resolve, reject) => {
    let body = '';
    req.on('data', chunk => {
      body += chunk;
    });
    req.on('end', () => resolve(body));
    req.on('error', reject);
  });

const sendJson = (
  res: import('http').ServerResponse,
  statusCode: number,
  payload: unknown,
) => {
  res.statusCode = statusCode;
  res.setHeader('Content-Type', 'application/json; charset=utf-8');
  res.end(JSON.stringify(payload));
};

const parseCSV = (input: string): string[][] => {
  const rows: string[][] = [];
  let row: string[] = [];
  let field = '';
  let inQuotes = false;

  for (let i = 0; i < input.length; i += 1) {
    const char = input[i];
    const next = input[i + 1];

    if (char === '"' && inQuotes && next === '"') {
      field += '"';
      i += 1;
    } else if (char === '"') {
      inQuotes = !inQuotes;
    } else if (char === ',' && !inQuotes) {
      row.push(field);
      field = '';
    } else if ((char === '\n' || char === '\r') && !inQuotes) {
      if (char === '\r' && next === '\n') i += 1;
      row.push(field);
      if (row.some(cell => cell.trim())) rows.push(row);
      row = [];
      field = '';
    } else {
      field += char;
    }
  }

  row.push(field);
  if (row.some(cell => cell.trim())) rows.push(row);
  return rows;
};

const parseQuestionCSV = (input: string): QuestionRow[] => {
  const cleanInput = input.replace(/^\uFEFF/, '');
  const [headers = [], ...rows] = parseCSV(cleanInput);
  return rows.map(row => Object.fromEntries(
    headers.map((header, index) => [header, row[index] || '']),
  ));
};

export default defineConfig(({ mode }) => {
    const env = loadEnv(mode, '.', '');
    const promptPath = path.resolve(__dirname, '..', 'data', 'prompt_extracted.txt');
    const questionPath = path.resolve(__dirname, '..', 'data', 'questions_master.csv');
    const systemPrompt = fs.existsSync(promptPath)
      ? fs.readFileSync(promptPath, 'utf-8')
      : 'You are an expert medical physiology professor. Answer accurately and clearly for Korean medical students.';

    const callOpenAI = async (question: string) => {
      if (!env.OPENAI_API_KEY) throw new Error('OPENAI_API_KEY is missing.');
      const response = await fetch('https://api.openai.com/v1/chat/completions', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${env.OPENAI_API_KEY}`,
        },
        body: JSON.stringify({
          model: MODEL_IDS['GPT-4o'],
          temperature: 0.2,
          max_tokens: 4096,
          messages: [
            { role: 'system', content: systemPrompt },
            { role: 'user', content: question },
          ],
        }),
      });
      const json = await response.json();
      if (!response.ok) throw new Error(json.error?.message || response.statusText);
      return json.choices?.[0]?.message?.content || '';
    };

    const callGemini = async (question: string) => {
      if (!env.GEMINI_API_KEY) throw new Error('GEMINI_API_KEY is missing.');
      const response = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/${MODEL_IDS['Gemini 3 Pro']}:generateContent?key=${env.GEMINI_API_KEY}`,
        {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            systemInstruction: {
              parts: [{ text: systemPrompt }],
            },
            contents: [
              {
                role: 'user',
                parts: [{ text: question }],
              },
            ],
            generationConfig: {
              temperature: 0.2,
              maxOutputTokens: 4096,
            },
          }),
        },
      );
      const json = await response.json();
      if (!response.ok) throw new Error(json.error?.message || response.statusText);
      return json.candidates?.[0]?.content?.parts?.map((part: { text?: string }) => part.text || '').join('') || '';
    };

    const callAnthropic = async (question: string) => {
      if (!env.ANTHROPIC_API_KEY) throw new Error('ANTHROPIC_API_KEY is missing.');
      const response = await fetch('https://api.anthropic.com/v1/messages', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'x-api-key': env.ANTHROPIC_API_KEY,
          'anthropic-version': '2023-06-01',
        },
        body: JSON.stringify({
          model: MODEL_IDS['Claude Sonnet 4.5'],
          temperature: 0.2,
          max_tokens: 4096,
          system: systemPrompt,
          messages: [
            { role: 'user', content: question },
          ],
        }),
      });
      const json = await response.json();
      if (!response.ok) throw new Error(json.error?.message || response.statusText);
      return json.content?.map((part: { text?: string }) => part.text || '').join('') || '';
    };

    return {
      server: {
        port: 3000,
        host: '0.0.0.0',
      },
      plugins: [
        react(),
        {
          name: 'model-api-proxy',
          configureServer(server) {
            server.middlewares.use('/api/model-response', async (req, res) => {
              if (req.method !== 'POST') {
                sendJson(res, 405, { error: 'Method not allowed.' });
                return;
              }

              try {
                const body = JSON.parse(await readRequestBody(req)) as {
                  provider?: Provider;
                  question?: string;
                };

                if (!body.provider || !body.question?.trim()) {
                  sendJson(res, 400, { error: 'provider and question are required.' });
                  return;
                }

                let answer = '';
                if (body.provider === 'GPT-4o') {
                  answer = await callOpenAI(body.question);
                } else if (body.provider === 'Gemini 3 Pro') {
                  answer = await callGemini(body.question);
                } else if (body.provider === 'Claude Sonnet 4.5') {
                  answer = await callAnthropic(body.question);
                } else {
                  sendJson(res, 400, { error: `Unsupported provider: ${body.provider}` });
                  return;
                }

                sendJson(res, 200, { provider: body.provider, answer });
              } catch (error) {
                sendJson(res, 500, {
                  error: error instanceof Error ? error.message : 'Unknown model API error.',
                });
              }
            });

            server.middlewares.use('/api/questions', async (req, res) => {
              if (req.method !== 'GET') {
                sendJson(res, 405, { error: 'Method not allowed.' });
                return;
              }

              try {
                if (!fs.existsSync(questionPath)) {
                  sendJson(res, 404, { error: 'questions_master.csv was not found.' });
                  return;
                }

                const csv = fs.readFileSync(questionPath, 'utf-8');
                sendJson(res, 200, { questions: parseQuestionCSV(csv) });
              } catch (error) {
                sendJson(res, 500, {
                  error: error instanceof Error ? error.message : 'Unknown question loading error.',
                });
              }
            });
          },
        },
      ],
      resolve: {
        alias: {
          '@': path.resolve(__dirname, '.'),
        }
      }
    };
});
