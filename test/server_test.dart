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

  setUp(() async {
    fakeOllama = FakeOllamaServer();
    await fakeOllama.start();

    final config = AgentConfig(
      port: 0,
      ollamaHost: fakeOllama.baseUrl,
      ollamaModel: 'vidalocal-agent',
      numCtx: 4096,
      keepAlive: '5m',
    );

    final repository = ClinicRepository();
    final toolRegistry = createClinicToolRegistry(repository);
    ollamaClient = OllamaClient(config: config);
    final contextManager = ContextWindowManager();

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

  test('GET /api/health retorna 200 quando Ollama e modelo estão prontos',
      () async {
    final response = await http.get(Uri.parse('$baseUrl/api/health'));
    expect(response.statusCode, 200);

    final body = jsonDecode(response.body) as Map<String, dynamic>;
    expect(body['status'], 'ok');
    expect(body['ollama_reachable'], isTrue);
    expect(body['model_ready'], isTrue);
  });

  test('GET /api/health retorna degraded quando modelo ainda não foi criado',
      () async {
    fakeOllama.simulateModelMissing = true;
    final response = await http.get(Uri.parse('$baseUrl/api/health'));
    expect(response.statusCode, 200);

    final body = jsonDecode(response.body) as Map<String, dynamic>;
    expect(body['status'], 'degraded');
    expect(body['model_ready'], isFalse);
    expect(body['hint'], contains('ollama create'));
  });

  test('GET /api/memory/status lista config, sessões e modelos em RAM',
      () async {
    final response = await http.get(Uri.parse('$baseUrl/api/memory/status'));
    expect(response.statusCode, 200);

    final body = jsonDecode(response.body) as Map<String, dynamic>;
    expect((body['config'] as Map)['num_ctx'], 4096);
    expect((body['ollama_loaded_models'] as List).length, 1);
  });

  test('Etapas TODO da branch main retornam HTTP 501 orientativo', () async {
    final triageRes = await http.post(
      Uri.parse('$baseUrl/api/triage'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'message': 'Estou com dor de cabeça'}),
    );
    expect(triageRes.statusCode, 501);
    expect(triageRes.body, contains('Parte 2'));

    final streamRes = await http.post(
      Uri.parse('$baseUrl/api/chat/stream'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'message': 'Olá'}),
    );
    expect(streamRes.statusCode, 501);
    expect(streamRes.body, contains('Parte 3'));

    final agentRes = await http.post(
      Uri.parse('$baseUrl/api/agent'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'message': 'Quero agendar consulta'}),
    );
    expect(agentRes.statusCode, 501);
    expect(agentRes.body, contains('Parte 4'));

    final unloadRes = await http.post(
      Uri.parse('$baseUrl/api/memory/unload'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({}),
    );
    expect(unloadRes.statusCode, 501);
    expect(unloadRes.body, contains('Parte 5'));
  });

  test('ClinicRepository e ToolRegistry funcionam localmente para o workshop',
      () async {
    final repo = ClinicRepository();
    final registry = createClinicToolRegistry(repo);

    final patientRes =
        await registry.execute('buscar_paciente', {'consulta': 'Maria'});
    expect(patientRes['encontrado'], isTrue);

    final slotsRes = await registry.execute(
      'consultar_horarios_disponiveis',
      {'especialidade': 'cardiologia', 'periodo': 'manha'},
    );
    expect(slotsRes['total_disponiveis'], 1);

    final emergencyRes = await registry.execute(
      'verificar_protocolo_emergencia',
      {'sintomas': 'dor no peito e falta de ar'},
    );
    expect(emergencyRes['emergencia_detectada'], isTrue);
    expect(emergencyRes['acionar_samu_192'], isTrue);

    final bookRes = await registry.execute('agendar_consulta', {
      'paciente_id': 'PAC-001',
      'slot_id': 'SLOT-CAR-01',
      'motivo': 'Check-up',
    });
    expect(bookRes['sucesso'], isTrue);
    expect(repo.bookings.length, 1);
  });
}
