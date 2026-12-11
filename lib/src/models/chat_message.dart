import 'dart:convert';

/// Representa uma chamada de ferramenta solicitada pelo modelo no Ollama.
class ToolCall {
  const ToolCall({
    required this.function,
    this.id,
    this.type = 'function',
  });

  final String? id;
  final String type;
  final ToolCallFunction function;

  factory ToolCall.fromJson(Map<String, dynamic> json) {
    final fnJson = json['function'];
    if (fnJson is! Map<String, dynamic>) {
      throw const FormatException('Campo "function" inválido em ToolCall.');
    }
    return ToolCall(
      id: json['id']?.toString(),
      type: json['type']?.toString() ?? 'function',
      function: ToolCallFunction.fromJson(fnJson),
    );
  }

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        'type': type,
        'function': function.toJson(),
      };
}

/// Nome e argumentos da função invocada pelo modelo.
class ToolCallFunction {
  const ToolCallFunction({
    required this.name,
    required this.arguments,
  });

  final String name;
  final Map<String, dynamic> arguments;

  factory ToolCallFunction.fromJson(Map<String, dynamic> json) {
    final name = json['name']?.toString() ?? '';
    final rawArgs = json['arguments'];

    Map<String, dynamic> parsedArgs = const {};
    if (rawArgs is Map<String, dynamic>) {
      parsedArgs = rawArgs;
    } else if (rawArgs is Map) {
      parsedArgs = Map<String, dynamic>.from(rawArgs);
    } else if (rawArgs is String && rawArgs.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawArgs);
        if (decoded is Map) {
          parsedArgs = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {
        parsedArgs = {'raw': rawArgs};
      }
    }

    return ToolCallFunction(
      name: name,
      arguments: parsedArgs,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'arguments': arguments,
      };
}

/// Mensagem no formato esperado pela API `/api/chat` do Ollama.
class ChatMessage {
  const ChatMessage({
    required this.role,
    required this.content,
    this.toolCalls,
    this.toolName,
  });

  factory ChatMessage.system(String content) =>
      ChatMessage(role: 'system', content: content);

  factory ChatMessage.user(String content) =>
      ChatMessage(role: 'user', content: content);

  factory ChatMessage.assistant(
    String content, {
    List<ToolCall>? toolCalls,
  }) =>
      ChatMessage(
        role: 'assistant',
        content: content,
        toolCalls: toolCalls,
      );

  factory ChatMessage.tool({
    required String toolName,
    required String content,
  }) =>
      ChatMessage(
        role: 'tool',
        content: content,
        toolName: toolName,
      );

  final String role;
  final String content;
  final List<ToolCall>? toolCalls;
  final String? toolName;

  bool get hasToolCalls => toolCalls != null && toolCalls!.isNotEmpty;

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final rawToolCalls = json['tool_calls'];
    List<ToolCall>? parsedToolCalls;
    if (rawToolCalls is List) {
      parsedToolCalls = rawToolCalls
          .whereType<Map>()
          .map((item) => ToolCall.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    }

    return ChatMessage(
      role: json['role']?.toString() ?? 'assistant',
      content: json['content']?.toString() ?? '',
      toolCalls:
          parsedToolCalls != null && parsedToolCalls.isNotEmpty
              ? parsedToolCalls
              : null,
      toolName: json['tool_name']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'role': role,
        'content': content,
        if (hasToolCalls)
          'tool_calls': toolCalls!.map((tc) => tc.toJson()).toList(),
        if (toolName != null) 'tool_name': toolName,
      };
}
