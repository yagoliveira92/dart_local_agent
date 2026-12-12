# Guia do Instrutor — Workshop: Agentes de IA 100% Locais com Dart, Ollama e Gemma

Este documento é o **roteiro completo de condução** para o instrutor ministrar o hands-on **"Clínica VidaLocal — Microsserviço Agêntico 100% Local"** em **90 minutos** (com guia de corte para **60 minutos**).

---

## 1. Visão Geral e Objetivos de Aprendizagem

Ao final do workshop, cada participante terá construído e validado na própria máquina um microsserviço HTTP em **Dart puro** (`shelf` + `http`) integrado a um modelo **Gemma 4** local via **Ollama**, dominando:

1. Customização de comportamento, parâmetros e orçamento de memória por meio de **`Modelfile`**.
2. Geração de **respostas estruturadas em JSON** usando `format` com **JSON Schema** estrito.
3. Integração assíncrona em Dart com **streaming de tokens** (NDJSON do Ollama -> SSE no Shelf).
4. Construção de um **loop agêntico (ReAct)** com **Tool Calling** seguro e auditável.
5. Estratégias práticas de **controle da janela de contexto** (`num_ctx` + janela deslizante) e **gestão de memória RAM** (`keep_alive: 0`, `/api/ps`).

---

## 2. Preparação Pré-Workshop (Checklist do Instrutor)

### 48h antes do evento
- Envie aos participantes o comando para pré-baixar o modelo (evita saturar o Wi-Fi da sala com downloads de ~4.6 GB simultâneos):
  ```bash
  ollama pull gemma4:e2b
  ```
- Peça que garantam **Dart SDK >= 3.14.2**, **Ollama** instalado e **Git** configurado.

### 30 min antes de começar
- Verifique que você está com o repositório em mãos e com as duas branches (`main` e `complete`):
  ```bash
  git branch -a
  ```
- Deixe a branch **`main`** aberta no editor para acompanhar a turma passo a passo.
- Tenha um segundo terminal aberto com a branch `complete` ou um `git diff` pronto caso precise resgatar algum aluno (`git checkout complete -- <arquivo>`).
- **Plano B (se o Wi-Fi cair ou alguém estiver com máquina sem RAM suficiente):** A suíte `dart test` usa o [`FakeOllamaServer`](test/helpers/fake_ollama_server.dart), permitindo validar todo o código das Partes 2 a 5 offline e em milissegundos!

---

## 3. Cronograma Sugerido (90 min vs. 60 min)

| Bloco | Tema | Tempo (90 min) | Tempo (60 min) |
| :--- | :--- | :---: | :---: |
| **Abertura** | Storytelling "Clínica VidaLocal" + Setup + `GET /api/health` | 10 min | 8 min |
| **Parte 1** | `Modelfile`, `num_ctx`, `temperature` e criação de `vidalocal-agent` | 12 min | 8 min |
| **Parte 2** | `OllamaClient.chat` + Triagem estruturada em JSON Schema | 18 min | 12 min |
| **Parte 3** | `OllamaClient.chatStream` + Streaming SSE sem buffering | 18 min | 12 min |
| **Parte 4** | Loop agêntico com Tool Calling (`AgentService.run`) | 20 min | 12 min |
| **Parte 5** | Janela de contexto deslizante, RAM (`keep_alive: 0`) e fechamento | 12 min | 8 min |

> **Como encurtar para 60 minutos sem perder aprendizado:**
> - Na **Parte 2**, entregue ou copie rápido o `OllamaClient.chat` e foque a explicação no `TriageResult.jsonSchema` e na regra de nunca misturar `format` e `tools`.
> - Na **Parte 5**, faça *live-coding* do `unloadModel()` (`keep_alive: 0`), demonstre o problema da janela infinita em `GET /api/memory/status` e mostre o algoritmo de `buildWindow` comparando com `git diff main..complete -- lib/src/memory/context_window_manager.dart`.

---

## 4. Roteiro Detalhado de Condução

### Abertura — Storytelling e Setup (10 min)

**Fala sugerida:**
> *"Imaginem a Clínica VidaLocal: todo dia chegam mensagens de pacientes relatando dor no peito, febre, alergias e pedidos de agendamento. Mandar prontuários e CPFs para uma nuvem externa traz risco de LGPD, custo variável por token em dólar e dependência total de internet. Hoje vamos construir em Dart puro um microsserviço agêntico que roda 100% na máquina local, com custo zero de nuvem e privacidade garantida."*

**Ações com a turma:**
1. Mostre a estrutura do projeto e explique que `ClinicRepository`, `ClinicTools` e o servidor `Shelf` já estão prontos para o foco ficar em IA local e engenharia agêntica.
2. Peça para rodarem:
   ```bash
   dart pub get
   dart test
   dart run bin/server.dart
   ```
