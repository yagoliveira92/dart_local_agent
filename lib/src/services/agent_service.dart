import '../config/agent_config.dart';
import '../memory/context_window_manager.dart';
import '../ollama/ollama_client.dart';
import '../tools/tool_registry.dart';

/// Registro auditável de uma ferramenta executada durante o loop do agente.
class ExecutedToolRecord {
  const ExecutedToolRecord({
    required this.name,
    required this.arguments,
    required this.result,
  });

  final String name;
  final Map<String, dynamic> arguments;
  final Map<String, dynamic> result;

  Map<String, dynamic> toJson() => {
        'name': name,
        'arguments': arguments,
        'result': result,
      };
}

/// Resultado final da execução do loop agêntico (`POST /api/agent`).
class AgentExecutionResult {
  const AgentExecutionResult({
    required this.sessionId,
    required this.answer,
    required this.iterations,
    required this.toolsExecuted,
    required this.contextUsage,
    required this.model,
    required this.totalPromptTokens,
    required this.totalCompletionTokens,
  });

  final String sessionId;
  final String answer;
  final int iterations;
  final List<ExecutedToolRecord> toolsExecuted;
  final Map<String, dynamic> contextUsage;
  final String model;
  final int totalPromptTokens;
  final int totalCompletionTokens;

  Map<String, dynamic> toJson() => {
        'session_id': sessionId,
        'answer': answer,
        'iterations': iterations,
        'tools_executed': toolsExecuted.map((t) => t.toJson()).toList(),
        'context_usage': contextUsage,
        'metrics': {
          'model': model,
          'total_prompt_tokens': totalPromptTokens,
          'total_completion_tokens': totalCompletionTokens,
        },
      };
}

/// Serviço da Parte 4: Orquestrador agêntico com Tool Calling em loop (ReAct).
class AgentService {
  const AgentService({
    required this.config,
    required this.ollamaClient,
    required this.toolRegistry,
    required this.contextWindowManager,
  });

  final AgentConfig config;
  final OllamaClient ollamaClient;
  final ToolRegistry toolRegistry;
  final ContextWindowManager contextWindowManager;

  static const String systemPrompt = '''
Você é o agente autônomo de atendimento da Clínica VidaLocal.
Você tem acesso a ferramentas locais para consultar prontuários, checar protocolos de emergência, listar horários e agendar consultas.

Regras obrigatórias:
1. Antes de agendar qualquer consulta quando o paciente relatar sintomas, chame `verificar_protocolo_emergencia`.
2. Se o protocolo indicar emergência (SAMU 192), NÃO agende consulta ambulatorial: oriente atendimento de emergência imediatamente.
3. Para consultar dados de paciente ou agendar, use sempre as ferramentas disponíveis; nunca invente IDs, médicos ou horários.
4. Responda ao paciente em português do Brasil de forma clara, humana e objetiva, informando o protocolo quando um agendamento for concluído.
''';

  Future<AgentExecutionResult> run({
    required String sessionId,
    required String userMessage,
  }) async {
    // TODO(Parte 4): Implemente o loop agêntico (Tool Calling) até `config.maxAgentIterations`.
    // Passos esperados:
    // 1. Adicione `ChatMessage.user(userMessage)` na sessão via `contextWindowManager`.
    // 2. Em um `for (var iteration = 1; iteration <= config.maxAgentIterations; iteration++)`:
    //    a) Monte a janela controlada com `contextWindowManager.buildWindow(...)`.
    //    b) Chame `ollamaClient.chat(messages: window.messages, tools: toolRegistry.ollamaSchemas, temperature: 0.2)`.
    //    c) Acumule `promptEvalCount` e `evalCount`.
    //    d) Se `response.message.hasToolCalls`:
    //       - Salve `response.message` na sessão.
    //       - Para cada `toolCall`, execute `await toolRegistry.execute(...)`,
    //         registre em `ExecutedToolRecord` e salve `ChatMessage.tool(...)` na sessão.
    //       - Continue para a próxima iteração.
    //    e) Se não houver `toolCalls`:
    //       - Salve a resposta do assistente na sessão e retorne `AgentExecutionResult`.
    // 3. Se atingir `config.maxAgentIterations`, retorne uma resposta segura de fallback.
    throw UnimplementedError(
      'Parte 4: implemente AgentService.run em lib/src/services/agent_service.dart',
    );
  }
}
