import '../models/chat_message.dart';

abstract interface class LlmClient {
  Stream<String> stream({
    required List<ChatMessage> messages,
    required String systemPrompt,
  });

  void cancel();
}

class LlmException implements Exception {
  final String message;
  const LlmException(this.message);

  @override
  String toString() => 'LlmException: $message';
}
