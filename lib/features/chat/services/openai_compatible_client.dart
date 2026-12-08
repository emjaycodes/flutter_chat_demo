import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/chat_message.dart';
import 'llm_client.dart';

class OpenAiCompatibleClient implements LlmClient {
  final Uri endpoint;
  final String apiKey;
  final String model;
  final Map<String, String> headers;
  final Map<String, Object?> extraBody;
  final http.Client Function() _clientFactory;

  http.Client? _activeClient;

  OpenAiCompatibleClient({
    required this.endpoint,
    required this.apiKey,
    required this.model,
    this.headers = const {},
    this.extraBody = const {},
    http.Client Function()? clientFactory,
  }) : _clientFactory = clientFactory ?? http.Client.new;

  factory OpenAiCompatibleClient.openAi({
    required String apiKey,
    required String model,
    Map<String, Object?> extraBody = const {},
    http.Client Function()? clientFactory,
  }) =>
      OpenAiCompatibleClient(
        endpoint: Uri.parse('https://api.openai.com/v1/chat/completions'),
        apiKey: apiKey,
        model: model,
        extraBody: extraBody,
        clientFactory: clientFactory,
      );

  factory OpenAiCompatibleClient.openRouter({
    required String apiKey,
    required String model,
    Map<String, Object?> extraBody = const {},
    http.Client Function()? clientFactory,
  }) =>
      OpenAiCompatibleClient(
        endpoint: Uri.parse('https://openrouter.ai/api/v1/chat/completions'),
        apiKey: apiKey,
        model: model,
        extraBody: extraBody,
        clientFactory: clientFactory,
      );

  @override
  Stream<String> stream({
    required List<ChatMessage> messages,
    required String systemPrompt,
  }) async* {
    final client = _clientFactory();
    _activeClient = client;

    final request = http.Request('POST', endpoint)
      ..headers.addAll({
        'Authorization': 'Bearer $apiKey',
        'Content-Type': 'application/json',
        'Accept': 'text/event-stream',
        ...headers,
      })
      ..body = jsonEncode({
        ...extraBody,
        'model': model,
        'stream': true,
        'messages': [
          {'role': 'system', 'content': systemPrompt},
          ...messages.map((m) => m.toApiMap()),
        ],
      });

    try {
      final response = await client.send(request);

      if (response.statusCode != 200) {
        final body = await response.stream.bytesToString();
        throw LlmException(_httpErrorMessage(response.statusCode, body));
      }

      final lines = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter());

      await for (final line in lines) {
        if (!line.startsWith('data:')) continue;

        final data = line.substring(5).trim();
        if (data == '[DONE]') return;

        final delta = _contentDelta(data);
        if (delta != null && delta.isNotEmpty) yield delta;
      }
    } finally {
      if (identical(_activeClient, client)) _activeClient = null;
      client.close();
    }
  }

  @override
  void cancel() {
    _activeClient?.close();
    _activeClient = null;
  }

  String? _contentDelta(String data) {
    final json = jsonDecode(data) as Map<String, dynamic>;

    final error = json['error'];
    if (error is Map<String, dynamic>) {
      throw LlmException(_describe(error, fallback: 'Stream failed'));
    }

    final choices = json['choices'] as List<dynamic>?;
    if (choices == null || choices.isEmpty) return null;
    final delta = (choices.first as Map<String, dynamic>)['delta'];
    if (delta is! Map<String, dynamic>) return null;
    return delta['content'] as String?;
  }

  String _httpErrorMessage(int statusCode, String body) {
    try {
      final error = (jsonDecode(body) as Map<String, dynamic>)['error'];
      if (error is Map<String, dynamic>) {
        return 'API error $statusCode: ${_describe(error, fallback: 'request failed')}';
      }
    } on FormatException {
      return 'API error $statusCode';
    }
    return 'API error $statusCode';
  }

  String _describe(Map<String, dynamic> error, {required String fallback}) {
    final message = error['message'];
    return message is String && message.isNotEmpty ? message : fallback;
  }
}
