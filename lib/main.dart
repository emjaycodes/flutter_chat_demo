import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'core/theme/app_theme.dart';
import 'features/chat/bloc/chat_bloc.dart';
import 'features/chat/chat_screen.dart';
import 'features/chat/services/llm_provider.dart';
import 'features/chat/services/token_estimator.dart';

const _provider =
    String.fromEnvironment('LLM_PROVIDER', defaultValue: 'openai');
const _apiKey = String.fromEnvironment('LLM_API_KEY');
const _model = String.fromEnvironment('LLM_MODEL');

void main() {
  runApp(App(
    provider: LlmProvider.tryParse(_provider),
    apiKey: _apiKey,
    model: _model,
  ));
}

class App extends StatelessWidget {
  final LlmProvider? provider;
  final String apiKey;
  final String model;

  const App({
    required this.provider,
    required this.apiKey,
    this.model = '',
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'flutter_chat_demo',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      home: switch ((provider, apiKey)) {
        (null, _) => const _ConfigErrorScreen(
            'Unknown LLM_PROVIDER. Use openai or openrouter.',
          ),
        (_, '') => const _ConfigErrorScreen(
            'LLM_API_KEY is not set.\n\n'
            'flutter run --dart-define=LLM_API_KEY=your_key_here',
          ),
        (final provider?, _) => BlocProvider(
            create: (_) => ChatBloc(
              llm: provider.createClient(apiKey: apiKey, model: model),
              tokenEstimator: const TokenEstimator(),
              systemPrompt: 'You are a helpful assistant. Be concise.',
            ),
            child: const ChatScreen(),
          ),
      },
    );
  }
}

class _ConfigErrorScreen extends StatelessWidget {
  final String message;

  const _ConfigErrorScreen(this.message);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13),
          ),
        ),
      ),
    );
  }
}
