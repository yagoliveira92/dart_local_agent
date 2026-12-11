import 'package:dart_local_agent/dart_local_agent.dart';
import 'package:test/test.dart';

void main() {
  group('ContextWindowManager', () {
    test('sempre preserva systemPrompt no índice 0 e descarta mensagens antigas',
        () {
      final manager = ContextWindowManager();
      const systemPrompt = 'Você é o assistente da Clínica VidaLocal.';

      for (var i = 1; i <= 10; i++) {
        manager.addMessage(
          'sessao-1',
          ChatMessage.user(
            'Mensagem longa número $i com detalhes clínicos do paciente para consumir tokens.',
          ),
        );
      }

      final window = manager.buildWindow(
        'sessao-1',
        systemPrompt: systemPrompt,
        maxTokens: 120,
      );

      expect(window.messages.first.role, 'system');
      expect(window.messages.first.content, systemPrompt);
      expect(window.estimatedTokens, lessThanOrEqualTo(120));
      expect(window.droppedMessages, greaterThan(0));
      expect(window.messages.last.content, contains('número 10'));
    });

    test('nunca deixa mensagem role=tool órfã no início da janela recortada',
        () {
      final manager = ContextWindowManager();
      const systemPrompt = 'System prompt curto.';

      // Turno 1 antigo (com tool call + resposta tool)
      manager.addMessage('s-tool', ChatMessage.user('Buscar Maria'));
      manager.addMessage(
        's-tool',
        ChatMessage.assistant(
          '',
          toolCalls: const [
            ToolCall(
              function: ToolCallFunction(
                name: 'buscar_paciente',
                arguments: {'consulta': 'Maria'},
              ),
            ),
          ],
        ),
      );
      manager.addMessage(
        's-tool',
        ChatMessage.tool(
          toolName: 'buscar_paciente',
          content: '{"encontrado": true, "nome": "Maria Silva"}',
        ),
      );

      // Turno 2 mais recente que cabe no orçamento junto com apenas o tool antigo
      manager.addMessage('s-tool', ChatMessage.user('Qual horário livre?'));
      manager.addMessage(
        's-tool',
        ChatMessage.assistant('Temos amanhã às 09:00 com Dra. Helena.'),
      );

      final systemTokens = ContextWindowManager.estimateMessageTokens(
        ChatMessage.system(systemPrompt),
      );
      final toolTokens = ContextWindowManager.estimateMessageTokens(
        manager.getHistory('s-tool')[2],
      );
      final recentTokens = ContextWindowManager.estimateMessageTokens(
            manager.getHistory('s-tool')[3],
          ) +
          ContextWindowManager.estimateMessageTokens(
            manager.getHistory('s-tool')[4],
          );

      // Orçamento exatamente suficiente para system + recent + tool antigo,
      // mas NÃO suficiente para o assistant(toolCalls) anterior.
      final budget = systemTokens + recentTokens + toolTokens;

      final window = manager.buildWindow(
        's-tool',
        systemPrompt: systemPrompt,
        maxTokens: budget,
      );

      // A mensagem logo após o systemPrompt NÃO pode ser 'tool'.
      expect(window.messages.length, 3);
      expect(window.messages[0].role, 'system');
      expect(window.messages[1].role, 'user');
      expect(window.messages[2].role, 'assistant');
      expect(window.droppedMessages, 3);
    });

    test('aplica despejo LRU quando ultrapassa maxSessions', () {
      final manager = ContextWindowManager(maxSessions: 2);
      manager.addMessage('s1', ChatMessage.user('oi 1'));
      manager.addMessage('s2', ChatMessage.user('oi 2'));
      // Atualiza s1 como mais recente -> s2 passa a ser a mais antiga
      manager.addMessage('s1', ChatMessage.assistant('olá 1'));
      // Adiciona s3 -> deve despejar s2
      manager.addMessage('s3', ChatMessage.user('oi 3'));

      expect(manager.getHistory('s1'), isNotEmpty);
      expect(manager.getHistory('s2'), isEmpty);
      expect(manager.getHistory('s3'), isNotEmpty);
    });
  });
}
