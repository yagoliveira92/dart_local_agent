import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config/agent_config.dart';
import '../models/chat_message.dart';
import '../models/ollama_models.dart';

/// Cliente HTTP puro em Dart para a API REST local do Ollama (`/api/*`).
class OllamaClient {
  OllamaClient({
    required this.config,
    http.Client? httpClient,
  }) : _httpClient = httpClient ?? http.Client();

  final AgentConfig config;
  final http.Client _httpClient;

  Uri _uri(String path) => Uri.parse('${config.ollamaHost}$path');

  /// Verifica se o daemon do Ollama está acessível e se o modelo configurado existe.
  /// (Já implementado para você validar o ambiente com `GET /api/health`.)
  Future<OllamaHealthStatus> checkHealth() async {
    try {
      final response = await _httpClient
          .get(_uri('/api/tags'))
          .timeout(const Duration(seconds: 5));

      if (response.statusCode != 200) {
        return OllamaHealthStatus(
          reachable: false,
          modelConfigured: config.ollamaModel,
          modelReady: false,
          availableModels: const [],
          error: 'Ollama respondeu com HTTP ${response.statusCode}.',
        );
      }

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final rawModels = decoded['models'] as List? ?? const [];
      final names = rawModels
          .whereType<Map>()
          .map((m) => m['name']?.toString() ?? '')
          .where((name) => name.isNotEmpty)
          .toList();

      final target = config.ollamaModel;
      final modelReady = names.any(
        (name) => name == target || name == '$target:latest',
      );

      return OllamaHealthStatus(
        reachable: true,
        modelConfigured: target,
        modelReady: modelReady,
        availableModels: names,
      );
    } on TimeoutException {
      return OllamaHealthStatus(
        reachable: false,
        modelConfigured: config.ollamaModel,
        modelReady: false,
        availableModels: const [],
        error: 'Timeout ao conectar em ${config.ollamaHost}.',
      );
    } on SocketException catch (e) {
      return OllamaHealthStatus(
        reachable: false,
        modelConfigured: config.ollamaModel,
        modelReady: false,
        availableModels: const [],
        error: 'Ollama inacessível em ${config.ollamaHost}: ${e.message}',
      );
    } catch (e) {
      return OllamaHealthStatus(
        reachable: false,
        modelConfigured: config.ollamaModel,
        modelReady: false,
        availableModels: const [],
        error: e.toString(),
      );
    }
  }

  /// Lista os modelos atualmente carregados em memória RAM/VRAM (`GET /api/ps`).
  /// (Já implementado para observabilidade em `GET /api/memory/status`.)
  Future<List<OllamaRunningModel>> listRunningModels() async {
    try {
      final response = await _httpClient
          .get(_uri('/api/ps'))
          .timeout(const Duration(seconds: 5));

      if (response.statusCode != 200) {
        throw OllamaException(
          'Falha ao consultar modelos carregados em RAM.',
          statusCode: response.statusCode,
        );
      }

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final rawModels = decoded['models'] as List? ?? const [];
      return rawModels
          .whereType<Map>()
          .map((m) => OllamaRunningModel.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } on OllamaException {
      rethrow;
    } on SocketException catch (e) {
      throw OllamaException(
        'Não foi possível conectar ao Ollama em ${config.ollamaHost}.',
        cause: e,
      );
    }
  }

  /// Envia uma conversa para `POST /api/chat` com `stream: false`.
  ///
  /// Regra importante do Ollama: não envie `format` e `tools` juntos na mesma
  /// requisição, pois o constrained decoding do JSON Schema suprime `tool_calls`.
  Future<OllamaChatResponse> chat({
    required List<ChatMessage> messages,
    Map<String, dynamic>? format,
    List<Map<String, dynamic>>? tools,
    double? temperature,
    int? numPredict,
  }) async {
    // TODO(Parte 2): Implemente a chamada síncrona (não-streaming) para POST /api/chat.
    // Dicas:
    // 1. Valide que `format` e `tools` não sejam enviados ao mesmo tempo.
    // 2. Monte o payload com:
    //    - 'model': config.ollamaModel
    //    - 'stream': false
    //    - 'messages': messages.map((m) => m.toJson()).toList()
    //    - 'options': {'num_ctx': config.numCtx, 'temperature': ?temperature, 'num_predict': ?numPredict}
    //    - 'keep_alive': config.keepAlive
    //    - 'format': ?format
    //    - if (tools != null && tools.isNotEmpty) 'tools': tools
    // 3. Use `_httpClient.post(_uri('/api/chat'), ...)` com `config.ollamaTimeout`.
    // 4. Trate erros de rede (`SocketException`, `TimeoutException`) e HTTP != 200
    //    lançando `OllamaException`.
    throw UnimplementedError(
      'Parte 2: implemente OllamaClient.chat em lib/src/ollama/ollama_client.dart',
    );
  }

  /// Envia uma conversa para `POST /api/chat` com `stream: true` (NDJSON).
  Stream<OllamaStreamChunk> chatStream({
    required List<ChatMessage> messages,
    double? temperature,
  }) {
    // TODO(Parte 3): Transforme este método em `async*` e faça streaming de chunks NDJSON.
    // Dicas:
    // 1. Crie um `http.Request('POST', _uri('/api/chat'))` com `'stream': true`.
    // 2. Envie via `await _httpClient.send(request).timeout(config.ollamaTimeout)`.
    // 3. Verifique se `streamedResponse.statusCode == 200` (senão leia o corpo e lance OllamaException).
    // 4. Encadeie `streamedResponse.stream.transform(utf8.decoder).transform(const LineSplitter())`.
    // 5. Para cada linha não vazia, decodifique o JSON e faça `yield OllamaStreamChunk.fromJson(...)`.
    throw UnimplementedError(
      'Parte 3: implemente OllamaClient.chatStream em lib/src/ollama/ollama_client.dart',
    );
  }

  /// Solicita ao Ollama o descarregamento imediato do modelo da RAM/VRAM.
  Future<void> unloadModel() async {
    // TODO(Parte 5): Envie POST /api/generate com {'model': config.ollamaModel, 'keep_alive': 0}
    // para liberar imediatamente os pesos do modelo da memória RAM/VRAM.
    throw UnimplementedError(
      'Parte 5: implemente OllamaClient.unloadModel em lib/src/ollama/ollama_client.dart',
    );
  }

  void close() {
    _httpClient.close();
  }
}
