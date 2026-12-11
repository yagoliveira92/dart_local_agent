import '../data/clinic_repository.dart';
import '../models/tool_definition.dart';
import 'tool_registry.dart';

/// Ferramenta 1: Busca dados locais de um paciente no prontuário da clínica.
class BuscarPacienteTool implements AgentTool {
  BuscarPacienteTool(this._repository);

  final ClinicRepository _repository;

  @override
  ToolDefinition get definition => const ToolDefinition(
        name: 'buscar_paciente',
        description:
            'Busca um paciente cadastrado no prontuário local da Clínica VidaLocal por nome, ID (ex: PAC-001) ou CPF.',
        parametersSchema: {
          'type': 'object',
          'properties': {
            'consulta': {
              'type': 'string',
              'description':
                  'Nome completo/parcial, ID do paciente (ex: PAC-001) ou CPF.',
            },
          },
          'required': ['consulta'],
        },
      );

  @override
  Future<Map<String, dynamic>> execute(Map<String, dynamic> arguments) async {
    final query = (arguments['consulta'] ?? arguments['query'] ?? '').toString();
    if (query.trim().isEmpty) {
      return {
        'encontrado': false,
        'erro': 'Informe o nome, ID ou CPF do paciente no parâmetro "consulta".',
      };
    }

    final matches = _repository.findPatients(query);
    if (matches.isEmpty) {
      return {
        'encontrado': false,
        'mensagem': 'Nenhum paciente encontrado para "$query".',
      };
    }

    return {
      'encontrado': true,
      'total': matches.length,
      'pacientes': matches.map((p) => p.toJson()).toList(),
    };
  }
}

/// Ferramenta 2: Lista horários médicos disponíveis na agenda local.
class ConsultarHorariosTool implements AgentTool {
  ConsultarHorariosTool(this._repository);

  final ClinicRepository _repository;

  @override
  ToolDefinition get definition => const ToolDefinition(
        name: 'consultar_horarios_disponiveis',
        description:
            'Consulta horários disponíveis na agenda da Clínica VidaLocal para uma especialidade médica e período opcional.',
        parametersSchema: {
          'type': 'object',
          'properties': {
            'especialidade': {
              'type': 'string',
              'description':
                  'Especialidade desejada: cardiologia, clinica_geral, pediatria, ortopedia ou dermatologia.',
            },
            'periodo': {
              'type': 'string',
              'enum': ['manha', 'tarde'],
              'description': 'Filtro opcional de período: manha ou tarde.',
            },
          },
          'required': ['especialidade'],
        },
      );

  @override
  Future<Map<String, dynamic>> execute(Map<String, dynamic> arguments) async {
    final especialidade = arguments['especialidade']?.toString();
    final periodo = arguments['periodo']?.toString();

    final slots = _repository.findAvailableSlots(
      especialidade: especialidade,
      periodo: periodo,
    );

    return {
      'total_disponiveis': slots.length,
      'especialidade_consultada': especialidade ?? 'todas',
      'horarios': slots.map((s) => s.toJson()).toList(),
    };
  }
}

/// Ferramenta 3: Confirma o agendamento de uma consulta em um slot livre.
class AgendarConsultaTool implements AgentTool {
  AgendarConsultaTool(this._repository);

  final ClinicRepository _repository;

  @override
  ToolDefinition get definition => const ToolDefinition(
        name: 'agendar_consulta',
        description:
            'Agenda uma consulta médica para um paciente usando o ID do paciente (PAC-XXX) e o ID de um horário disponível (SLOT-XXX).',
        parametersSchema: {
          'type': 'object',
          'properties': {
            'paciente_id': {
              'type': 'string',
              'description': 'ID do paciente no prontuário (ex: PAC-001).',
            },
            'slot_id': {
              'type': 'string',
              'description':
                  'ID do horário obtido em consultar_horarios_disponiveis (ex: SLOT-CAR-01).',
            },
            'motivo': {
              'type': 'string',
              'description': 'Motivo resumido da consulta.',
            },
          },
          'required': ['paciente_id', 'slot_id', 'motivo'],
        },
      );

  @override
  Future<Map<String, dynamic>> execute(Map<String, dynamic> arguments) async {
    final pacienteId = (arguments['paciente_id'] ?? '').toString();
    final slotId = (arguments['slot_id'] ?? '').toString();
    final motivo = (arguments['motivo'] ?? 'Avaliação clínica').toString();

    if (pacienteId.trim().isEmpty || slotId.trim().isEmpty) {
      return {
        'sucesso': false,
        'erro': 'Os parâmetros "paciente_id" e "slot_id" são obrigatórios.',
      };
    }

    return _repository.bookAppointment(
      pacienteId: pacienteId,
      slotId: slotId,
      motivo: motivo,
    );
  }
}

/// Ferramenta 4: Verifica sinais de alerta e protocolo de emergência clínica.
class VerificarProtocoloEmergenciaTool implements AgentTool {
  VerificarProtocoloEmergenciaTool(this._repository);

  final ClinicRepository _repository;

  @override
  ToolDefinition get definition => const ToolDefinition(
        name: 'verificar_protocolo_emergencia',
        description:
            'Avalia sintomas relatados pelo paciente segundo o Protocolo de Manchester para identificar emergências médicas antes de agendar consultas.',
        parametersSchema: {
          'type': 'object',
          'properties': {
            'sintomas': {
              'type': 'string',
              'description':
                  'Descrição dos sintomas informados pelo paciente.',
            },
          },
          'required': ['sintomas'],
        },
      );

  @override
  Future<Map<String, dynamic>> execute(Map<String, dynamic> arguments) async {
    final sintomas = (arguments['sintomas'] ?? '').toString();
    if (sintomas.trim().isEmpty) {
      return {
        'erro': 'Informe os sintomas no parâmetro "sintomas".',
      };
    }
    return _repository.checkEmergencyProtocol(sintomas);
  }
}

/// Cria o registro padrão com todas as ferramentas locais da Clínica VidaLocal.
ToolRegistry createClinicToolRegistry(ClinicRepository repository) {
  return ToolRegistry([
    BuscarPacienteTool(repository),
    ConsultarHorariosTool(repository),
    AgendarConsultaTool(repository),
    VerificarProtocoloEmergenciaTool(repository),
  ]);
}
