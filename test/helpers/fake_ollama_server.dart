import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Servidor HTTP local falso que emula a API REST do Ollama (`11434`) para
/// testes determinísticos, rápidos e offline durante o workshop.
class FakeOllamaServer {
  FakeOllamaServer({
    this.modelName = 'vidalocal-agent',
    this.simulateModelMissing = false,
    this.forceEndlessToolLoop = false,
    this.forcedTriageContent,
    this.forcedDoneReason,
  });

  final String modelName;
  bool simulateModelMissing;
  bool forceEndlessToolLoop;
  String? forcedTriageContent;
  String? forcedDoneReason;

  HttpServer? _server;
  bool modelLoadedInRam = true;
  final List<Map<String, dynamic>> recordedRequests = [];

  int get port => _server!.port;
  String get baseUrl => 'http://127.0.0.1:$port';

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen(_handleRequest);
  }

  Future<void> close() async {
    await _server?.close(force: true);
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final path = request.uri.path;
    final method = request.method;

    if (method == 'GET' && path == '/api/tags') {
      await _writeJson(request.response, 200, {
        'models': simulateModelMissing
            ? <Map<String, dynamic>>[]
            : [
                {'name': '$modelName:latest', 'size': 4600000000},
              ],
      });
      return;
    }

    if (method == 'GET' && path == '/api/ps') {
      await _writeJson(request.response, 200, {
        'models': modelLoadedInRam
            ? [
                {
                  'name': '$modelName:latest',
                  'size': 4800000000,
                  'size_vram': 3200000000,
                  'context_length': 4096,
                  'expires_at': '2030-01-01T00:00:00Z',
                },
              ]
            : <Map<String, dynamic>>[],
      });
      return;
    }

    final rawBody = await utf8.decoder.bind(request).join();
    final body = rawBody.trim().isEmpty
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(jsonDecode(rawBody) as Map);
    recordedRequests.add({'method': method, 'path': path, 'body': body});

    if (method == 'POST' && path == '/api/generate') {
      final keepAlive = body['keep_alive'];
      if (keepAlive == 0 || keepAlive == '0') {
        modelLoadedInRam = false;
      } else {
        modelLoadedInRam = true;
      }
      await _writeJson(request.response, 200, {
        'model': body['model'] ?? modelName,
        'done': true,
      });
      return;
    }

    if (method == 'POST' && path == '/api/chat') {
      if (simulateModelMissing) {
        await _writeJson(request.response, 404, {
          'error': 'model "${body['model']}" not found',
        });
        return;
      }

      modelLoadedInRam = true;
      final isStream = body['stream'] == true;
      if (isStream) {
        await _handleChatStream(request.response, body);
      } else {
        await _handleChatSync(request.response, body);
      }
      return;
    }

    await _writeJson(request.response, 404, {'error': 'Not found'});
  }

  Future<void> _handleChatSync(
    HttpResponse response,
    Map<String, dynamic> body,
  ) async {
    final messages = (body['messages'] as List? ?? const [])
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();

    final hasFormat = body.containsKey('format') && body['format'] != null;
    final hasTools =
        body.containsKey('tools') && (body['tools'] as List?)?.isNotEmpty == true;

    // Emula o comportamento do Ollama: se format e tools forem enviados juntos,
    // format suprime tool_calls (retorna apenas texto simples).
    if (hasFormat && hasTools) {
      await _writeJson(response, 200, {
        'model': modelName,
        'message': {
          'role': 'assistant',
          'content': '{"aviso": "format suprimiu tool_calls"}',
        },
        'done': true,
        'prompt_eval_count': 40,
        'eval_count': 12,
        'total_duration': 150000000,
      });
      return;
    }

    // Caso 1: Triagem estruturada (JSON Schema via format).
    if (hasFormat) {
      if (forcedTriageContent != null) {
        await _writeJson(response, 200, {
          'model': modelName,
          'message': {
            'role': 'assistant',
            'content': forcedTriageContent,
          },
          'done': true,
          'done_reason': ?forcedDoneReason,
          'prompt_eval_count': 85,
          'eval_count': 512,
          'total_duration': 240000000,
        });
        return;
      }

      final userText = messages
          .lastWhere(
            (m) => m['role'] == 'user',
            orElse: () => {'content': ''},
          )['content']
          .toString()
          .toLowerCase();

      final isEmergency =
          userText.contains('peito') || userText.contains('falta de ar');

      final triageJson = isEmergency
          ? {
              'urgencia': 'emergencia',
              'especialidade': 'pronto_socorro',
              'resumo_clinico': 'Dor torácica intensa associada a dispneia.',
              'sinais_alerta': ['dor no peito', 'falta de ar'],
              'recomendacao_imediata':
                  'Acione o SAMU (192) ou dirija-se imediatamente ao pronto-socorro.',
              'requer_atendimento_imediato': true,
            }
          : {
              'urgencia': 'baixa',
              'especialidade': 'dermatologia',
              'resumo_clinico': 'Queixa dermatológica leve sem sinais sistêmicos.',
              'sinais_alerta': <String>[],
              'recomendacao_imediata':
                  'Agende avaliação dermatológica ambulatorial.',
              'requer_atendimento_imediato': false,
            };

      await _writeJson(response, 200, {
        'model': modelName,
        'message': {
          'role': 'assistant',
          'content': jsonEncode(triageJson),
        },
        'done': true,
        'prompt_eval_count': 85,
        'eval_count': 62,
        'total_duration': 240000000,
      });
      return;
    }

    // Caso 2: Loop agêntico com Tool Calling.
    if (hasTools) {
      if (forceEndlessToolLoop) {
        await _writeJson(response, 200, {
          'model': modelName,
          'message': {
            'role': 'assistant',
            'content': '',
            'tool_calls': [
              {
                'function': {
                  'name': 'buscar_paciente',
                  'arguments': {'consulta': 'Maria'},
                },
              },
            ],
          },
          'done': true,
          'prompt_eval_count': 50,
          'eval_count': 20,
          'total_duration': 100000000,
        });
        return;
      }

      final toolMessages =
          messages.where((m) => m['role'] == 'tool').toList();

      if (toolMessages.isEmpty) {
        // Passo 1: buscar paciente.
        await _writeJson(response, 200, {
          'model': modelName,
          'message': {
            'role': 'assistant',
            'content': '',
            'tool_calls': [
              {
                'function': {
                  'name': 'buscar_paciente',
                  'arguments': {'consulta': 'Maria Silva'},
                },
              },
            ],
          },
          'done': true,
          'prompt_eval_count': 120,
          'eval_count': 24,
          'total_duration': 120000000,
        });
        return;
      }

      if (toolMessages.length == 1) {
        // Passo 2: consultar horários disponíveis.
        await _writeJson(response, 200, {
          'model': modelName,
          'message': {
            'role': 'assistant',
            'content': '',
            'tool_calls': [
              {
                'function': {
                  'name': 'consultar_horarios_disponiveis',
                  'arguments': {
                    'especialidade': 'cardiologia',
                    'periodo': 'manha',
                  },
                },
              },
            ],
          },
          'done': true,
          'prompt_eval_count': 160,
          'eval_count': 28,
          'total_duration': 130000000,
        });
        return;
      }

      if (toolMessages.length == 2) {
        // Passo 3: confirmar o agendamento usando o slot retornado.
        await _writeJson(response, 200, {
          'model': modelName,
          'message': {
            'role': 'assistant',
            'content': '',
            'tool_calls': [
              {
                'function': {
                  'name': 'agendar_consulta',
                  'arguments': {
                    'paciente_id': 'PAC-001',
                    'slot_id': 'SLOT-CAR-01',
                    'motivo': 'Acompanhamento de hipertensão',
                  },
                },
              },
            ],
          },
          'done': true,
          'prompt_eval_count': 210,
          'eval_count': 34,
          'total_duration': 140000000,
        });
        return;
      }

      // Passo 4: resposta final consolidada após executar as ferramentas.
      await _writeJson(response, 200, {
        'model': modelName,
        'message': {
          'role': 'assistant',
          'content':
              'Consulta confirmada para Maria Silva (PAC-001) com a Dra. Helena Ribeiro amanhã às 09:00. Protocolo: AGD-1001.',
        },
        'done': true,
        'prompt_eval_count': 260,
        'eval_count': 45,
        'total_duration': 180000000,
      });
      return;
    }

    // Caso 3: Chat simples sem format e sem tools.
    await _writeJson(response, 200, {
      'model': modelName,
      'message': {
        'role': 'assistant',
        'content': 'Olá! Bem-vindo à Clínica VidaLocal.',
      },
      'done': true,
      'prompt_eval_count': 30,
      'eval_count': 12,
      'total_duration': 90000000,
    });
  }

  Future<void> _handleChatStream(
    HttpResponse response,
    Map<String, dynamic> body,
  ) async {
    response.statusCode = 200;
    response.headers.contentType =
        ContentType('application', 'x-ndjson', charset: 'utf-8');

    const tokens = [
      'Olá! ',
      'Na Clínica ',
      'VidaLocal ',
      'seu atendimento ',
      'é 100% local.',
    ];

    for (final token in tokens) {
      response.write(
        '${jsonEncode({
              'model': modelName,
              'message': {'role': 'assistant', 'content': token},
              'done': false,
            })}\n',
      );
      await response.flush();
    }

    response.write(
      '${jsonEncode({
            'model': modelName,
            'message': {'role': 'assistant', 'content': ''},
            'done': true,
            'prompt_eval_count': 42,
            'eval_count': tokens.length,
            'total_duration': 110000000,
          })}\n',
    );
    await response.flush();
    await response.close();
  }

  Future<void> _writeJson(
    HttpResponse response,
    int statusCode,
    Map<String, dynamic> body,
  ) async {
    response.statusCode = statusCode;
    response.headers.contentType = ContentType.json;
    response.write('${jsonEncode(body)}\n');
    await response.close();
  }
}
