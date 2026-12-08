import 'dart:async';

import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../models/chat_message.dart';
import '../services/llm_client.dart';
import '../services/token_estimator.dart';

part 'chat_event.dart';
part 'chat_state.dart';

class ChatBloc extends Bloc<ChatEvent, ChatState> {
  final LlmClient _llm;
  final TokenEstimator _tokenEstimator;
  final String systemPrompt;

  StreamSubscription<String>? _generationSubscription;

  static const int _tokenBudget = 3800;
  static const int _reserveTokens = 500;

  static const _uuid = Uuid();

  ChatBloc({
    required LlmClient llm,
    required TokenEstimator tokenEstimator,
    this.systemPrompt = 'You are a helpful assistant.',
  })  : _llm = llm,
        _tokenEstimator = tokenEstimator,
        super(ChatState.initial()) {
    on<SendMessage>(_onSendMessage);
    on<CancelGeneration>(_onCancelGeneration);
    on<RetryLastMessage>(_onRetryLastMessage);
    on<ClearConversation>(_onClearConversation);
    on<_GenerationEvent>(_onGenerationEvent, transformer: sequential());
  }

  void _onGenerationEvent(_GenerationEvent event, Emitter<ChatState> emit) {
    if (!_isActive(event.generationId)) return;
    switch (event) {
      case _StreamChunkReceived():
        _onChunk(event, emit);
      case _StreamCompleted():
        _onCompleted(event, emit);
      case _StreamFailed():
        _onFailed(event, emit);
    }
  }

  void _onSendMessage(SendMessage event, Emitter<ChatState> emit) {
    final content = event.content.trim();
    if (state.isGenerating || content.isEmpty) return;

    final userMessage = ChatMessage(
      id: _uuid.v4(),
      role: MessageRole.user,
      content: content,
      status: MessageStatus.complete,
      createdAt: DateTime.now(),
      estimatedTokens: _tokenEstimator.estimate(content),
    );

    _startGeneration(emit, [...state.messages, userMessage]);
  }

  void _onRetryLastMessage(RetryLastMessage event, Emitter<ChatState> emit) {
    if (state.isGenerating) return;

    final lastUserIndex =
        state.messages.lastIndexWhere((m) => m.role == MessageRole.user);
    if (lastUserIndex == -1) return;

    _startGeneration(emit, state.messages.sublist(0, lastUserIndex + 1));
  }

  void _startGeneration(Emitter<ChatState> emit, List<ChatMessage> messages) {
    final next = state.copyWith(messages: messages);
    final payload = _trimToTokenBudget(next.apiHistory);

    final streamingMessage = ChatMessage(
      id: _uuid.v4(),
      role: MessageRole.assistant,
      content: '',
      status: MessageStatus.streaming,
      createdAt: DateTime.now(),
    );
    final generationId = streamingMessage.id;

    emit(next.copyWith(
      streamingMessage: streamingMessage,
      isGenerating: true,
      clearError: true,
    ));

    _generationSubscription =
        _llm.stream(messages: payload, systemPrompt: systemPrompt).listen(
              (chunk) => add(_StreamChunkReceived(generationId, chunk)),
              onDone: () => add(_StreamCompleted(generationId)),
              onError: (Object error) =>
                  add(_StreamFailed(generationId, _describeError(error))),
              cancelOnError: true,
            );
  }

  bool _isActive(String generationId) =>
      state.streamingMessage?.id == generationId;

  void _onChunk(_StreamChunkReceived event, Emitter<ChatState> emit) {
    final current = state.streamingMessage!;

    emit(state.copyWith(
      streamingMessage:
          current.copyWith(content: current.content + event.chunk),
    ));
  }

  void _onCompleted(_StreamCompleted event, Emitter<ChatState> emit) {
    final completed = state.streamingMessage!;
    _generationSubscription = null;

    final finalMessage = completed.copyWith(
      status: MessageStatus.complete,
      estimatedTokens: _tokenEstimator.estimate(completed.content),
    );

    emit(state.copyWith(
      messages: [...state.messages, finalMessage],
      clearStreamingMessage: true,
      isGenerating: false,
    ));
  }

  void _onFailed(_StreamFailed event, Emitter<ChatState> emit) {
    final failed = state.streamingMessage!;
    _generationSubscription = null;

    emit(state.copyWith(
      messages: [
        ...state.messages,
        failed.copyWith(status: MessageStatus.error),
      ],
      clearStreamingMessage: true,
      isGenerating: false,
      error: event.message,
    ));
  }

  void _onCancelGeneration(CancelGeneration event, Emitter<ChatState> emit) {
    if (!state.isGenerating) return;
    _stopActiveGeneration();

    final partial = state.streamingMessage;

    emit(state.copyWith(
      messages: partial != null && partial.content.isNotEmpty
          ? [
              ...state.messages,
              partial.copyWith(status: MessageStatus.cancelled)
            ]
          : state.messages,
      clearStreamingMessage: true,
      isGenerating: false,
    ));
  }

  void _onClearConversation(ClearConversation event, Emitter<ChatState> emit) {
    _stopActiveGeneration();
    emit(ChatState.initial());
  }

  void _stopActiveGeneration() {
    final subscription = _generationSubscription;
    if (subscription == null) return;
    _generationSubscription = null;
    _llm.cancel();
    subscription.cancel().ignore();
  }

  List<ChatMessage> _trimToTokenBudget(List<ChatMessage> messages) {
    const available = _tokenBudget - _reserveTokens;
    var total = _tokenEstimator.estimate(systemPrompt);
    final kept = <ChatMessage>[];

    for (final message in messages.reversed) {
      final tokens = _tokensFor(message);
      if (total + tokens > available && kept.isNotEmpty) break;
      total += tokens;
      kept.insert(0, message);
    }

    return kept;
  }

  int _tokensFor(ChatMessage message) =>
      message.estimatedTokens ?? _tokenEstimator.estimate(message.content);

  String _describeError(Object error) =>
      error is LlmException ? error.message : error.toString();

  @override
  Future<void> close() {
    _stopActiveGeneration();
    return super.close();
  }
}
