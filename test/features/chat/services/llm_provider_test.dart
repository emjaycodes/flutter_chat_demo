import 'package:flutter_chat_demo/features/chat/services/llm_provider.dart';
import 'package:flutter_chat_demo/features/chat/services/openai_compatible_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses provider names case-insensitively and rejects unknown ones', () {
    expect(LlmProvider.tryParse('OpenRouter'), LlmProvider.openRouter);
    expect(LlmProvider.tryParse('openai'), LlmProvider.openAi);
    expect(LlmProvider.tryParse('open_router'), isNull);
  });

  test('openRouter with the default model targets OpenRouter without reasoning',
      () {
    final client = LlmProvider.openRouter.createClient(apiKey: 'k')
        as OpenAiCompatibleClient;

    expect(client.endpoint.host, 'openrouter.ai');
    expect(client.model, 'openai/gpt-6-luna');
    expect(client.extraBody, {'max_tokens': 2048, 'reasoning_effort': 'none'});
  });

  test('openAi with the default model targets OpenAI', () {
    final client =
        LlmProvider.openAi.createClient(apiKey: 'k') as OpenAiCompatibleClient;

    expect(client.endpoint.host, 'api.openai.com');
    expect(client.model, 'gpt-6-luna');
    expect(client.extraBody, {'reasoning_effort': 'none'});
  });

  test('a custom model drops reasoning_effort but keeps the token cap', () {
    final client = LlmProvider.openRouter.createClient(
      apiKey: 'k',
      model: 'anthropic/claude-sonnet-5.5',
    ) as OpenAiCompatibleClient;

    expect(client.model, 'anthropic/claude-sonnet-5.5');
    expect(client.extraBody, {'max_tokens': 2048});
  });
}
