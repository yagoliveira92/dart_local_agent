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
    if (format != null && tools != null && tools.isNotEmpty) {
      throw const OllamaException(
        'Não envie "format" e "tools" simultaneamente para /api/chat no Ollama.',
      );
    }

    final payload = <String, dynamic>{
      'model': config.ollamaModel,
      'stream': false,
      'messages': messages.map((m) => m.toJson()).toList(),
      'options': {
        'num_ctx': config.numCtx,
        'temperature': ?temperature,
        'num_predict': ?numPredict,
      },
      'keep_alive': config.keepAlive,
      'format': ?format,
      if (tools != null && tools.isNotEmpty) 'tools': tools,
    };

    try {
      final response = await _httpClient
          .post(
            _uri('/api/chat'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(config.ollamaTimeout);

      if (response.statusCode != 200) {
        throw _buildHttpException(response.statusCode, response.body);
      }

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      return OllamaChatResponse.fromJson(decoded);
    } on OllamaException {
      rethrow;
    } on TimeoutException catch (e) {
      throw OllamaException(
        'Timeout após ${config.ollamaTimeoutSeconds}s aguardando resposta do Ollama.',
        cause: e,
      );
    } on SocketException catch (e) {
      throw OllamaException(
        'Não foi possível conectar ao Ollama em ${config.ollamaHost}.',
        cause: e,
      );
    } on FormatException catch (e) {
      throw OllamaException(
        'Resposta JSON inválida recebida do Ollama: ${e.message}',
        cause: e,
      );
    }
  }

  /// Envia uma conversa para `POST /api/chat` com `stream: true` (NDJSON).
  Stream<OllamaStreamChunk> chatStream({
    required List<ChatMessage> messages,
    double? temperature,
  }) async* {
    final payload = <String, dynamic>{
      'model': config.ollamaModel,
      'stream': true,
      'messages': messages.map((m) => m.toJson()).toList(),
      'options': {
        'num_ctx': config.numCtx,
        'temperature': ?temperature,
      },
      'keep_alive': config.keepAlive,
    };

    final request = http.Request('POST', _uri('/api/chat'))
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode(payload);

    final http.StreamedResponse streamedResponse;
    try {
      streamedResponse =
          await _httpClient.send(request).timeout(config.ollamaTimeout);
    } on TimeoutException catch (e) {
      throw OllamaException(
        'Timeout ao iniciar streaming com o Ollama.',
        cause: e,
      );
    } on SocketException catch (e) {
      throw OllamaException(
        'Não foi possível conectar ao Ollama em ${config.ollamaHost}.',
        cause: e,
      );
    }

    if (streamedResponse.statusCode != 200) {
      final errorBody = await streamedResponse.stream.bytesToString();
      throw _buildHttpException(streamedResponse.statusCode, errorBody);
    }

    final lines = streamedResponse.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter());

    await for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;

      final decoded = jsonDecode(trimmed) as Map<String, dynamic>;
      if (decoded['error'] != null) {
        throw OllamaException(decoded['error'].toString());
      }
      yield OllamaStreamChunk.fromJson(decoded);
    }
  }

  /// Solicita ao Ollama o descarregamento imediato do modelo da RAM/VRAM.
  Future<void> unloadModel() async {
    try {
      final response = await _httpClient
          .post(
            _uri('/api/generate'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'model': config.ollamaModel,
              'keep_alive': 0,
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode != 200 && response.statusCode != 404) {
        throw _buildHttpException(response.statusCode, response.body);
      }
    } on OllamaException {
      rethrow;
    } on TimeoutException catch (e) {
      throw OllamaException(
        'Timeout ao solicitar descarga do modelo da memória.',
        cause: e,
      );
    } on SocketException catch (e) {
      throw OllamaException(
        'Não foi possível conectar ao Ollama em ${config.ollamaHost}.',
        cause: e,
      );
    }
  }

  OllamaException _buildHttpException(int statusCode, String body) {
    var detail = body.trim();
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['error'] != null) {
        detail = decoded['error'].toString();
      }
    } catch (_) {
      // Mantém corpo bruto quando não é JSON.
    }

    if (statusCode == 404) {
      return OllamaException(
        'Modelo "${config.ollamaModel}" não encontrado no Ollama. '
        'Execute: ollama create ${config.ollamaModel} -f ollama/Modelfile ($detail)',
        statusCode: statusCode,
      );
    }

    return OllamaException(
      'Erro HTTP $statusCode do Ollama: $detail',
      statusCode: statusCode,
    );
  }

  void close() {
    _httpClient.close();
  }
}
