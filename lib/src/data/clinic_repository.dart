/// Registro fictício de um paciente da Clínica VidaLocal (dados 100% locais).
class PatientRecord {
  const PatientRecord({
    required this.id,
    required this.nome,
    required this.cpf,
    required this.idade,
    required this.plano,
    required this.alergias,
    required this.historicoResumido,
  });

  final String id;
  final String nome;
  final String cpf;
  final int idade;
  final String plano;
  final List<String> alergias;
  final String historicoResumido;

  Map<String, dynamic> toJson() => {
        'id': id,
        'nome': nome,
        'cpf': cpf,
        'idade': idade,
        'plano': plano,
        'alergias': alergias,
        'historico_resumido': historicoResumido,
      };
}

/// Slot de agenda médica disponível ou reservado.
class AppointmentSlot {
  AppointmentSlot({
    required this.id,
    required this.especialidade,
    required this.medico,
    required this.dataHora,
    required this.periodo,
    this.disponivel = true,
  });

  final String id;
  final String especialidade;
  final String medico;
  final String dataHora;
  final String periodo;
  bool disponivel;

  Map<String, dynamic> toJson() => {
        'slot_id': id,
        'especialidade': especialidade,
        'medico': medico,
        'data_hora': dataHora,
        'periodo': periodo,
        'disponivel': disponivel,
      };
}

/// Consulta confirmada na Clínica VidaLocal.
class AppointmentBooking {
  const AppointmentBooking({
    required this.protocolo,
    required this.pacienteId,
    required this.pacienteNome,
    required this.slotId,
    required this.especialidade,
    required this.medico,
    required this.dataHora,
    required this.motivo,
    required this.criadoEm,
  });

  final String protocolo;
  final String pacienteId;
  final String pacienteNome;
  final String slotId;
  final String especialidade;
  final String medico;
  final String dataHora;
  final String motivo;
  final DateTime criadoEm;

  Map<String, dynamic> toJson() => {
        'protocolo': protocolo,
        'paciente_id': pacienteId,
        'paciente_nome': pacienteNome,
        'slot_id': slotId,
        'especialidade': especialidade,
        'medico': medico,
        'data_hora': dataHora,
        'motivo': motivo,
        'criado_em': criadoEm.toIso8601String(),
      };
}

/// Banco de dados local em memória da Clínica VidaLocal.
///
/// Mantém dados fictícios de pacientes, agenda e protocolos de emergência
/// exclusivamente na máquina local, simulando um prontuário protegido pela LGPD.
class ClinicRepository {
  ClinicRepository() {
    _seedData();
  }

  final List<PatientRecord> _patients = [];
  final List<AppointmentSlot> _slots = [];
  final List<AppointmentBooking> _bookings = [];
  int _bookingCounter = 1000;

  List<AppointmentBooking> get bookings => List.unmodifiable(_bookings);

