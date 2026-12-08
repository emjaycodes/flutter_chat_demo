part of 'chat_bloc.dart';

sealed class ChatEvent {}

final class SendMessage extends ChatEvent {
  final String content;
  SendMessage(this.content);
}

final class CancelGeneration extends ChatEvent {}

final class RetryLastMessage extends ChatEvent {}

final class ClearConversation extends ChatEvent {}

sealed class _GenerationEvent extends ChatEvent {
  final String generationId;
  _GenerationEvent(this.generationId);
}

final class _StreamChunkReceived extends _GenerationEvent {
  final String chunk;
  _StreamChunkReceived(super.generationId, this.chunk);
}

final class _StreamCompleted extends _GenerationEvent {
  _StreamCompleted(super.generationId);
}

final class _StreamFailed extends _GenerationEvent {
  final String message;
  _StreamFailed(super.generationId, this.message);
}
