import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'bloc/chat_bloc.dart';
import 'models/chat_message.dart';
import 'widgets/chat_input.dart';
import 'widgets/message_list.dart';
import '../../core/theme/app_theme.dart';

class ChatScreen extends StatelessWidget {
  const ChatScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('flutter_chat_demo'),
        actions: [
          BlocSelector<ChatBloc, ChatState, bool>(
            selector: (state) => state.messages.isNotEmpty,
            builder: (context, hasMessages) => hasMessages
                ? IconButton(
                    icon: const Icon(Icons.delete_outline, size: 20),
                    tooltip: 'Clear conversation',
                    onPressed: () =>
                        context.read<ChatBloc>().add(ClearConversation()),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: BlocSelector<ChatBloc, ChatState,
                (List<ChatMessage>, ChatMessage?)>(
              selector: (state) => (state.messages, state.streamingMessage),
              builder: (context, data) {
                final (messages, streaming) = data;
                return MessageList(
                  messages: [...messages, if (streaming != null) streaming],
                );
              },
            ),
          ),
          BlocSelector<ChatBloc, ChatState, String?>(
            selector: (state) => state.error,
            builder: (context, error) {
              if (error == null) return const SizedBox.shrink();
              return _ErrorBanner(
                message: error,
                onRetry: () => context.read<ChatBloc>().add(RetryLastMessage()),
              );
            },
          ),
          BlocSelector<ChatBloc, ChatState, bool>(
            selector: (state) => state.isGenerating,
            builder: (context, isGenerating) => ChatInput(
              isGenerating: isGenerating,
              onSend: (text) => context.read<ChatBloc>().add(SendMessage(text)),
              onCancel: () => context.read<ChatBloc>().add(CancelGeneration()),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorBanner({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: AppTheme.errorColor.withValues(alpha: 0.1),
      child: Row(
        children: [
          const Icon(Icons.error_outline, size: 16, color: AppTheme.errorColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: AppTheme.errorColor, fontSize: 12),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton(
            onPressed: onRetry,
            child: const Text(
              'Retry',
              style: TextStyle(color: AppTheme.accent, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