  void _seedData() {
    _patients.addAll([
      const PatientRecord(
        id: 'PAC-001',
        nome: 'Maria Silva',
        cpf: '111.222.333-44',
        idade: 54,
        plano: 'VidaLocal Sênior',
        alergias: ['Dipirona'],
        historicoResumido: 'Hipertensão controlada com losartana 50mg/dia.',
      ),
      const PatientRecord(
        id: 'PAC-002',
        nome: 'João Pereira',
        cpf: '222.333.444-55',
        idade: 34,
        plano: 'VidaLocal Essencial',
        alergias: [],
        historicoResumido: 'Sem comorbidades crônicas registradas.',
      ),
      const PatientRecord(
        id: 'PAC-003',
        nome: 'Ana Costa',
        cpf: '333.444.555-66',
        idade: 8,
        plano: 'VidaLocal Família',
        alergias: ['Amoxicilina'],
        historicoResumido: 'Rinite alérgica sazonal em acompanhamento pediátrico.',
      ),
      const PatientRecord(
        id: 'PAC-004',
        nome: 'Carlos Souza',
        cpf: '444.555.666-77',
        idade: 42,
        plano: 'VidaLocal Empresarial',
        alergias: [],
        historicoResumido: 'Lombalgia mecânica prévia após prática esportiva.',
      ),
    ]);

    _slots.addAll([
      AppointmentSlot(
        id: 'SLOT-CAR-01',
        especialidade: 'cardiologia',
        medico: 'Dra. Helena Ribeiro',
        dataHora: 'Amanhã às 09:00',
        periodo: 'manha',
      ),
      AppointmentSlot(
        id: 'SLOT-CAR-02',
        especialidade: 'cardiologia',
        medico: 'Dr. Marcos Tavares',
        dataHora: 'Amanhã às 15:30',
        periodo: 'tarde',
      ),
      AppointmentSlot(
        id: 'SLOT-CLI-01',
        especialidade: 'clinica_geral',
        medico: 'Dr. Rafael Mendes',
        dataHora: 'Hoje às 16:00',
        periodo: 'tarde',
      ),
      AppointmentSlot(
        id: 'SLOT-CLI-02',
        especialidade: 'clinica_geral',
        medico: 'Dra. Camila Duarte',
        dataHora: 'Amanhã às 08:30',
        periodo: 'manha',
      ),
      AppointmentSlot(
        id: 'SLOT-PED-01',
        especialidade: 'pediatria',
        medico: 'Dra. Beatriz Nogueira',
        dataHora: 'Amanhã às 10:00',
        periodo: 'manha',
      ),
      AppointmentSlot(
        id: 'SLOT-ORT-01',
        especialidade: 'ortopedia',
        medico: 'Dr. Bruno Teixeira',
        dataHora: 'Amanhã às 14:00',
        periodo: 'tarde',
      ),
      AppointmentSlot(
        id: 'SLOT-DER-01',
        especialidade: 'dermatologia',
        medico: 'Dra. Larissa Freitas',
        dataHora: 'Depois de amanhã às 11:00',
        periodo: 'manha',
      ),
    ]);
  }

  /// Busca pacientes por ID, CPF (com ou sem máscara) ou trecho do nome.
  List<PatientRecord> findPatients(String query) {
    final normalized = _normalize(query);
    if (normalized.isEmpty) return const [];
    final digitsOnly = query.replaceAll(RegExp(r'\D'), '');

    return _patients.where((patient) {
      if (_normalize(patient.id) == normalized) return true;
      if (digitsOnly.isNotEmpty &&
          patient.cpf.replaceAll(RegExp(r'\D'), '') == digitsOnly) {
        return true;
      }
      return _normalize(patient.nome).contains(normalized);
    }).toList();
  }

  PatientRecord? findPatientById(String id) {
    final normalized = _normalize(id);
    for (final patient in _patients) {
      if (_normalize(patient.id) == normalized) return patient;
    }
    return null;
  }

  /// Lista horários disponíveis filtrando por especialidade e período opcional.
  List<AppointmentSlot> findAvailableSlots({
    String? especialidade,
    String? periodo,
  }) {
    final normSpec = _normalizeSpecialty(especialidade);
    final normPeriod = _normalize(periodo ?? '');

    return _slots.where((slot) {
      if (!slot.disponivel) return false;
      if (normSpec.isNotEmpty &&
          _normalizeSpecialty(slot.especialidade) != normSpec) {
        return false;
      }
      if (normPeriod.isNotEmpty && _normalize(slot.periodo) != normPeriod) {
        return false;
      }
      return true;
    }).toList();
  }

