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

  /// Adiciona uma mensagem ao histórico da sessão aplicando despejo LRU.
  void addMessage(String sessionId, ChatMessage message) {
    final existing = _sessions.remove(sessionId) ?? <ChatMessage>[];
    existing.add(message);
    _sessions[sessionId] = existing;

    while (_sessions.length > maxSessions) {
      _sessions.remove(_sessions.keys.first);
    }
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

  /// Constrói a janela deslizante respeitando `maxTokens` e preservando o system prompt.
  ContextWindowResult buildWindow(
    String sessionId, {
    required String systemPrompt,
    required int maxTokens,
  }) {
    final systemMessage = ChatMessage.system(systemPrompt);
    final systemTokens = estimateMessageTokens(systemMessage);
    final history = _sessions[sessionId] ?? const <ChatMessage>[];

    if (history.isEmpty) {
      return ContextWindowResult(
        messages: [systemMessage],
        estimatedTokens: systemTokens,
        maxTokens: maxTokens,
        droppedMessages: 0,
      );
    }

    var usedTokens = systemTokens;
    final selectedReversed = <ChatMessage>[];

    for (var i = history.length - 1; i >= 0; i--) {
      final msg = history[i];
      final msgTokens = estimateMessageTokens(msg);
      if (usedTokens + msgTokens > maxTokens) {
        break;
      }
      selectedReversed.add(msg);
      usedTokens += msgTokens;
    }

    final selected = selectedReversed.reversed.toList();

    // Evita deixar mensagens `role == 'tool'` órfãs no início da janela
    // (sem sua mensagem `assistant` com `toolCalls` imediatamente anterior).
    while (selected.isNotEmpty && selected.first.role == 'tool') {
      final orphan = selected.removeAt(0);
      usedTokens -= estimateMessageTokens(orphan);
    }

    final dropped = history.length - selected.length;

    return ContextWindowResult(
      messages: [systemMessage, ...selected],
      estimatedTokens: usedTokens,
      maxTokens: maxTokens,
      droppedMessages: dropped,
    );
  }
}
