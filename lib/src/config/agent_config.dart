import 'dart:io';

/// Configurações centrais do microsserviço agêntico da Clínica VidaLocal.
class AgentConfig {
  const AgentConfig({
    this.port = 8080,
    this.ollamaHost = 'http://127.0.0.1:11434',
    this.ollamaModel = 'vidalocal-agent',
    this.numCtx = 4096,
    this.keepAlive = '5m',
    this.maxContextTokens = 3000,
    this.maxAgentIterations = 5,
    this.ollamaTimeoutSeconds = 120,
  });

  final int port;
  final String ollamaHost;
  final String ollamaModel;
  final int numCtx;
  final String keepAlive;
  final int maxContextTokens;
  final int maxAgentIterations;
  final int ollamaTimeoutSeconds;

  Duration get ollamaTimeout => Duration(seconds: ollamaTimeoutSeconds);

  factory AgentConfig.fromEnvironment([Map<String, String>? env]) {
    final source = env ?? Platform.environment;

    int parseInt(String key, int fallback) {
      final raw = source[key]?.trim();
      if (raw == null || raw.isEmpty) return fallback;
      return int.tryParse(raw) ?? fallback;
    }

    String parseString(String key, String fallback) {
      final raw = source[key]?.trim();
      if (raw == null || raw.isEmpty) return fallback;
      return raw;
    }

    final rawHost = parseString('OLLAMA_HOST', 'http://127.0.0.1:11434');
    final normalizedHost = rawHost.endsWith('/')
        ? rawHost.substring(0, rawHost.length - 1)
        : rawHost;

    return AgentConfig(
      port: parseInt('PORT', 8080),
      ollamaHost: normalizedHost,
      ollamaModel: parseString('OLLAMA_MODEL', 'vidalocal-agent'),
      numCtx: parseInt('OLLAMA_NUM_CTX', 4096),
      keepAlive: parseString('OLLAMA_KEEP_ALIVE', '5m'),
      maxContextTokens: parseInt('MAX_CONTEXT_TOKENS', 3000),
      maxAgentIterations: parseInt('MAX_AGENT_ITERATIONS', 5),
      ollamaTimeoutSeconds: parseInt('OLLAMA_TIMEOUT_SECONDS', 120),
    );
  }

  Map<String, dynamic> toJson() => {
        'port': port,
        'ollama_host': ollamaHost,
        'ollama_model': ollamaModel,
        'num_ctx': numCtx,
        'keep_alive': keepAlive,
        'max_context_tokens': maxContextTokens,
        'max_agent_iterations': maxAgentIterations,
        'ollama_timeout_seconds': ollamaTimeoutSeconds,
      };
}
