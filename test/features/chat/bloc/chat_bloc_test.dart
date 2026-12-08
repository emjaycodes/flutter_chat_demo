import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_chat_demo/features/chat/bloc/chat_bloc.dart';
import 'package:flutter_chat_demo/features/chat/models/chat_message.dart';
import 'package:flutter_chat_demo/features/chat/services/llm_client.dart';
import 'package:flutter_chat_demo/features/chat/services/token_estimator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockLlmClient extends Mock implements LlmClient {}

void main() {
  late MockLlmClient llm;
  late List<List<ChatMessage>> payloads;

  setUpAll(() => registerFallbackValue(<ChatMessage>[]));

  setUp(() {
    llm = MockLlmClient();
    payloads = [];
    when(() => llm.cancel()).thenReturn(null);
  });

  void stubStream(Stream<String> Function() build) {
    when(() => llm.stream(
          messages: any(named: 'messages'),
          systemPrompt: any(named: 'systemPrompt'),
        )).thenAnswer((invocation) {
      payloads.add(List.of(
        invocation.namedArguments[#messages] as List<ChatMessage>,
      ));
      return build();
    });
  }

  ChatBloc buildBloc() =>
      ChatBloc(llm: llm, tokenEstimator: const TokenEstimator());

  group('streaming', () {
    blocTest<ChatBloc, ChatState>(
      'accumulates chunks and promotes the reply to messages on completion',
      setUp: () => stubStream(() => Stream.fromIterable(['Hel', 'lo', '!'])),
      build: buildBloc,
      act: (bloc) => bloc.add(SendMessage('Hi')),
      wait: Duration.zero,
      verify: (bloc) {
        final messages = bloc.state.messages;
        expect(messages.map((m) => m.content), ['Hi', 'Hello!']);
        expect(messages.last.status, MessageStatus.complete);
        expect(bloc.state.streamingMessage, isNull);
        expect(bloc.state.isGenerating, isFalse);
      },
    );

    blocTest<ChatBloc, ChatState>(
      'a second send while generating starts no second request',
      setUp: () => stubStream(() => StreamController<String>().stream),
      build: buildBloc,
      act: (bloc) => bloc
        ..add(SendMessage('Hi'))
        ..add(SendMessage('Hi')),
      wait: Duration.zero,
      verify: (bloc) {
        expect(payloads, hasLength(1));
        expect(bloc.state.messages.map((m) => m.content), ['Hi']);
      },
    );

    blocTest<ChatBloc, ChatState>(
      'ignores empty input',
      build: buildBloc,
      act: (bloc) => bloc.add(SendMessage('   ')),
      expect: () => <ChatState>[],
    );
  });

  group('cancellation', () {
    late StreamController<String> controller;

    blocTest<ChatBloc, ChatState>(
      'keeps partial content as a cancelled message outside the API history',
      setUp: () {
        controller = StreamController<String>();
        stubStream(() => controller.stream);
      },
      build: buildBloc,
      act: (bloc) async {
        bloc.add(SendMessage('Hi'));
        await Future<void>.delayed(Duration.zero);
        controller.add('Partial');
        await Future<void>.delayed(Duration.zero);
        bloc.add(CancelGeneration());
        await Future<void>.delayed(Duration.zero);
      },
      wait: Duration.zero,
      verify: (bloc) {
        final last = bloc.state.messages.last;
        expect(last.content, 'Partial');
        expect(last.status, MessageStatus.cancelled);
        expect(bloc.state.isGenerating, isFalse);
        expect(bloc.state.apiHistory.map((m) => m.content), ['Hi']);
        expect(controller.hasListener, isFalse);
        verify(() => llm.cancel()).called(1);
      },
    );
  });

  group('failure and retry', () {
    var attempt = 0;

    blocTest<ChatBloc, ChatState>(
      'records an error message, and retry resends without duplicating the user turn',
      setUp: () {
        attempt = 0;
        stubStream(() {
          attempt++;
          return attempt == 1
              ? Stream.error(const LlmException('API error 500'))
              : Stream.value('Recovered');
        });
      },
      build: buildBloc,
      act: (bloc) async {
        bloc.add(SendMessage('Hi'));
        await Future<void>.delayed(Duration.zero);
        expect(bloc.state.error, 'API error 500');
        expect(bloc.state.messages.last.status, MessageStatus.error);
        bloc.add(RetryLastMessage());
      },
      wait: Duration.zero,
      verify: (bloc) {
        expect(
          bloc.state.messages.map((m) => (m.role, m.content)),
          [(MessageRole.user, 'Hi'), (MessageRole.assistant, 'Recovered')],
        );
        expect(bloc.state.error, isNull);
        expect(payloads.last.map((m) => m.content), ['Hi']);
      },
    );

    blocTest<ChatBloc, ChatState>(
      'retry with no user message does nothing',
      build: buildBloc,
      act: (bloc) => bloc.add(RetryLastMessage()),
      expect: () => <ChatState>[],
    );
  });

  group('history trimming', () {
    blocTest<ChatBloc, ChatState>(
      'trims the API payload but keeps every message on screen',
      setUp: () => stubStream(() => Stream.value('ok')),
      build: buildBloc,
      act: (bloc) async {
        final long = 'x' * 4000;
        for (var i = 0; i < 4; i++) {
          bloc.add(SendMessage('$i$long'));
          await Future<void>.delayed(Duration.zero);
        }
      },
      wait: Duration.zero,
      verify: (bloc) {
        expect(bloc.state.messages, hasLength(8));
        expect(payloads.last.length, lessThan(bloc.state.apiHistory.length));
        expect(payloads.last.last.content, startsWith('3'));
      },
    );
  });
}
