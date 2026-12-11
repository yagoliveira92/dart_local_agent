import 'dart:collection';

import '../models/chat_message.dart';

/// Resultado da montagem da janela de contexto pronta para envio ao Ollama.
class ContextWindowResult {
  const ContextWindowResult({
    required this.messages,
    required this.estimatedTokens,
    required this.maxTokens,
    required this.droppedMessages,
  });

  final List<ChatMessage> messages;
  final int estimatedTokens;
  final int maxTokens;
  final int droppedMessages;

  Map<String, dynamic> toJson() => {
        'messages_included': messages.length,
        'estimated_tokens': estimatedTokens,
        'max_tokens': maxTokens,
        'dropped_messages': droppedMessages,
      };
}

/// Gerenciador de memória conversacional e orçamento da janela de contexto.
///
/// Controlar a janela de contexto é essencial em modelos locais: quanto maior
/// o histórico enviado e o `num_ctx`, maior o consumo de RAM pelo KV-Cache e
/// maior a latência de inferência.
class ContextWindowManager {
  ContextWindowManager({
    this.maxSessions = 50,
  });

  final int maxSessions;

  // LinkedHashMap preserva ordem de uso para despejo LRU simples.
  final LinkedHashMap<String, List<ChatMessage>> _sessions = LinkedHashMap();

  /// Estimativa conservadora de tokens (~3.5 caracteres por token em português).
  static int estimateTokens(String text) {
    if (text.isEmpty) return 0;
    return (text.length / 3.5).ceil() + 4;
  }

  /// Estima os tokens de uma mensagem incluindo eventuais chamadas de ferramenta.
  static int estimateMessageTokens(ChatMessage message) {
    var total = estimateTokens(message.content) + 6;
    if (message.hasToolCalls) {
      for (final call in message.toolCalls!) {
        total += estimateTokens(call.function.name);
        total += estimateTokens(call.function.arguments.toString());
      }
    }
    return total;
  }

  /// Adiciona uma mensagem ao histórico da sessão.
  void addMessage(String sessionId, ChatMessage message) {
    final existing = _sessions.remove(sessionId) ?? <ChatMessage>[];
    existing.add(message);
    _sessions[sessionId] = existing;

    // TODO(Parte 5): Garanta que o total de sessões nunca ultrapasse `maxSessions`,
    // removendo a sessão menos recentemente usada (`_sessions.keys.first`) quando exceder.
  }

  List<ChatMessage> getHistory(String sessionId) =>
      List.unmodifiable(_sessions[sessionId] ?? const []);

  bool clearSession(String sessionId) => _sessions.remove(sessionId) != null;

  void clearAll() => _sessions.clear();

  Map<String, dynamic> stats() {
    var totalMessages = 0;
    var totalEstimatedTokens = 0;
    final perSession = <String, Map<String, dynamic>>{};

    for (final entry in _sessions.entries) {
      final tokens = entry.value.fold<int>(
        0,
        (sum, msg) => sum + estimateMessageTokens(msg),
      );
      totalMessages += entry.value.length;
      totalEstimatedTokens += tokens;
      perSession[entry.key] = {
        'messages': entry.value.length,
        'estimated_tokens': tokens,
      };
    }

    return {
      'active_sessions': _sessions.length,
      'max_sessions': maxSessions,
      'total_messages': totalMessages,
      'total_estimated_tokens': totalEstimatedTokens,
      'sessions': perSession,
    };
  }

  /// Constrói a lista de mensagens respeitando `maxTokens`.
  ///
  /// Na versão inicial (`main`), este método retorna TODO o histórico sem
  /// truncamento (comportamento ingênuo que pode estourar `num_ctx` e RAM).
  ContextWindowResult buildWindow(
    String sessionId, {
    required String systemPrompt,
    required int maxTokens,
  }) {
    // TODO(Parte 5): Substitua esta implementação ingênua por uma janela deslizante:
    // 1. Sempre preserve a mensagem `systemPrompt` no índice 0 e desconte seus tokens do orçamento.
    // 2. Percorra o histórico de trás para frente (do mais recente ao mais antigo) adicionando
    //    mensagens enquanto `usedTokens + msgTokens <= maxTokens`.
    // 3. Cuidado crítico com Tool Calling: nunca deixe uma mensagem `role == 'tool'` órfã
    //    no início da janela (sem sua mensagem `assistant` com `toolCalls` imediatamente anterior).
    //    Se sobrar um `'tool'` órfão no início da janela recortada, descarte-o e contabilize em `droppedMessages`.
    // 4. Retorne `ContextWindowResult` com `estimatedTokens` e `droppedMessages` reais.
    final systemMessage = ChatMessage.system(systemPrompt);
    final history = _sessions[sessionId] ?? const <ChatMessage>[];
    final allMessages = <ChatMessage>[systemMessage, ...history];
    final estimated = allMessages.fold<int>(
      0,
      (sum, msg) => sum + estimateMessageTokens(msg),
    );

    return ContextWindowResult(
      messages: allMessages,
      estimatedTokens: estimated,
      maxTokens: maxTokens,
      droppedMessages: 0,
    );
  }
}
