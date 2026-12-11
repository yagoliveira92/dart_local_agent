import 'dart:convert';

import '../models/chat_message.dart';
import '../models/ollama_models.dart';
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

  static const String systemPrompt = '''
Você é um especialista em triagem clínica inicial da Clínica VidaLocal.
Analise a mensagem do paciente e classifique a urgência estritamente conforme o schema JSON exigido.
Regras:
- Nunca emita diagnóstico médico definitivo ou prescrição de medicamentos.
- Sintomas como dor no peito, falta de ar intensa, desmaio ou sinais de AVC devem receber urgência "emergencia" e requer_atendimento_imediato = true.
- Responda apenas com o objeto JSON válido em português do Brasil.
''';

  Future<TriageResponse> analyzePatientMessage(String message) async {
    final response = await ollamaClient.chat(
      messages: [
        ChatMessage.system(systemPrompt),
        ChatMessage.user(message),
      ],
      format: TriageResult.jsonSchema,
      temperature: 0.1,
    );

    final cleaned = _stripMarkdownCodeFences(response.message.content);
    final decoded = jsonDecode(cleaned);
    if (decoded is! Map) {
      throw const OllamaException(
        'O modelo não retornou um objeto JSON válido na triagem.',
      );
    }

    final result = TriageResult.fromJson(Map<String, dynamic>.from(decoded));
    return TriageResponse(
      result: result,
      model: response.model,
      promptTokens: response.promptEvalCount,
      completionTokens: response.evalCount,
      durationMs: response.durationMs,
    );
  }

  String _stripMarkdownCodeFences(String raw) {
    final trimmed = raw.trim();
    if (!trimmed.startsWith('```')) return trimmed;

    final lines = trimmed.split('\n');
    if (lines.length >= 2 && lines.last.trim().startsWith('```')) {
      return lines.sublist(1, lines.length - 1).join('\n').trim();
    }
    return trimmed;
  }
}
