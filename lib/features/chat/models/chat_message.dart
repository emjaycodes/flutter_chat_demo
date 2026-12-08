import 'package:equatable/equatable.dart';

enum MessageRole { user, assistant, system }

enum MessageStatus { complete, streaming, cancelled, error }

class ChatMessage extends Equatable {
  final String id;
  final MessageRole role;
  final String content;
  final MessageStatus status;
  final DateTime createdAt;
  final int? estimatedTokens;

  const ChatMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.status,
    required this.createdAt,
    this.estimatedTokens,
  });

  bool get isComplete => status == MessageStatus.complete;
  bool get isStreaming => status == MessageStatus.streaming;
  bool get isCancelled => status == MessageStatus.cancelled;
  bool get isError => status == MessageStatus.error;
  bool get isUser => role == MessageRole.user;
  bool get isAssistant => role == MessageRole.assistant;

  ChatMessage copyWith({
    String? content,
    MessageStatus? status,
    int? estimatedTokens,
  }) =>
      ChatMessage(
        id: id,
        role: role,
        content: content ?? this.content,
        status: status ?? this.status,
        createdAt: createdAt,
        estimatedTokens: estimatedTokens ?? this.estimatedTokens,
      );

  Map<String, dynamic> toApiMap() => {
        'role': role == MessageRole.user ? 'user' : 'assistant',
        'content': content,
      };

  @override
  List<Object?> get props => [id, role, content, status, estimatedTokens];
}
