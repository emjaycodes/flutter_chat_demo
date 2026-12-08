import 'dart:async';
import 'dart:convert';

import 'package:flutter_chat_demo/features/chat/services/llm_client.dart';
import 'package:flutter_chat_demo/features/chat/services/openai_compatible_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String _event(String content) => 'data: ${jsonEncode({
          'choices': [
            {
              'delta': {'content': content},
            },
          ],
        })}\n\n';

OpenAiCompatibleClient _serviceReturning(
  Stream<List<int>> body, {
  int status = 200,
}) =>
    OpenAiCompatibleClient.openRouter(
      apiKey: 'test',
      model: 'test-model',
      clientFactory: () => MockClient.streaming(
        (request, _) async => http.StreamedResponse(body, status),
      ),
    );

void main() {
  test('parses events split across network chunks', () async {
    final raw = '${_event('Hello')}${_event(' world')}data: [DONE]\n\n';
    final bytes = utf8.encode(raw);
    final chunks = [
      for (var i = 0; i < bytes.length; i += 7)
        bytes.sublist(i, i + 7 > bytes.length ? bytes.length : i + 7),
    ];

    final service = _serviceReturning(Stream.fromIterable(chunks));
    final output =
        await service.stream(messages: [], systemPrompt: 's').toList();

    expect(output.join(), 'Hello world');
  });

  test('surfaces the API error message on a non-200 response', () async {
    final body = utf8.encode(jsonEncode({
      'error': {'message': 'Invalid API key'},
    }));
    final service = _serviceReturning(Stream.value(body), status: 401);

    expect(
      service.stream(messages: [], systemPrompt: 's').toList(),
      throwsA(isA<LlmException>().having(
        (e) => e.message,
        'message',
        'API error 401: Invalid API key',
      )),
    );
  });

  test('skips SSE comment lines such as keep-alives', () async {
    final raw = ': OPENROUTER PROCESSING\n\n${_event('Hi')}data: [DONE]\n\n';
    final service = _serviceReturning(Stream.value(utf8.encode(raw)));

    final output =
        await service.stream(messages: [], systemPrompt: 's').toList();

    expect(output, ['Hi']);
  });

  test('turns a mid-stream error chunk into an exception', () async {
    final errorChunk = 'data: ${jsonEncode({
          'error': {'code': 502, 'message': 'Provider disconnected'},
          'choices': [
            {
              'delta': {'content': ''},
              'finish_reason': 'error',
            },
          ],
        })}\n\n';
    final raw = '${_event('Partial')}$errorChunk';
    final service = _serviceReturning(Stream.value(utf8.encode(raw)));
    final received = <String>[];

    await expectLater(
      service.stream(messages: [], systemPrompt: 's').forEach(received.add),
      throwsA(isA<LlmException>().having(
        (e) => e.message,
        'message',
        'Provider disconnected',
      )),
    );
    expect(received, ['Partial']);
  });

  test('sends the model and extra body fields', () async {
    late Map<String, dynamic> sent;
    final service = OpenAiCompatibleClient.openAi(
      apiKey: 'test',
      model: 'gpt-6-luna',
      extraBody: const {'reasoning_effort': 'none'},
      clientFactory: () => MockClient.streaming((request, bodyStream) async {
        sent = jsonDecode(await utf8.decodeStream(bodyStream))
            as Map<String, dynamic>;
        return http.StreamedResponse(
          Stream.value(utf8.encode('data: [DONE]\n\n')),
          200,
        );
      }),
    );

    await service.stream(messages: [], systemPrompt: 's').toList();

    expect(sent['model'], 'gpt-6-luna');
    expect(sent['reasoning_effort'], 'none');
    expect(sent['stream'], isTrue);
  });

  test('cancel before the first byte closes the request without hanging',
      () async {
    final closed = Completer<void>();
    final service = OpenAiCompatibleClient.openAi(
      apiKey: 'test',
      model: 'test-model',
      clientFactory: () => _HangingClient(closed),
    );

    final subscription = service.stream(
        messages: [], systemPrompt: 's').listen((_) {}, onError: (_) {});
    await Future<void>.delayed(Duration.zero);

    service.cancel();

    await closed.future.timeout(const Duration(seconds: 1));
    await subscription
        .cancel()
        .then((_) {}, onError: (_) {})
        .timeout(const Duration(seconds: 1));
  });
}

class _HangingClient extends http.BaseClient {
  final Completer<void> closed;
  final _response = Completer<http.StreamedResponse>();

  _HangingClient(this.closed);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      _response.future;

  @override
  void close() {
    if (!closed.isCompleted) closed.complete();
    if (!_response.isCompleted) {
      _response.completeError(http.ClientException('closed'));
    }
  }
}
