import 'dart:convert';

import '../config/agent_config.dart';
import '../memory/context_window_manager.dart';
import '../models/chat_message.dart';
import '../ollama/ollama_client.dart';

/// Evento Server-Sent Event (SSE) emitido pelo endpoint `POST /api/chat/stream`.
class ChatStreamEvent {
  const ChatStreamEvent({
    required this.type,
    required this.data,
  });

  factory ChatStreamEvent.token(String text) => ChatStreamEvent(
        type: 'token',
        data: {'text': text},
      );

  factory ChatStreamEvent.done({
    required String sessionId,
    required int promptTokens,
    required int completionTokens,
    required int durationMs,
    required Map<String, dynamic> contextUsage,
  }) =>
      ChatStreamEvent(
        type: 'done',
        data: {
          'session_id': sessionId,
          'prompt_tokens': promptTokens,
          'completion_tokens': completionTokens,
          'duration_ms': durationMs,
          'context_usage': contextUsage,
        },
      );

  factory ChatStreamEvent.error(String message) => ChatStreamEvent(
        type: 'error',
        data: {'error': message},
      );

  final String type;
  final Map<String, dynamic> data;

  String toSseFrame() => 'event: $type\ndata: ${jsonEncode(data)}\n\n';
}

/// Serviço da Parte 3: Atendimento conversacional em streaming de tokens (SSE).
class ChatStreamService {
  const ChatStreamService({
    required this.config,
    required this.ollamaClient,
    required this.contextWindowManager,
  });

  final AgentConfig config;
  final OllamaClient ollamaClient;
  final ContextWindowManager contextWindowManager;

  static const String systemPrompt = '''
Você é o atendente virtual da Clínica VidaLocal.
Responda de forma acolhedora, clara e objetiva em português do Brasil.
Nunca forneça diagnósticos definitivos nem prescreva medicamentos.
Se identificar dor no peito, falta de ar intensa ou risco iminente, oriente procurar o pronto-socorro ou acionar o SAMU (192).
''';

  Stream<ChatStreamEvent> streamReply({
    required String sessionId,
    required String userMessage,
  }) async* {
    contextWindowManager.addMessage(sessionId, ChatMessage.user(userMessage));
    final window = contextWindowManager.buildWindow(
      sessionId,
      systemPrompt: systemPrompt,
      maxTokens: config.maxContextTokens,
    );

    final buffer = StringBuffer();
    var promptTokens = 0;
    var completionTokens = 0;
    var durationMs = 0;

    try {
      await for (final chunk in ollamaClient.chatStream(
        messages: window.messages,
        temperature: 0.3,
      )) {
        if (chunk.content.isNotEmpty) {
          buffer.write(chunk.content);
          yield ChatStreamEvent.token(chunk.content);
        }

        if (chunk.done) {
          promptTokens = chunk.promptEvalCount;
          completionTokens = chunk.evalCount;
          durationMs = chunk.durationMs;
        }
      }

      final fullReply = buffer.toString();
      if (fullReply.isNotEmpty) {
        contextWindowManager.addMessage(
          sessionId,
          ChatMessage.assistant(fullReply),
        );
      }

      yield ChatStreamEvent.done(
        sessionId: sessionId,
        promptTokens: promptTokens,
        completionTokens: completionTokens,
        durationMs: durationMs,
        contextUsage: window.toJson(),
      );
    } catch (e) {
      yield ChatStreamEvent.error(e.toString());
    }
  }
}
