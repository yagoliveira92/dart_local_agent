/// Níveis de urgência clínica inspirados no Protocolo de Manchester.
enum TriageUrgency {
  baixa,
  media,
  alta,
  emergencia;

  static TriageUrgency fromString(String? raw) {
    final normalized = (raw ?? '')
        .trim()
        .toLowerCase()
        .replaceAll('é', 'e')
        .replaceAll('ê', 'e')
        .replaceAll('á', 'a');

    return switch (normalized) {
      'emergencia' || 'vermelho' => TriageUrgency.emergencia,
      'alta' || 'laranja' => TriageUrgency.alta,
      'media' || 'amarelo' => TriageUrgency.media,
      'baixa' || 'verde' || 'azul' => TriageUrgency.baixa,
      _ => TriageUrgency.media,
    };
  }
}

/// Resultado estruturado da triagem clínica gerado pelo modelo local.
class TriageResult {
  const TriageResult({
    required this.urgencia,
    required this.especialidade,
    required this.resumoClinico,
    required this.sinaisAlerta,
    required this.recomendacaoImediata,
    required this.requerAtendimentoImediato,
  });

  final TriageUrgency urgencia;
  final String especialidade;
  final String resumoClinico;
  final List<String> sinaisAlerta;
  final String recomendacaoImediata;
  final bool requerAtendimentoImediato;

  /// JSON Schema estrito passado no campo `format` do `POST /api/chat`.
  static Map<String, dynamic> get jsonSchema => {
        'type': 'object',
        'additionalProperties': false,
        'properties': {
          'urgencia': {
            'type': 'string',
            'enum': ['baixa', 'media', 'alta', 'emergencia'],
            'description':
                'Nível de urgência clínica baseado nos sintomas descritos.',
          },
          'especialidade': {
            'type': 'string',
            'description':
                'Especialidade médica recomendada (ex: cardiologia, clinica_geral, pediatria, ortopedia, dermatologia, pronto_socorro).',
          },
          'resumo_clinico': {
            'type': 'string',
            'description':
                'Resumo objetivo da queixa principal do paciente em português.',
          },
          'sinais_alerta': {
            'type': 'array',
            'items': {'type': 'string'},
            'description':
                'Lista de sinais de alerta identificados no relato (vazia se nenhum).',
          },
          'recomendacao_imediata': {
            'type': 'string',
            'description':
                'Orientação prática e segura sem emitir diagnóstico médico definitivo.',
          },
          'requer_atendimento_imediato': {
            'type': 'boolean',
            'description':
                'True se o paciente deve procurar emergência ou acionar o SAMU 192 imediatamente.',
          },
        },
        'required': [
          'urgencia',
          'especialidade',
          'resumo_clinico',
          'sinais_alerta',
          'recomendacao_imediata',
          'requer_atendimento_imediato',
        ],
      };

  factory TriageResult.fromJson(Map<String, dynamic> json) {
    final rawAlerts = json['sinais_alerta'];
    final alerts = rawAlerts is List
        ? rawAlerts.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : <String>[];

    final urgency = TriageUrgency.fromString(json['urgencia']?.toString());
    final rawImmediate = json['requer_atendimento_imediato'];
    final requiresImmediate = rawImmediate is bool
        ? rawImmediate
        : urgency == TriageUrgency.emergencia;

    return TriageResult(
      urgencia: urgency,
      especialidade: json['especialidade']?.toString().trim().isNotEmpty == true
          ? json['especialidade'].toString().trim()
          : 'clinica_geral',
      resumoClinico: json['resumo_clinico']?.toString().trim() ?? '',
      sinaisAlerta: alerts,
      recomendacaoImediata:
          json['recomendacao_imediata']?.toString().trim() ??
              'Procure avaliação médica presencial para conduta adequada.',
      requerAtendimentoImediato: requiresImmediate,
    );
  }

  Map<String, dynamic> toJson() => {
        'urgencia': urgencia.name,
        'especialidade': especialidade,
        'resumo_clinico': resumoClinico,
        'sinais_alerta': sinaisAlerta,
        'recomendacao_imediata': recomendacaoImediata,
        'requer_atendimento_imediato': requerAtendimentoImediato,
      };
}
