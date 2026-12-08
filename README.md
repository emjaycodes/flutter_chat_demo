# flutter_chat_demo

A multi-turn AI chat in Flutter built on BLoC, with streaming, cancellation, retry and history trimming. It is the companion demo for the article [Building Multi-Turn AI Chat in Flutter: A BLoC Architecture Guide](https://jaycodes1.hashnode.dev/multi-turn-ai-chat-flutter-bloc).

## What this demonstrates

- Multi-turn conversation with history sent to the API on every request
- Token-by-token streaming over SSE
- The in-progress response as its own state field, not a list item
- Separate display state and API payload
- Mid-stream cancellation that keeps the partial response
- History trimming that shortens the request payload, never the visible chat
- Errors kept in the conversation, with retry that does not duplicate the user turn
- `BlocSelector`-scoped rebuilds

## Architecture

See [architecture.md](./architecture.md) for the data flow.

```
lib/
├── main.dart
├── core/
│   ├── theme/app_theme.dart
│   └── utils/extensions.dart
└── features/chat/
    ├── chat_screen.dart
    ├── bloc/
    │   ├── chat_bloc.dart
    │   ├── chat_event.dart        (part of chat_bloc.dart)
    │   └── chat_state.dart        (part of chat_bloc.dart)
    ├── models/chat_message.dart
    ├── services/
    │   ├── llm_client.dart              (the interface the bloc depends on)
    │   ├── openai_compatible_client.dart
    │   ├── llm_provider.dart            (picks a client from config)
    │   └── token_estimator.dart
    └── widgets/
        ├── chat_input.dart
        ├── message_bubble.dart
        └── message_list.dart
test/features/chat/
    ├── bloc/chat_bloc_test.dart
    └── services/openai_compatible_client_test.dart
```

## Setup

```bash
git clone https://github.com/emjaycodes/flutter_chat_demo.git
cd flutter_chat_demo
flutter pub get
flutter run --dart-define=LLM_API_KEY=your_key_here
```

That uses OpenAI. To use [OpenRouter](https://openrouter.ai) instead, and through it any model it hosts:

```bash
flutter run \
  --dart-define=LLM_PROVIDER=openrouter \
  --dart-define=LLM_API_KEY=your_openrouter_key \
  --dart-define=LLM_MODEL=anthropic/claude-sonnet-5.5
```

| Define | Values | Default |
|---|---|---|
| `LLM_PROVIDER` | `openai`, `openrouter` | `openai` |
| `LLM_API_KEY` | key for that provider | none, required |
| `LLM_MODEL` | any model id the provider accepts | `gpt-6-luna` on OpenAI, `openai/gpt-6-luna` on OpenRouter |

With the default model the request also sends `reasoning_effort: none`, so tokens start streaming without a reasoning pause. On OpenRouter every request also sets `max_tokens: 2048`. OpenRouter checks the requested output against your credit balance before generating ([example 402](https://openrouter.ai/blog/tutorials/llm-cost-per-customer/)), and without a cap a Claude Sonnet 5.5 request in testing reserved 65,536 tokens and failed with a 402 on a low-balance key. A custom `LLM_MODEL` gets no other extra parameters. Models that always reason before answering, like Claude Sonnet 5.5, pause before the first token. Without a key, the app opens on a screen telling you how to pass one.

### About the API key

`--dart-define` keeps the key out of source control, but not out of the app. A release APK built with a dummy key has it in plain text in `lib/arm64-v8a/libapp.so` (`strings` finds it), with or without `--obfuscate`, which [only renames symbols](https://docs.flutter.dev/deployment/obfuscate). That is fine for running this demo locally. Do not ship an app this way: put the model call behind your own backend (a Supabase Edge Function or similar) and have the app call that.

## Tests

```bash
flutter test
```

The bloc tests mock the `LlmClient` interface. The client tests use `MockClient` from `package:http/testing`, so no API key or network access is needed. They cover chunk accumulation, a double-tapped send starting only one request, cancellation, error and retry, payload trimming, SSE lines split across network chunks, keep-alive comment lines, OpenRouter's mid-stream error chunks, the request body, and cancelling before the first byte arrives.

## Key design decisions

### `streamingMessage` is not a list item

The in-progress response lives in `ChatState.streamingMessage`. When the stream closes it moves into `messages` with status `complete`. If the user cancels it moves in as `cancelled`, and if the request fails it moves in as `error`, keeping whatever text had arrived. `apiHistory` never contains a partial message.

### Display state vs API payload

`displayMessages` feeds the UI and `apiHistory` feeds the API. The API never sees system messages, cancelled fragments, failed replies or in-progress content.

### Trimming the payload, not the conversation

Before each request the bloc takes `apiHistory` and keeps the newest messages that fit in the token budget, minus a reserve for the reply. Only that payload is trimmed. `messages` keeps the full conversation, so nothing disappears from the screen.

Token counts are estimated at about four characters per token. That is close enough to decide what to trim, with the reserve as a margin, but not accurate enough to show, so the app shows no token count. If you want one on screen, read the real `usage` numbers the API sends at the end of each stream.

### One sequential handler for stream events

Chunk, completion and failure events are subtypes of one private `_GenerationEvent` handled with `sequential()`. Bloc orders events within a handler, not across handlers ([bloc docs](https://bloclibrary.dev/bloc-concepts/#per-handler-event-transformers)). With separate handlers, the completion event can run before the final chunk and drop the last token. Each event also carries the id of its generation, so a late event from a cancelled request is ignored.

### Swapping providers

The bloc takes an `LlmClient`, never a concrete HTTP class. `OpenAiCompatibleClient` covers every API that speaks the Chat Completions format. Only the URL, model and a few extra body fields differ, so OpenAI and OpenRouter are two factory constructors on one class. The parser also covers what OpenRouter adds on top: keep-alive comment lines are skipped, and an `error` field in a streamed chunk becomes an `LlmException`. Without that check, a failure after the `200` response arrives would look like a successful, empty reply.

### Cancellation order

Cancel closes the HTTP client first, then cancels the subscription. Cancelling an `async*` stream that is waiting on `client.send` would otherwise wait for the response headers before it completes: an `async*` stream [can only be cancelled at a `yield`](https://github.com/dart-lang/sdk/issues/64412).

### `BlocSelector` for isolated rebuilds

```
MessageList     → (messages, streamingMessage)
ChatInput       → isGenerating
ErrorBanner     → error
```

The message list selects a record rather than `displayMessages`. Records compare field by field, so the list skips rebuilds caused by unrelated changes. A getter that builds a new list every time would never compare equal. During streaming the list still rebuilds on every token. That is expected: `ListView.builder` with a stable `ValueKey(message.id)` per bubble keeps the cost to the last bubble.

## Extending this demo

**Persistence.** Serialize `apiHistory` to storage keyed by session id and restore it when the bloc is created.

**Another provider.** The bloc depends only on `LlmClient`: `Stream<String> stream(...)` and `void cancel()`. Anything that speaks the OpenAI Chat Completions format (OpenRouter, Groq, Together, a local Ollama or LM Studio server, your own proxy) is a new factory on `OpenAiCompatibleClient` with a different URL. A provider with its own format, such as Anthropic's Messages API, is one new class implementing `LlmClient` that turns its stream into text chunks. Either way, add a case to `LlmProvider` and nothing in the bloc or UI changes.

**Tool calling.** Add a `toolCalls` field to `ChatMessage`, handle `finish_reason: tool_calls` in the client, and add a `_GenerationEvent` subtype that runs the tool and resumes generation.

## Dependencies

| Package | Purpose |
|---|---|
| `flutter_bloc` | State management |
| `bloc_concurrency` | `sequential()` event transformer |
| `http` | SSE streaming via `Client.send` |
| `equatable` | Value equality for state |
| `uuid` | Stable message ids |
| `flutter_markdown_plus` | Markdown in assistant replies |

## License

MIT
