import 'dart:convert';
import 'dart:io';

import 'package:dart_local_agent/dart_local_agent.dart';
import 'package:http/http.dart' as http;
import 'package:shelf/shelf_io.dart';
import 'package:test/test.dart';

import 'helpers/fake_ollama_server.dart';

void main() {
  late FakeOllamaServer fakeOllama;
  late HttpServer appServer;
  late String baseUrl;
  late OllamaClient ollamaClient;
  late ClinicRepository repository;
  late ContextWindowManager contextManager;

  setUp(() async {
    fakeOllama = FakeOllamaServer();
    await fakeOllama.start();

    final config = AgentConfig(
      port: 0,
      ollamaHost: fakeOllama.baseUrl,
      ollamaModel: 'vidalocal-agent',
      numCtx: 4096,
      keepAlive: '5m',
      maxContextTokens: 3000,
      maxAgentIterations: 5,
    );

    repository = ClinicRepository();
    final toolRegistry = createClinicToolRegistry(repository);
    ollamaClient = OllamaClient(config: config);
    contextManager = ContextWindowManager();

    final handler = createAgentHandler(
      config: config,
      ollamaClient: ollamaClient,
      triageService: TriageService(ollamaClient: ollamaClient),
      chatStreamService: ChatStreamService(
        config: config,
        ollamaClient: ollamaClient,
        contextWindowManager: contextManager,
      ),
      agentService: AgentService(
        config: config,
        ollamaClient: ollamaClient,
        toolRegistry: toolRegistry,
        contextWindowManager: contextManager,
      ),
      contextWindowManager: contextManager,
    );

    appServer = await serve(handler, InternetAddress.loopbackIPv4, 0);
    baseUrl = 'http://127.0.0.1:${appServer.port}';
  });

  tearDown(() async {
    await appServer.close(force: true);
    ollamaClient.close();
    await fakeOllama.close();
  });

  test('GET / retorna metadados locais e header LGPD-first', () async {
    final response = await http.get(Uri.parse('$baseUrl/'));
    expect(response.statusCode, 200);
    expect(response.headers['x-privacy-mode'], 'local-only');

    final body = jsonDecode(response.body) as Map<String, dynamic>;
    expect(body['model'], 'vidalocal-agent');
  });

  test('GET /api/health retorna 200 e status ok', () async {
    final response = await http.get(Uri.parse('$baseUrl/api/health'));
    expect(response.statusCode, 200);

    final body = jsonDecode(response.body) as Map<String, dynamic>;
    expect(body['status'], 'ok');
    expect(body['model_ready'], isTrue);
  });

  test('POST /api/triage retorna 400 para mensagem vazia ou JSON inválido',
      () async {
    final emptyRes = await http.post(
      Uri.parse('$baseUrl/api/triage'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'message': '   '}),
    );
    expect(emptyRes.statusCode, 400);

    final badJsonRes = await http.post(
      Uri.parse('$baseUrl/api/triage'),
      headers: {'Content-Type': 'application/json'},
      body: '{invalid-json',
    );
    expect(badJsonRes.statusCode, 400);
  });

  test('POST /api/triage retorna 424 quando modelo não existe no Ollama',
      () async {
    fakeOllama.simulateModelMissing = true;
    final response = await http.post(
      Uri.parse('$baseUrl/api/triage'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'message': 'Dor de garganta leve'}),
    );
    expect(response.statusCode, 424);
    expect(response.body, contains('ollama create'));
  });

  test(
      'POST /api/triage retorna 503 (não 400) quando modelo retorna JSON truncado',
      () async {
    fakeOllama.forcedTriageContent = '{"urgencia": "baixa"';
    fakeOllama.forcedDoneReason = 'length';

    final response = await http.post(
      Uri.parse('$baseUrl/api/triage'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'message': 'Estou com uma vermelhidão na região da axila que não dói',
      }),
    );

    expect(response.statusCode, 503);
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    expect(body['error'], contains('Ollama'));
    expect(body['details'], contains('num_predict'));
  });

  test('POST /api/triage classifica emergência em JSON estruturado', () async {
    final response = await http.post(
      Uri.parse('$baseUrl/api/triage'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'message': 'Dor forte no peito e falta de ar há 15 minutos',
      }),
    );

    expect(response.statusCode, 200);
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final triage = body['triage'] as Map<String, dynamic>;
    expect(triage['urgencia'], 'emergencia');
    expect(triage['requer_atendimento_imediato'], isTrue);
    expect(triage['sinais_alerta'], contains('dor no peito'));
  });

  test('POST /api/chat/stream transmite tokens em SSE e persiste histórico',
      () async {
    final client = http.Client();
    try {
      final request = http.Request(
        'POST',
        Uri.parse('$baseUrl/api/chat/stream'),
      )
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode({
          'session_id': 'sse-01',
          'message': 'Olá, como funciona a clínica?',
        });

      final streamed = await client.send(request);
      expect(streamed.statusCode, 200);
      expect(streamed.headers['content-type'], contains('text/event-stream'));

      final payload = await streamed.stream.bytesToString();
      expect(payload, contains('event: token'));
      expect(payload, contains('Clínica '));
      expect(payload, contains('event: done'));
      expect(contextManager.getHistory('sse-01').length, 2);
    } finally {
      client.close();
    }
  });

  test('POST /api/agent executa ferramentas e retorna resposta consolidada',
      () async {
    final response = await http.post(
      Uri.parse('$baseUrl/api/agent'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'session_id': 'agd-test',
        'message': 'Sou Maria Silva e quero agendar cardiologia pela manhã.',
      }),
    );

    expect(response.statusCode, 200);
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    expect(body['iterations'], 4);
    expect((body['tools_executed'] as List).length, 3);
    expect(body['answer'], contains('AGD-1001'));
    expect(repository.bookings.length, 1);
  });

  test('Endpoints de memória e sessão gerenciam RAM e histórico', () async {
    contextManager.addMessage('s1', ChatMessage.user('Oi'));

    final statusBefore =
        await http.get(Uri.parse('$baseUrl/api/memory/status'));
    expect(statusBefore.statusCode, 200);
    final beforeJson = jsonDecode(statusBefore.body) as Map<String, dynamic>;
    expect((beforeJson['ollama_loaded_models'] as List).length, 1);

    final unloadRes = await http.post(
      Uri.parse('$baseUrl/api/memory/unload'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'clear_sessions': false}),
    );
    expect(unloadRes.statusCode, 200);
    expect(fakeOllama.modelLoadedInRam, isFalse);

    final delRes = await http.delete(Uri.parse('$baseUrl/api/sessions/s1'));
    expect(delRes.statusCode, 200);
    expect(contextManager.getHistory('s1'), isEmpty);
  });
}