3. Peça para baterem em `GET http://localhost:8080/api/health` e `POST http://localhost:8080/api/triage` (que retorna `501` propositalmente).

**Checkpoint:** Todo mundo vendo o servidor responder na porta `8080`.

---

### Parte 1 — Identidade, Segurança Clínica e `Modelfile` (12 min)

**Conceitos-chave para explicar:**
- O `Modelfile` é o "Dockerfile" do modelo: encapsula pesos base (`FROM`), hiperparâmetros de runtime (`PARAMETER`) e contrato comportamental (`SYSTEM`).
- **Por que `gemma4:e2b` (e não `gemma3:4b`)?** Modelos `gemma3` padrão no Ollama não possuem template/flag nativo de `tools` (retornam `"does not support tools"`). A família **Gemma 4** já traz suporte nativo a *function calling* e ótimo desempenho em hardware modesto (~6 GB de RAM para `e2b`).
- **`num_ctx 4096`:** Não deixe o modelo alocar 128K de contexto à toa — o KV-Cache cresce com `num_ctx` e pode travar notebooks de 8 GB.
- **`temperature 0.2`:** Reduz alucinações em triagem clínica e argumentos de ferramentas.
- **`num_predict 2048`:** Tokens de raciocínio (*thinking*) do Gemma 4 compartilham o orçamento de `num_predict`, portanto valores baixos como `512` podem truncar o JSON estruturado (`done_reason: "length"`).

**Live-coding em [`ollama/Modelfile`](ollama/Modelfile):**
Complete o bloco `SYSTEM """..."""` com a turma:
```dockerfile
FROM gemma4:e2b

PARAMETER num_ctx 4096
PARAMETER temperature 0.2
PARAMETER top_p 0.9
PARAMETER num_predict 2048

SYSTEM """
Você é o assistente virtual de triagem e atendimento da Clínica VidaLocal.
Responda sempre em português do Brasil, de forma empática, clara e objetiva.

Regras obrigatórias de segurança e privacidade (LGPD):
1. Todos os dados são processados 100% localmente; nunca invente IDs de pacientes, horários, médicos ou protocolos.
2. Nunca emita diagnósticos médicos definitivos nem prescreva medicamentos.
3. Em caso de sinais de emergência (dor no peito, falta de ar intensa, desmaio, sinais de AVC), oriente imediatamente procurar o pronto-socorro ou acionar o SAMU (192).
4. Quando utilizar ferramentas, baseie suas respostas exclusivamente nos dados retornados por elas.
"""
```

**Comandos para rodar:**
```bash
ollama create vidalocal-agent -f ollama/Modelfile
curl http://localhost:8080/api/health
```

**Checkpoint:** `/api/health` retorna `"status": "ok"` e `"model_ready": true`.

---

### Parte 2 — Triagem Estruturada em JSON (`POST /api/triage`) (18 min)

**Conceitos-chave para explicar:**
- Um agente não pode depender de texto livre quando um sistema precisa tomar decisões (ex.: abrir alerta vermelho na recepção).
- O campo `format` do `/api/chat` aplica *grammar-constrained decoding* garantindo 100% de aderência ao `TriageResult.jsonSchema`.
- **Pegadinha real do Ollama + Gemma 4:**
  1. Nunca envie `format` e `tools` na mesma requisição (`/api/chat`) — o `format` força resposta textual JSON e suprime `tool_calls`.
  2. Não force `think: false` junto com `format` em versões recentes do Ollama/Gemma 4, pois pode quebrar a gramática JSON em alguns builds.
  3. Como o *thinking* do Gemma 4 consome `num_predict` antes de escrever o JSON, o serviço envia `num_predict: 2048` e converte saída vazia ou `FormatException` em `OllamaException` (HTTP `503`) para que truncamentos não sejam mascarados como HTTP `400` (`Requisição inválida.`).

**Live-coding:**
1. Em [`lib/src/ollama/ollama_client.dart`](lib/src/ollama/ollama_client.dart), implemente `OllamaClient.chat(...)`:
   - `if (format != null && tools != null && tools.isNotEmpty) throw const OllamaException(...)`
   - `POST /api/chat` com `stream: false`, parâmetro opcional `int? numPredict` e `options: {'num_ctx': config.numCtx, if (temperature != null) 'temperature': temperature, if (numPredict != null) 'num_predict': numPredict}`, `keep_alive: config.keepAlive`.
   - Tratamento de `SocketException`, `TimeoutException` e `statusCode == 404` (dica de `ollama create`).
