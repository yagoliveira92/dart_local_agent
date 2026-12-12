import 'dart:convert';

import 'package:dart_local_agent/dart_local_agent.dart';
import 'package:test/test.dart';

import 'helpers/fake_ollama_server.dart';

void main() {
  late FakeOllamaServer fakeOllama;
  late AgentConfig config;
  late OllamaClient ollamaClient;
  late ClinicRepository repository;
  late ToolRegistry toolRegistry;
  late ContextWindowManager contextManager;

  setUp(() async {
    fakeOllama = FakeOllamaServer();
    await fakeOllama.start();

    config = AgentConfig(
      ollamaHost: fakeOllama.baseUrl,
      ollamaModel: 'vidalocal-agent',
      numCtx: 4096,
      keepAlive: '5m',
      maxContextTokens: 3000,
      maxAgentIterations: 5,
    );

    ollamaClient = OllamaClient(config: config);
    repository = ClinicRepository();
    toolRegistry = createClinicToolRegistry(repository);
    contextManager = ContextWindowManager();
  });

  tearDown(() async {
    ollamaClient.close();
    await fakeOllama.close();
  });

  test('Triagem envia JSON Schema em format sem misturar tools', () async {
    final triageService = TriageService(ollamaClient: ollamaClient);
    final result = await triageService.analyzePatientMessage(
      'Estou com uma mancha seca leve no braço.',
    );

    expect(result.result.urgencia, TriageUrgency.baixa);
    expect(result.result.especialidade, 'dermatologia');
    expect(result.promptTokens, 85);

    final sentBody =
        fakeOllama.recordedRequests.last['body'] as Map<String, dynamic>;
    expect(sentBody['format'], isA<Map>());
    expect(sentBody.containsKey('tools'), isFalse);
    expect(sentBody.containsKey('think'), isFalse);
    expect((sentBody['options'] as Map)['num_ctx'], 4096);
    expect((sentBody['options'] as Map)['num_predict'], 2048);
    expect(sentBody['keep_alive'], '5m');
  });

  test('Triagem lança OllamaException quando conteúdo vem vazio por num_predict',
      () async {
    fakeOllama.forcedTriageContent = '';
    fakeOllama.forcedDoneReason = 'length';
    final triageService = TriageService(ollamaClient: ollamaClient);

    await expectLater(
      () => triageService.analyzePatientMessage(
        'Vermelhidão na região da axila que não dói',
      ),
      throwsA(
        isA<OllamaException>()
            .having((e) => e.message, 'message', contains('num_predict')),
      ),
    );
  });

  test('Triagem lança OllamaException quando JSON vem truncado por num_predict',
      () async {
    fakeOllama.forcedTriageContent = '{"urgencia": "baixa"';
    fakeOllama.forcedDoneReason = 'length';
    final triageService = TriageService(ollamaClient: ollamaClient);

    await expectLater(
      () => triageService.analyzePatientMessage(
        'Vermelhidão na região da axila que não dói',
      ),
      throwsA(
        isA<OllamaException>()
            .having((e) => e.message, 'message', contains('num_predict')),
      ),
    );
  });

  test('ChatStreamService emite tokens em ordem e evento done final', () async {
    final streamService = ChatStreamService(
      config: config,
      ollamaClient: ollamaClient,
      contextWindowManager: contextManager,
    );

    final events = await streamService
        .streamReply(sessionId: 'stream-test', userMessage: 'Oi!')
        .toList();

    final tokenText = events
        .where((e) => e.type == 'token')
        .map((e) => e.data['text'] as String)
        .join();
    expect(tokenText, 'Olá! Na Clínica VidaLocal seu atendimento é 100% local.');

    final doneEvent = events.last;
    expect(doneEvent.type, 'done');
    expect(doneEvent.data['prompt_tokens'], 42);
    expect(contextManager.getHistory('stream-test').length, 2);
  });

  test('AgentService executa fluxo multi-step e persiste agendamento real',
      () async {
    final agentService = AgentService(
      config: config,
      ollamaClient: ollamaClient,
      toolRegistry: toolRegistry,
      contextWindowManager: contextManager,
    );

    final result = await agentService.run(
      sessionId: 'workflow-1',
      userMessage: 'Sou Maria Silva e preciso agendar cardiologia pela manhã.',
    );

    expect(result.iterations, 4);
    expect(
      result.toolsExecuted.map((t) => t.name).toList(),
      [
        'buscar_paciente',
        'consultar_horarios_disponiveis',
        'agendar_consulta',
      ],
    );
    expect(repository.bookings.length, 1);
    expect(repository.bookings.first.pacienteId, 'PAC-001');
    expect(repository.bookings.first.slotId, 'SLOT-CAR-01');

    // Confirma que o histórico salvo contém system -> user -> 3 pares assistant/tool -> assistant final
    final history = contextManager.getHistory('workflow-1');
    expect(history.where((m) => m.role == 'tool').length, 3);
    expect(history.last.role, 'assistant');
    expect(history.last.content, contains('AGD-1001'));
  });

  test('AgentService respeita maxAgentIterations evitando loop infinito',
      () async {
    fakeOllama.forceEndlessToolLoop = true;
    final restrictedConfig = AgentConfig(
      ollamaHost: fakeOllama.baseUrl,
      ollamaModel: 'vidalocal-agent',
      maxAgentIterations: 3,
    );
    final restrictedClient = OllamaClient(config: restrictedConfig);
    addTearDown(restrictedClient.close);

    final agentService = AgentService(
      config: restrictedConfig,
      ollamaClient: restrictedClient,
      toolRegistry: toolRegistry,
      contextWindowManager: contextManager,
    );

    final result = await agentService.run(
      sessionId: 'loop-guard',
      userMessage: 'Teste de limite',
    );

    expect(result.iterations, 3);
    expect(result.toolsExecuted.length, 3);
    expect(result.answer, contains('limite máximo de iterações'));
  });

  test('OllamaClient.unloadModel envia keep_alive: 0 e limpa modelo da RAM',
      () async {
    expect(fakeOllama.modelLoadedInRam, isTrue);
    await ollamaClient.unloadModel();
    expect(fakeOllama.modelLoadedInRam, isFalse);

    final lastReq = fakeOllama.recordedRequests.last;
    expect(lastReq['path'], '/api/generate');
    final body = lastReq['body'] as Map<String, dynamic>;
    expect(jsonEncode(body), contains('"keep_alive":0'));
  });
}
