import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../models/ollama_models.dart';

/// Adiciona cabeçalhos indicando processamento 100% local (LGPD-first).
Middleware privacyHeadersMiddleware() {
  return (Handler innerHandler) {
    return (Request request) async {
      final response = await innerHandler(request);
      return response.change(
        headers: {
          'X-Privacy-Mode': 'local-only',
          'X-Powered-By': 'Dart-Local-Agent',
        },
      );
    };
  };
}

/// Converte exceções de domínio e etapas não implementadas em JSON padronizado.
Middleware jsonErrorMiddleware() {
  return (Handler innerHandler) {
    return (Request request) async {
      try {
        return await innerHandler(request);
      } on UnimplementedError catch (e) {
        return _jsonResponse(501, {
          'error': 'Etapa do workshop ainda não implementada.',
          'details': e.message ?? 'Implemente os TODOs correspondentes.',
        });
      } on FormatException catch (e) {
        return _jsonResponse(400, {
          'error': 'Requisição inválida.',
          'details': e.message,
        });
      } on OllamaException catch (e) {
        final status = e.statusCode == 404 ? 424 : 503;
        return _jsonResponse(status, {
          'error': 'Falha ao comunicar com o Ollama local.',
          'details': e.message,
          if (e.statusCode != null) 'ollama_status': e.statusCode,
        });
      } catch (e) {
        return _jsonResponse(500, {
          'error': 'Erro interno inesperado no servidor.',
          'details': e.toString(),
        });
      }
    };
  };
}

Response _jsonResponse(int statusCode, Map<String, dynamic> body) {
  return Response(
    statusCode,
    body: '${jsonEncode(body)}\n',
    headers: const {'Content-Type': 'application/json; charset=utf-8'},
  );
}
