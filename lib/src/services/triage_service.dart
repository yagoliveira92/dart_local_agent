import '../models/triage_result.dart';
import '../ollama/ollama_client.dart';

/// Resposta completa do endpoint `POST /api/triage`.
class TriageResponse {
  const TriageResponse({
    required this.result,
    required this.model,
    required this.promptTokens,
    required this.completionTokens,
    required this.durationMs,
  });

  final TriageResult result;
  final String model;
  final int promptTokens;
  final int completionTokens;
  final int durationMs;

  Map<String, dynamic> toJson() => {
        'triage': result.toJson(),
        'metrics': {
          'model': model,
          'prompt_tokens': promptTokens,
          'completion_tokens': completionTokens,
          'duration_ms': durationMs,
        },
      };
}

/// Serviço da Parte 2: Triagem clínica estruturada com JSON Schema no Ollama.
class TriageService {
  const TriageService({required this.ollamaClient});

  final OllamaClient ollamaClient;

  static const int defaultNumPredict = 2048;

  static const String systemPrompt = '''
Você é um especialista em triagem clínica inicial da Clínica VidaLocal.
Analise a mensagem do paciente e classifique a urgência estritamente conforme o schema JSON exigido.
Regras:
- Nunca emita diagnóstico médico definitivo ou prescrição de medicamentos.
- Sintomas como dor no peito, falta de ar intensa, desmaio ou sinais de AVC devem receber urgência "emergencia" e requer_atendimento_imediato = true.
- Responda apenas com o objeto JSON válido em português do Brasil.
''';

  Future<TriageResponse> analyzePatientMessage(String message) async {
    // TODO(Parte 2): Implemente a triagem estruturada chamando `ollamaClient.chat`.
    // Dicas:
    // 1. Monte `[ChatMessage.system(systemPrompt), ChatMessage.user(message)]`.
    // 2. Passe `format: TriageResult.jsonSchema`, `temperature: 0.1` e `numPredict: defaultNumPredict`.
    // 3. Remova eventuais cercas ```json, valide se o conteúdo não está vazio e capture
    //    `FormatException` no `jsonDecode` lançando `OllamaException` (verifique `response.doneReason == 'length'`),
    //    para que truncamento do modelo não seja mascarado como HTTP 400.
    // 4. Converta para `TriageResult.fromJson(...)` e retorne `TriageResponse`.
    throw UnimplementedError(
      'Parte 2: implemente TriageService.analyzePatientMessage em lib/src/services/triage_service.dart',
    );
  }
}
