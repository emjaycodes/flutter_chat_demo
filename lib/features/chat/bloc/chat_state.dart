part of 'chat_bloc.dart';

class ChatState extends Equatable {
  final List<ChatMessage> messages;
  final ChatMessage? streamingMessage;
  final bool isGenerating;
  final String? error;

  const ChatState({
    required this.messages,
    this.streamingMessage,
    required this.isGenerating,
    this.error,
  });

  factory ChatState.initial() => const ChatState(
        messages: [],
        isGenerating: false,
      );

  List<ChatMessage> get displayMessages => [
        ...messages,
        if (streamingMessage != null) streamingMessage!,
      ];

  List<ChatMessage> get apiHistory => messages
      .where((m) => m.isComplete && m.role != MessageRole.system)
      .toList();

  ChatState copyWith({
    List<ChatMessage>? messages,
    ChatMessage? streamingMessage,
    bool clearStreamingMessage = false,
    bool? isGenerating,
    String? error,
    bool clearError = false,
  }) =>
      ChatState(
        messages: messages ?? this.messages,
        streamingMessage: clearStreamingMessage
            ? null
            : streamingMessage ?? this.streamingMessage,
        isGenerating: isGenerating ?? this.isGenerating,
        error: clearError ? null : error ?? this.error,
      );

  @override
  List<Object?> get props => [
        messages,
        streamingMessage,
        isGenerating,
        error,
      ];
}
