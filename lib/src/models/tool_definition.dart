/// Descreve a assinatura JSON Schema de uma ferramenta para o Ollama.
class ToolDefinition {
  const ToolDefinition({
    required this.name,
    required this.description,
    required this.parametersSchema,
  });

  final String name;
  final String description;
  final Map<String, dynamic> parametersSchema;

  /// Serializa no formato nativo esperado pelo campo `tools` de `/api/chat`.
  Map<String, dynamic> toOllamaSchema() => {
        'type': 'function',
        'function': {
          'name': name,
          'description': description,
          'parameters': parametersSchema,
        },
      };
}

/// Contrato que toda ferramenta executável pelo agente deve implementar.
abstract interface class AgentTool {
  ToolDefinition get definition;

  Future<Map<String, dynamic>> execute(Map<String, dynamic> arguments);
}