  /// Reserva um slot disponível para um paciente existente.
  Map<String, dynamic> bookAppointment({
    required String pacienteId,
    required String slotId,
    required String motivo,
  }) {
    final patient = findPatientById(pacienteId);
    if (patient == null) {
      return {
        'sucesso': false,
        'erro': 'Paciente "$pacienteId" não encontrado no prontuário local.',
      };
    }

    AppointmentSlot? targetSlot;
    for (final slot in _slots) {
      if (_normalize(slot.id) == _normalize(slotId)) {
        targetSlot = slot;
        break;
      }
    }

    if (targetSlot == null) {
      return {
        'sucesso': false,
        'erro': 'Horário "$slotId" não existe na agenda.',
      };
    }

    if (!targetSlot.disponivel) {
      return {
        'sucesso': false,
        'erro': 'O horário "${targetSlot.id}" já foi reservado anteriormente.',
      };
    }

    targetSlot.disponivel = false;
    _bookingCounter++;
    final booking = AppointmentBooking(
      protocolo: 'AGD-$_bookingCounter',
      pacienteId: patient.id,
      pacienteNome: patient.nome,
      slotId: targetSlot.id,
      especialidade: targetSlot.especialidade,
      medico: targetSlot.medico,
      dataHora: targetSlot.dataHora,
      motivo: motivo.trim().isEmpty ? 'Consulta clínica' : motivo.trim(),
      criadoEm: DateTime.now(),
    );
    _bookings.add(booking);

    return {
      'sucesso': true,
      'agendamento': booking.toJson(),
    };
  }

  /// Verifica se os sintomas relatados ativam um protocolo de emergência clínica.
  Map<String, dynamic> checkEmergencyProtocol(String sintomas) {
    final text = _normalize(sintomas);

    final redFlags = <String>[
      'dor no peito',
      'aperto no peito',
      'falta de ar',
      'dispneia',
      'desmaio',
      'convulsao',
      'avc',
      'paralisia',
      'sangramento intenso',
      'braco esquerdo',
      'inconsciente',
    ];

    final orangeFlags = <String>[
      'febre alta',
      '39',
      '40',
      'vomito persistente',
      'dor abdominal intensa',
      'crise asmática',
      'crise asmatica',
    ];

    final matchedRed = redFlags.where(text.contains).toList();
    if (matchedRed.isNotEmpty) {
      return {
        'classificacao_manchester': 'VERMELHO - Emergência',
        'emergencia_detectada': true,
        'acionar_samu_192': true,
        'sinais_identificados': matchedRed,
        'conduta_obrigatoria':
            'Encaminhar imediatamente ao pronto-socorro ou acionar o SAMU (192). Não aguardar agendamento ambulatorial.',
      };
    }

    final matchedOrange = orangeFlags.where(text.contains).toList();
    if (matchedOrange.isNotEmpty) {
      return {
        'classificacao_manchester': 'LARANJA - Muito Urgente',
        'emergencia_detectada': false,
        'acionar_samu_192': false,
        'sinais_identificados': matchedOrange,
        'conduta_obrigatoria':
            'Priorizar atendimento presencial no mesmo dia em pronto atendimento.',
      };
    }

    return {
      'classificacao_manchester': 'VERDE / AMARELO - Atendimento Ambulatorial',
      'emergencia_detectada': false,
      'acionar_samu_192': false,
      'sinais_identificados': <String>[],
      'conduta_obrigatoria':
          'Seguir com agendamento regular conforme especialidade indicada e orientar retorno se houver piora.',
    };
  }

  String _normalize(String input) {
    return input
        .trim()
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('à', 'a')
        .replaceAll('ã', 'a')
        .replaceAll('â', 'a')
        .replaceAll('é', 'e')
        .replaceAll('ê', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ô', 'o')
        .replaceAll('õ', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('ç', 'c');
  }

  String _normalizeSpecialty(String? raw) {
    final norm = _normalize(raw ?? '').replaceAll(' ', '_');
    return switch (norm) {
      'clinico_geral' || 'clinica' || 'geral' => 'clinica_geral',
      'cardio' => 'cardiologia',
      'orto' => 'ortopedia',
      'dermato' => 'dermatologia',
      _ => norm,
    };
  }
}