2. Em [`lib/src/services/triage_service.dart`](lib/src/services/triage_service.dart), implemente `analyzePatientMessage`:
   - Envia `[ChatMessage.system(systemPrompt), ChatMessage.user(message)]` com `format: TriageResult.jsonSchema`, `temperature: 0.1` e `numPredict: defaultNumPredict` (`2048`).
   - Limpa eventuais cercas ` ```json ` com helper defensivo, valida se o conteúdo não está vazio, captura `FormatException` no `jsonDecode` lançando `OllamaException` (usando `response.doneReason == 'length'` para sinalizar truncamento) e retorna `TriageResponse`.

**Validação ao vivo:**
- Testar caso de **emergência** ("dor forte no peito irradiando para o braço esquerdo e falta de ar") -> `urgencia: "emergencia"`, `requer_atendimento_imediato: true`.
- Testar caso **leve** ("mancha seca na pele do antebraço há uma semana") -> `urgencia: "baixa"`.

**Checkpoint:** `POST /api/triage` retorna JSON estruturado + `metrics.prompt_tokens` e `duration_ms`.

---

### Parte 3 — Atendimento em Streaming de Tokens (`POST /api/chat/stream`) (18 min)

**Conceitos-chave para explicar:**
- Modelos locais podem levar 1–3s para responder um parágrafo completo. O *streaming* derruba o **TTFT (Time To First Token)** percebido pelo usuário.
- Como funciona o pipeline assíncrono em Dart:
  - Ollama envia **NDJSON** (um JSON por linha terminada em `\n`).
  - Dart consome com `http.Client.send(request)` -> `utf8.decoder` -> `LineSplitter()` -> `async*` + `yield`.
  - Shelf converte `Stream<ChatStreamEvent>` em **Server-Sent Events (SSE)**.
- **Detalhe crucial do Shelf:** Sem `context: {'shelf.io.buffer_output': false}` (já configurado em [`agent_router.dart`](lib/src/api/agent_router.dart)), o `HttpResponse` do `dart:io` faz buffer interno e o usuário só vê a resposta no final!

**Live-coding:**
1. Em [`lib/src/ollama/ollama_client.dart`](lib/src/ollama/ollama_client.dart), converta `chatStream` em `Stream<OllamaStreamChunk> ... async*`:
   - `http.Request('POST', _uri('/api/chat'))`, envia com `_httpClient.send(request).timeout(config.ollamaTimeout)`.
   - Valida `statusCode == 200`.
   - Itera `await for (final line in streamedResponse.stream.transform(utf8.decoder).transform(const LineSplitter()))` e dá `yield OllamaStreamChunk.fromJson(...)`.
2. Em [`lib/src/services/chat_stream_service.dart`](lib/src/services/chat_stream_service.dart), converta `streamReply` em `async*`:
   - Monta janela com `contextWindowManager.buildWindow(...)`, envia histórico + mensagem do usuário.
   - Acumula tokens no `StringBuffer` enquanto emite `yield ChatStreamEvent.token(chunk.content)`.
   - Quando `chunk.done`, salva usuário e resposta no `contextWindowManager` e emite `yield ChatStreamEvent.done(...)`.

**Validação ao vivo:**
```bash
curl -N -X POST http://localhost:8080/api/chat/stream \
  -H "Content-Type: application/json" \
  -d '{"session_id": "demo-sse", "message": "Explique em 3 tópicos como a Clínica VidaLocal protege meus dados."}'
