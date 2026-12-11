import 'dart:io';

import 'package:dart_local_agent/dart_local_agent.dart';
import 'package:shelf/shelf_io.dart';

Future<void> main(List<String> args) async {
  final config = AgentConfig.fromEnvironment();
  final repository = ClinicRepository();
  final toolRegistry = createClinicToolRegistry(repository);
  final ollamaClient = OllamaClient(config: config);
  final contextWindowManager = ContextWindowManager();

  final triageService = TriageService(ollamaClient: ollamaClient);
  final chatStreamService = ChatStreamService(
    config: config,
    ollamaClient: ollamaClient,
    contextWindowManager: contextWindowManager,
  );
  final agentService = AgentService(
    config: config,
    ollamaClient: ollamaClient,
    toolRegistry: toolRegistry,
    contextWindowManager: contextWindowManager,
  );

  final handler = createAgentHandler(
    config: config,
    ollamaClient: ollamaClient,
    triageService: triageService,
    chatStreamService: chatStreamService,
    agentService: agentService,
    contextWindowManager: contextWindowManager,
    includeLogMiddleware: true,
  );

  final server = await serve(handler, InternetAddress.anyIPv4, config.port);
  print('==============================================================');
  print(' Clínica VidaLocal — Microsserviço Agêntico 100% Local (Dart)');
  print('==============================================================');
  print(' Servidor HTTP : http://localhost:${server.port}');
  print(' Ollama Host   : ${config.ollamaHost}');
  print(' Modelo        : ${config.ollamaModel}');
  print(' Janela num_ctx: ${config.numCtx} | keep_alive: ${config.keepAlive}');
  print(' Ferramentas   : ${toolRegistry.toolNames.join(', ')}');
  print('==============================================================');

  Future<void> shutdown() async {
    print('\nEncerrando servidor Clínica VidaLocal...');
    await server.close(force: true);
    ollamaClient.close();
    exit(0);
  }

  ProcessSignal.sigint.watch().listen((_) => shutdown());
  if (!Platform.isWindows) {
    ProcessSignal.sigterm.watch().listen((_) => shutdown());
  }
}
