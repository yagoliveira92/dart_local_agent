import '../models/tool_definition.dart';

/// Registro central de ferramentas locais que o modelo Gemma 4 pode invocar.
class ToolRegistry {
  ToolRegistry([Iterable<AgentTool> tools = const []]) {
    for (final tool in tools) {
      register(tool);
    }
  }

  final Map<String, AgentTool> _tools = {};

  void register(AgentTool tool) {
    _tools[tool.definition.name] = tool;
  }

  bool get isEmpty => _tools.isEmpty;

  List<String> get toolNames => List.unmodifiable(_tools.keys);

  /// Lista de schemas no formato esperado por `POST /api/chat` (`tools`).
  List<Map<String, dynamic>> get ollamaSchemas =>
      _tools.values.map((tool) => tool.definition.toOllamaSchema()).toList();

  /// Executa uma ferramenta registrada de forma resiliente, sem derrubar o agente.
  Future<Map<String, dynamic>> execute(
    String name,
    Map<String, dynamic> arguments,
  ) async {
    final tool = _tools[name];
    if (tool == null) {
      return {
        'erro': 'Ferramenta "$name" não registrada.',
        'ferramentas_disponiveis': toolNames,
      };
    }

    try {
      return await tool.execute(arguments);
    } catch (e) {
      return {
        'erro': 'Falha ao executar ferramenta "$name": $e',
      };
    }
  }
}
