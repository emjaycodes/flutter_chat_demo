# Architecture

```
┌─────────────────────────────────────────────────────────┐
│                      ChatScreen                          │
│                                                          │
│  ┌──────────────────────────────────────────────────┐   │
│  │               MessageList                        │   │
│  │               BlocSelector                       │   │
│  │               (messages, streamingMessage)       │   │
│  └──────────────────────────────────────────────────┘   │
│                                                          │
│  ┌──────────────────────────────────────────────────┐   │
│  │               ChatInput                          │   │
│  │               BlocSelector (isGenerating)        │   │
│  └──────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────┘
                           │
                    events │ states
                           ▼
┌─────────────────────────────────────────────────────────┐
│                       ChatBloc                           │
│                                                          │
│  Public events          Private, one sequential handler  │
│  ─────────────          ───────────────────────────      │
│  SendMessage            _StreamChunkReceived             │
│  CancelGeneration       _StreamCompleted                 │
│  RetryLastMessage       _StreamFailed                    │
│  ClearConversation                                       │
│                                                          │
│  State                                                   │
│  ─────                                                   │
│  messages[]          ← committed history                 │
│  streamingMessage    ← in-progress (separate field)      │
│  isGenerating                                            │
│  error                                                   │
│                                                          │
│  Computed getters                                        │
│  ────────────────                                        │
│  displayMessages   = messages + streamingMessage         │
│  apiHistory        = messages where complete, !system    │
└─────────────────────────────────────────────────────────┘
           │                              │
    stream │                     cancel() │
           ▼                              │
┌─────────────────────┐                  │
│     LlmClient       │◄─────────────────┘
│                     │
│  stream()           │  OpenAI or OpenRouter
│  ─────────────      │  POST /v1/chat/completions
│  SSE via http pkg   │  stream: true
│  yields String      │
│  chunks             │
│                     │
│  cancel()           │
│  closes http client │
└─────────────────────┘

History Trimming
─────────────────

  Before each request:

  payload = apiHistory, newest first, while
      systemPrompt tokens + payload tokens <= tokenBudget - reserveTokens

  messages[] is never trimmed: the UI keeps the full conversation,
  only the request payload drops the oldest turns.

  Token counts are estimates (about 4 characters per token), used only
  for this trimming decision and never shown in the UI.

Streaming State Lifecycle
──────────────────────────

  SendMessage
      │
      ▼
  streamingMessage = ChatMessage(content: '', status: streaming)
  isGenerating = true
      │
      ▼ (stream emits chunks)
  _StreamChunkReceived × N
      │  streamingMessage.content += chunk
      ▼
  _StreamCompleted
      │  streamingMessage → messages[] (status: complete)
      │  streamingMessage = null
      │  isGenerating = false
      ▼

  OR

  _StreamFailed
      │  streamingMessage → messages[] (status: error, partial kept)
      │  error = message, RetryLastMessage drops it and resends
      ▼

  OR

  CancelGeneration
      │  llmService.cancel() closes the request first
      │  then subscription.cancel()
      │  if partial content exists:
      │      streamingMessage → messages[] (status: cancelled)
      │  isGenerating = false
      ▼
```

Chunk, completion and failure events share one `sequential()` handler. Bloc only orders events within a handler, so with separate handlers the completion event can run before the last chunk and drop it. Every private event also carries the id of the generation that produced it, so a late event from a cancelled request is ignored.
