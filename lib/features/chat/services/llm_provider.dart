import 'llm_client.dart';
import 'openai_compatible_client.dart';

enum LlmProvider {
  openAi,
  openRouter;

  static LlmProvider? tryParse(String value) =>
      switch (value.trim().toLowerCase()) {
        'openai' => LlmProvider.openAi,
        'openrouter' => LlmProvider.openRouter,
        _ => null,
      };

  String get defaultModel => switch (this) {
        LlmProvider.openAi => 'gpt-6-luna',
        LlmProvider.openRouter => 'openai/gpt-6-luna',
      };

  LlmClient createClient({required String apiKey, String? model}) {
    final resolvedModel = model == null || model.isEmpty ? defaultModel : model;
    final extraBody = {
      if (this == LlmProvider.openRouter) 'max_tokens': 2048,
      if (resolvedModel == defaultModel) 'reasoning_effort': 'none',
    };

    return switch (this) {
      LlmProvider.openAi => OpenAiCompatibleClient.openAi(
          apiKey: apiKey,
          model: resolvedModel,
          extraBody: extraBody,
        ),
      LlmProvider.openRouter => OpenAiCompatibleClient.openRouter(
          apiKey: apiKey,
          model: resolvedModel,
          extraBody: extraBody,
        ),
    };
  }
}
