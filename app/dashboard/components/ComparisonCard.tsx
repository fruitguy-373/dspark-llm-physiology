
import React from 'react';
import { ModelProvider } from '../types';

interface ComparisonCardProps {
  provider: ModelProvider;
  answer: string;
  isLoading: boolean;
}

const ComparisonCard: React.FC<ComparisonCardProps> = ({ provider, answer, isLoading }) => {
  const getHeaderColor = () => {
    switch (provider) {
      case ModelProvider.GPT4O: return 'bg-purple-100 text-purple-700 border-purple-200';
      case ModelProvider.GEMINI_PRO: return 'bg-blue-100 text-blue-700 border-blue-200';
      case ModelProvider.CLAUDE_SONNET: return 'bg-orange-100 text-orange-700 border-orange-200';
      default: return 'bg-gray-100 text-gray-700 border-gray-200';
    }
  };

  return (
    <div className="flex flex-col h-full bg-white rounded-xl border border-gray-200 shadow-sm overflow-hidden transition-all hover:shadow-md">
      <div className={`px-4 py-2 text-xs font-bold uppercase tracking-wider border-b ${getHeaderColor()}`}>
        {provider}
      </div>
      <div className="flex-1 p-4 overflow-y-auto max-h-[400px]">
        {isLoading ? (
          <div className="flex flex-col space-y-3 animate-pulse">
            <div className="h-4 bg-gray-100 rounded w-3/4"></div>
            <div className="h-4 bg-gray-100 rounded w-full"></div>
            <div className="h-4 bg-gray-100 rounded w-5/6"></div>
          </div>
        ) : (
          <div className="prose prose-sm max-w-none text-gray-700 whitespace-pre-wrap leading-relaxed">
            {answer || <span className="text-gray-400 italic">Waiting for question...</span>}
          </div>
        )}
      </div>
    </div>
  );
};

export default ComparisonCard;
