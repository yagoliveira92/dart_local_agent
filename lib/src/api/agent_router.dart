import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../config/agent_config.dart';
import '../memory/context_window_manager.dart';
import '../ollama/ollama_client.dart';
import '../services/agent_service.dart';
import '../services/chat_stream_service.dart';
import '../services/triage_service.dart';
import 'middleware.dart';

/// Constrói o handler HTTP completo do microsserviço da Clínica VidaLocal.
Handler createAgentHandler({
  required AgentConfig config,
  required OllamaClient ollamaClient,
  required TriageService triageService,
  required ChatStreamService chatStreamService,
  required AgentService agentService,
  required ContextWindowManager contextWindowManager,
  bool includeLogMiddleware = false,
}) {
  final router = Router()
    ..get('/', (Request req) => _rootHandler(config))
    ..get('/api/health', (Request req) => _healthHandler(ollamaClient))
    ..post('/api/triage', (Request req) => _triageHandler(req, triageService))
    ..post(
      '/api/chat/stream',
      (Request req) => _chatStreamHandler(req, chatStreamService),
    )
    ..post('/api/agent', (Request req) => _agentHandler(req, agentService))
    ..get(
      '/api/memory/status',
      (Request req) => _memoryStatusHandler(
        config,
        ollamaClient,
        contextWindowManager,
      ),
    )
    ..post(
      '/api/memory/unload',
      (Request req) => _memoryUnloadHandler(
        req,
        ollamaClient,
        contextWindowManager,
      ),
    )
    ..delete(
      '/api/sessions/<sessionId>',
      (Request req, String sessionId) =>
          _deleteSessionHandler(sessionId, contextWindowManager),
    );

  var pipeline = const Pipeline()
      .addMiddleware(privacyHeadersMiddleware())
      .addMiddleware(jsonErrorMiddleware());

  if (includeLogMiddleware) {
    pipeline = pipeline.addMiddleware(logRequests());
  }

  return pipeline.addHandler(router.call);
}

Response _rootHandler(AgentConfig config) {
  return _jsonOk({
    'service': 'Clínica VidaLocal — Agente IA Local (Dart + Ollama + Gemma)',
    'privacy': '100% local-only (LGPD-first)',
    'model': config.ollamaModel,
    'endpoints': [
      'GET  /api/health',
      'POST /api/triage',
      'POST /api/chat/stream',
      'POST /api/agent',
      'GET  /api/memory/status',
      'POST /api/memory/unload',
      'DELETE /api/sessions/<sessionId>',
    ],
  });
}

Future<Response> _healthHandler(OllamaClient ollamaClient) async {
  final status = await ollamaClient.checkHealth();
  final code = status.reachable ? 200 : 503;
  return _jsonResponse(code, status.toJson());
}

Future<Response> _triageHandler(
  Request request,
  TriageService triageService,
) async {
  final body = await _readJsonBody(request);
  final message = _requireNonEmptyString(body, 'message');
  final result = await triageService.analyzePatientMessage(message);
  return _jsonOk(result.toJson());
}

Future<Response> _chatStreamHandler(
  Request request,
  ChatStreamService chatStreamService,
) async {
  final body = await _readJsonBody(request);
  final message = _requireNonEmptyString(body, 'message');
  final sessionId = _optionalSessionId(body);

  final eventStream = chatStreamService.streamReply(
    sessionId: sessionId,
    userMessage: message,
  );

  final byteStream = eventStream.map((event) => utf8.encode(event.toSseFrame()));

  return Response.ok(
    byteStream,
    headers: const {
      'Content-Type': 'text/event-stream; charset=utf-8',
      'Cache-Control': 'no-cache',
      'Connection': 'keep-alive',
      'X-Accel-Buffering': 'no',
    },
    // Impede o Shelf de acumular o stream em buffer antes de enviar ao cliente.
    context: const {'shelf.io.buffer_output': false},
  );
}

Future<Response> _agentHandler(
  Request request,
  AgentService agentService,
) async {
  final body = await _readJsonBody(request);
  final message = _requireNonEmptyString(body, 'message');
  final sessionId = _optionalSessionId(body);

  final result = await agentService.run(
    sessionId: sessionId,
    userMessage: message,
  );
  return _jsonOk(result.toJson());
}

Future<Response> _memoryStatusHandler(
  AgentConfig config,
  OllamaClient ollamaClient,
  ContextWindowManager contextWindowManager,
) async {
  var runningModels = <Map<String, dynamic>>[];
  String? ollamaError;

  try {
    final models = await ollamaClient.listRunningModels();
    runningModels = models.map((m) => m.toJson()).toList();
  } catch (e) {
    ollamaError = e.toString();
  }

  return _jsonOk({
    'config': {
      'model': config.ollamaModel,
      'num_ctx': config.numCtx,
      'keep_alive': config.keepAlive,
      'max_context_tokens': config.maxContextTokens,
    },
    'sessions': contextWindowManager.stats(),
    'ollama_loaded_models': runningModels,
    'ollama_error': ?ollamaError,
  });
}

Future<Response> _memoryUnloadHandler(
  Request request,
  OllamaClient ollamaClient,
  ContextWindowManager contextWindowManager,
) async {
  final rawBody = await request.readAsString();
  var clearSessions = false;
  if (rawBody.trim().isNotEmpty) {
    final decoded = jsonDecode(rawBody);
    if (decoded is Map) {
      clearSessions = decoded['clear_sessions'] == true;
    }
  }

  await ollamaClient.unloadModel();
  if (clearSessions) {
    contextWindowManager.clearAll();
  }

  return _jsonOk({
    'unloaded': true,
    'model': ollamaClient.config.ollamaModel,
    'sessions_cleared': clearSessions,
  });
}

Response _deleteSessionHandler(
  String sessionId,
  ContextWindowManager contextWindowManager,
) {
  final removed = contextWindowManager.clearSession(sessionId);
  return _jsonOk({
    'session_id': sessionId,
    'cleared': removed,
  });
}

Future<Map<String, dynamic>> _readJsonBody(Request request) async {
  final raw = await request.readAsString();
  if (raw.trim().isEmpty) {
    throw const FormatException('Corpo JSON obrigatório.');
  }
  final decoded = jsonDecode(raw);
  if (decoded is! Map) {
    throw const FormatException('O corpo da requisição deve ser um objeto JSON.');
  }
  return Map<String, dynamic>.from(decoded);
}

String _requireNonEmptyString(Map<String, dynamic> body, String key) {
  final value = body[key]?.toString().trim() ?? '';
  if (value.isEmpty) {
    throw FormatException('O campo "$key" é obrigatório e não pode ser vazio.');
  }
  return value;
}

String _optionalSessionId(Map<String, dynamic> body) {
  final raw = body['session_id']?.toString().trim() ?? '';
  return raw.isEmpty ? 'default' : raw;
}

Response _jsonOk(Map<String, dynamic> body) => _jsonResponse(200, body);

Response _jsonResponse(int statusCode, Map<String, dynamic> body) {
  return Response(
    statusCode,
    body: '${jsonEncode(body)}\n',
    headers: const {'Content-Type': 'application/json; charset=utf-8'},
  );
}