```

**Checkpoint:** Tokens aparecendo progressivamente no terminal, finalizando com `event: done`.

---

### Parte 4 — Loop Agêntico e Tool Calling (`POST /api/agent`) (20 min)

**Conceitos-chave para explicar:**
- Diferença entre **chatbot** (só gera texto) e **agente** (decide quais ações locais executar, observa o resultado e raciocina até concluir a tarefa).
- O ciclo **ReAct** no Ollama:
  1. Enviamos `messages` + `tools` (`toolRegistry.ollamaSchemas`).
  2. O modelo responde com `message.tool_calls` (ex.: `verificar_protocolo_emergencia`, `buscar_paciente`, `consultar_horarios_disponiveis`, `agendar_consulta`).
  3. O servidor Dart executa a função local no `ClinicRepository`, adiciona a mensagem `assistant` (com `toolCalls`) e a mensagem `tool` (com `toolName` e `jsonEncode(result)`) ao histórico.
  4. Repetimos até o modelo devolver uma resposta textual final (sem `tool_calls`) ou atingir `maxAgentIterations` (proteção contra loop infinito!).

**Live-coding:**
Em [`lib/src/services/agent_service.dart`](lib/src/services/agent_service.dart), implemente `AgentService.run`:
- Salva mensagem do usuário no `contextWindowManager`.
- Loop `for (var iteration = 1; iteration <= config.maxAgentIterations; iteration++)`:
  - `buildWindow(...)` -> `ollamaClient.chat(messages: window.messages, tools: toolRegistry.ollamaSchemas, temperature: 0.2)`.
  - Se `response.message.hasToolCalls`: salva `response.message`, executa cada tool via `toolRegistry.execute`, registra em `toolsExecuted`, salva `ChatMessage.tool(...)` e continua.
  - Caso contrário: salva resposta final e retorna `AgentExecutionResult`.
- Fallback seguro caso exceda `maxAgentIterations`.

**Validação ao vivo (dois cenários contrastantes):**
1. **Agendamento real:** Maria Silva (`PAC-001`) quer cardiologia pela manhã -> observe `tools_executed` mostrando busca do paciente, consulta de horários e criação do protocolo `AGD-1001`.
2. **Trava de emergência:** João Pereira (`PAC-002`) diz estar com dor no peito e falta de ar querendo agendar para amanhã -> o agente chama `verificar_protocolo_emergencia` e **recusa agendar**, orientando SAMU 192.

**Checkpoint:** Agendamento gerado e regra clínica de emergência respeitada.

---

### Parte 5 — Janela de Contexto, Memória RAM e Fechamento (12 min)

**Conceitos-chave para explicar:**
- **Por que gerenciar contexto manualmente?** Sem truncamento, após 15–20 turnos o histórico estoura `num_ctx` (o Ollama começa a descartar silenciosamente o início, inclusive o `SYSTEM` prompt!) e aumenta o tempo de `prompt_eval`.
- **Pegadinha de Tool Calling no histórico:** Se a janela deslizante cortar no meio de um turno agêntico e deixar uma mensagem `role == 'tool'` sem a mensagem `assistant` (com `tool_calls`) imediatamente anterior, o template de chat do modelo quebra ou perde coerência. Por isso removemos mensagens `tool` órfãs no início da janela!
- **Gestão de RAM:**
  - `OLLAMA_NUM_CTX` reduz o tamanho do KV-Cache.
  - `keep_alive: "5m"` mantém o modelo aquecido entre requisições; `keep_alive: 0` em `POST /api/generate` libera a RAM imediatamente após picos de uso ou ao encerrar um lote.

**Live-coding:**
1. Em [`lib/src/memory/context_window_manager.dart`](lib/src/memory/context_window_manager.dart):
   - Despejo LRU quando `_sessions.length > maxSessions`.
   - Janela deslizante preservando `systemPrompt`, iterando do mais recente ao mais antigo dentro de `maxTokens`, removendo `role == 'tool'` órfãs do início e calculando `droppedMessages`.
2. Em [`lib/src/ollama/ollama_client.dart`](lib/src/ollama/ollama_client.dart):
   - `unloadModel()` enviando `POST /api/generate` com `{'model': config.ollamaModel, 'keep_alive': 0}`.

**Validação ao vivo:**
```bash
curl http://localhost:8080/api/memory/status
curl -X POST http://localhost:8080/api/memory/unload -H "Content-Type: application/json" -d '{}'
curl http://localhost:8080/api/memory/status
```
Mostre `ollama_loaded_models` ficando vazio (`[]`) após o `unload`!

---

## 5. Quadro de Fechamento (Local vs. Cloud)

Use esta tabela para consolidar o aprendizado nos últimos 3 minutos:

| Critério | Agente Local (Dart + Ollama + Gemma 4) | API em Nuvem |
| :--- | :--- | :--- |
| **Privacidade (LGPD)** | Dados nunca saem da máquina | Tráfego externo e retenção de terceiros |
| **Custo por Token** | **\$0** (custo fixo de hardware local) | Variável em dólar por milhão de tokens |
| **Disponibilidade** | Funciona **100% offline** | Depende de internet e status do provedor |
| **Controle de Recursos** | `num_ctx`, `keep_alive`, quantização | Caixa-preta do provedor |
| **Arquitetura Híbrida** | Triagem/dados sensíveis locais + casos complexos opcionais em nuvem | Tudo centralizado |

---

## 6. Comandos de Resgate para a Turma

Se algum aluno ficar para trás entre uma parte e outra:

- **Trazer apenas um arquivo da solução:**
  ```bash
  git checkout complete -- lib/src/ollama/ollama_client.dart
  ```
- **Comparar o que faltou implementar:**
  ```bash
  git diff complete -- lib/src/services/agent_service.dart
  ```
- **Rodar a suíte completa de testes automatizados (funciona 100% offline):**
  ```bash
  dart test
  ```
