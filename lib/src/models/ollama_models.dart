import 'chat_message.dart';

/// Exceção específica para falhas de comunicação ou resposta da API do Ollama.
class OllamaException implements Exception {
  const OllamaException(
    this.message, {
    this.statusCode,
    this.cause,
  });

  final String message;
  final int? statusCode;
  final Object? cause;

  @override
  String toString() {
    final status = statusCode != null ? ' (HTTP $statusCode)' : '';
    return 'OllamaException$status: $message';
  }
}

/// Resposta completa de uma chamada não-streaming a `POST /api/chat`.
class OllamaChatResponse {
  const OllamaChatResponse({
    required this.model,
    required this.message,
    required this.done,
    this.doneReason,
    this.promptEvalCount = 0,
    this.evalCount = 0,
    this.totalDurationNs = 0,
  });

  final String model;
  final ChatMessage message;
  final bool done;
  final String? doneReason;
  final int promptEvalCount;
  final int evalCount;
  final int totalDurationNs;

  int get durationMs => totalDurationNs ~/ 1000000;

  factory OllamaChatResponse.fromJson(Map<String, dynamic> json) {
    final rawMessage = json['message'];
    final messageMap = rawMessage is Map
        ? Map<String, dynamic>.from(rawMessage)
        : <String, dynamic>{'role': 'assistant', 'content': ''};

    return OllamaChatResponse(
      model: json['model']?.toString() ?? '',
      message: ChatMessage.fromJson(messageMap),
      done: json['done'] == true,
      doneReason: json['done_reason']?.toString(),
      promptEvalCount: (json['prompt_eval_count'] as num?)?.toInt() ?? 0,
      evalCount: (json['eval_count'] as num?)?.toInt() ?? 0,
      totalDurationNs: (json['total_duration'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Chunk individual emitido pela API de streaming NDJSON (`POST /api/chat`).
class OllamaStreamChunk {
  const OllamaStreamChunk({
    required this.model,
    required this.content,
    required this.done,
    this.promptEvalCount = 0,
    this.evalCount = 0,
    this.totalDurationNs = 0,
  });

  final String model;
  final String content;
  final bool done;
  final int promptEvalCount;
  final int evalCount;
  final int totalDurationNs;

  int get durationMs => totalDurationNs ~/ 1000000;

  factory OllamaStreamChunk.fromJson(Map<String, dynamic> json) {
    final rawMessage = json['message'];
    final content = rawMessage is Map
        ? (rawMessage['content']?.toString() ?? '')
        : (json['response']?.toString() ?? '');

    return OllamaStreamChunk(
      model: json['model']?.toString() ?? '',
      content: content,
      done: json['done'] == true,
      promptEvalCount: (json['prompt_eval_count'] as num?)?.toInt() ?? 0,
      evalCount: (json['eval_count'] as num?)?.toInt() ?? 0,
      totalDurationNs: (json['total_duration'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Informações sobre um modelo atualmente carregado em RAM/VRAM (`GET /api/ps`).
class OllamaRunningModel {
  const OllamaRunningModel({
    required this.name,
    this.sizeBytes = 0,
    this.sizeVramBytes = 0,
    this.contextLength = 0,
    this.expiresAt,
  });

  final String name;
  final int sizeBytes;
  final int sizeVramBytes;
  final int contextLength;
  final String? expiresAt;

  double get sizeMb => sizeBytes / (1024 * 1024);
  double get sizeVramMb => sizeVramBytes / (1024 * 1024);

  factory OllamaRunningModel.fromJson(Map<String, dynamic> json) {
    return OllamaRunningModel(
      name: json['name']?.toString() ?? json['model']?.toString() ?? '',
      sizeBytes: (json['size'] as num?)?.toInt() ?? 0,
      sizeVramBytes: (json['size_vram'] as num?)?.toInt() ?? 0,
      contextLength: (json['context_length'] as num?)?.toInt() ?? 0,
      expiresAt: json['expires_at']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'size_mb': double.parse(sizeMb.toStringAsFixed(1)),
        'size_vram_mb': double.parse(sizeVramMb.toStringAsFixed(1)),
        'context_length': contextLength,
        if (expiresAt != null) 'expires_at': expiresAt,
      };
}

/// Resultado da verificação de saúde do Ollama (`GET /api/health`).
class OllamaHealthStatus {
  const OllamaHealthStatus({
    required this.reachable,
    required this.modelConfigured,
    required this.modelReady,
    required this.availableModels,
    this.error,
  });

  final bool reachable;
  final String modelConfigured;
  final bool modelReady;
  final List<String> availableModels;
  final String? error;

  Map<String, dynamic> toJson() => {
        'status': reachable ? (modelReady ? 'ok' : 'degraded') : 'offline',
        'ollama_reachable': reachable,
        'model_configured': modelConfigured,
        'model_ready': modelReady,
        'available_models': availableModels,
        if (error != null) 'error': error,
        if (reachable && !modelReady)
          'hint':
              'Modelo "$modelConfigured" não encontrado. Execute: ollama create $modelConfigured -f ollama/Modelfile',
      };
}
