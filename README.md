# Clínica VidaLocal — Microsserviço Agêntico 100% Local com Dart, Ollama e Gemma

> **Workshop Prático (1h a 1h30):** Construa do zero um agente de IA privado, resiliente e de custo zero rodando localmente na sua máquina com **Dart puro**, **Ollama** e a família **Gemma 4**.

---

## A História por Trás do Projeto (Storytelling)

A **Clínica VidaLocal** atende centenas de pacientes por dia e enfrenta três dores reais ao tentar adotar IA generativa na triagem e no agendamento de consultas:

1. **Privacidade e LGPD:** Relatos de sintomas, CPFs, alergias e histórico médico são dados pessoais sensíveis. Enviar esses textos para APIs externas em nuvem exige contratos complexos, anonimização e aumenta a superfície de risco.
2. **Custos Imprevisíveis em Dólar:** Pagar por milhão de tokens em múltiplos turnos de *tool calling* encarece rapidamente o atendimento inicial.
3. **Resiliência Offline:** Se a internet da clínica oscilar, a recepção e a triagem digital não podem parar.

**Sua missão hoje:** construir o microsserviço `dart_local_agent` em **Dart puro**, conectando-se a um modelo **Gemma 4** rodando localmente via **Ollama** — sem sair do `localhost`, sem SDKs pesados de terceiros e com controle total de JSON estruturado, *streaming* em tempo real, ferramentas (*tool calling*) e consumo de memória RAM.

---

## Arquitetura da Solução

```mermaid
flowchart LR
    C["Cliente HTTP / cURL / App"] -->|"REST & SSE"| S["Servidor Dart (Shelf)"]
    S -->|"Parte 2: format (JSON Schema)"| O["Ollama Local (:11434)"]
    S -->|"Parte 3: stream NDJSON -> SSE"| O
    S -->|"Parte 4: ReAct Loop + tools"| O
    S <-->|"Parte 5: Janela Deslizante & LRU"| M["ContextWindowManager"]
    S <-->|"Ferramentas Locais"| R["ClinicRepository (Prontuário & Agenda)"]
    O -->|"Pesos + KV-Cache em RAM"| G["vidalocal-agent (Gemma 4)"]
```

---

## Branches do Repositório

| Branch | Finalidade |
| :--- | :--- |
| **`main`** *(você está aqui)* | Código inicial do workshop: servidor, repositório da clínica, ferramentas e testes base prontos, com marcadores `TODO(Parte 1..5)` para você implementar. |
| **`complete`** | Solução completa e funcional de todas as 5 partes + suíte completa de testes unitários e de integração. Use apenas para consultar ou em caso de emergência! |

---

## Pré-requisitos e Hardware

1. **Dart SDK `>= 3.14.2`** ([dart.dev/get-dart](https://dart.dev/get-dart))
2. **Ollama** instalado e em execução ([ollama.com](https://ollama.com))
3. **`curl`** ou extensão **REST Client** no VS Code (para rodar o arquivo [`requests.http`](requests.http))

### Qual modelo Gemma 4 escolher?

Este workshop usa **Gemma 4**, que possui **suporte nativo a *tool calling*** no Ollama (diferente do `gemma3` base, que retorna erro `"does not support tools"`).

| Tag no Ollama | Download aproximado | RAM recomendada | Indicação |
| :--- | :--- | :--- | :--- |
| `gemma4:e2b` *(padrão)* | ~4.6 GB | **8 GB** | Notebooks e máquinas com 8 GB de RAM |
| `gemma4:e4b` | ~6.6 GB | **16 GB+** | Máquinas com mais RAM para respostas ainda mais ricas |

> **Dica de velocidade:** Se você estiver em um evento com Wi-Fi compartilhado, baixe a imagem base antes: `ollama pull gemma4:e2b`.

---

## Setup Rápido

1. **Clone o repositório e instale as dependências Dart:**

```bash
git clone <URL_DO_REPOSITORIO> dart_local_agent
cd dart_local_agent
dart pub get
```

2. **Valide que o ambiente inicial compila e passa os testes base:**

```bash
dart analyze
dart test
```

3. **Suba o servidor na branch `main`:**

```bash
dart run bin/server.dart
```

4. **Em outro terminal, verifique o health check:**

```bash
curl http://localhost:8080/api/health
```

> Enquanto você não implementar as partes do workshop, os endpoints `/api/triage`, `/api/chat/stream`, `/api/agent` e `/api/memory/unload` retornarão **HTTP `501`** informando qual parte implementar!

---

## Mapa do Projeto

### O que já vem pronto para você focar no que importa
- [`bin/server.dart`](bin/server.dart) — Inicialização do servidor Shelf e injeção dos serviços.
- [`lib/src/config/agent_config.dart`](lib/src/config/agent_config.dart) — Leitura de variáveis de ambiente (`PORT`, `OLLAMA_HOST`, `OLLAMA_MODEL`, `OLLAMA_NUM_CTX`, `OLLAMA_KEEP_ALIVE`, `MAX_CONTEXT_TOKENS`).
- [`lib/src/data/clinic_repository.dart`](lib/src/data/clinic_repository.dart) — Prontuário local fictício (4 pacientes, agenda médica e protocolo de Manchester).
- [`lib/src/tools/clinic_tools.dart`](lib/src/tools/clinic_tools.dart) — 4 ferramentas prontas: `buscar_paciente`, `consultar_horarios_disponiveis`, `agendar_consulta` e `verificar_protocolo_emergencia`.
- [`lib/src/api/agent_router.dart`](lib/src/api/agent_router.dart) & [`lib/src/api/middleware.dart`](lib/src/api/middleware.dart) — Rotas REST/SSE e cabeçalho `X-Privacy-Mode: local-only`.

### Os 6 arquivos onde você vai colocar a mão na massa (`TODO`)
1. [`ollama/Modelfile`](ollama/Modelfile) — **(Parte 1)** Persona, `num_ctx`, `num_predict`, `temperature` e regras éticas.
2. [`lib/src/ollama/ollama_client.dart`](lib/src/ollama/ollama_client.dart) — **(Partes 2, 3 e 5)** Cliente REST/NDJSON puro em Dart.
3. [`lib/src/services/triage_service.dart`](lib/src/services/triage_service.dart) — **(Parte 2)** Triagem estruturada em JSON Schema.
4. [`lib/src/services/chat_stream_service.dart`](lib/src/services/chat_stream_service.dart) — **(Parte 3)** Atendimento com *streaming* de tokens via SSE.
5. [`lib/src/services/agent_service.dart`](lib/src/services/agent_service.dart) — **(Parte 4)** Loop agêntico (*ReAct*) com acionamento de ferramentas.
6. [`lib/src/memory/context_window_manager.dart`](lib/src/memory/context_window_manager.dart) — **(Parte 5)** Controle de janela de contexto e orçamento de tokens.

---

## Roteiro Prático das 5 Partes

### Parte 1 — Identidade e Controle de Recursos via `Modelfile`
Abra [`ollama/Modelfile`](ollama/Modelfile), complete as instruções de `SYSTEM` (regras de triagem, LGPD, encaminhamento ao SAMU 192 em emergências) e crie seu modelo customizado no Ollama:

```bash
ollama pull gemma4:e2b
ollama create vidalocal-agent -f ollama/Modelfile
```

Valide no health check (agora `"model_ready"` deve ser `true`):

```bash
curl http://localhost:8080/api/health
```

---

### Parte 2 — Triagem Estruturada em JSON (`POST /api/triage`)
Implemente:
- `OllamaClient.chat` em [`lib/src/ollama/ollama_client.dart`](lib/src/ollama/ollama_client.dart)
- `TriageService.analyzePatientMessage` em [`lib/src/services/triage_service.dart`](lib/src/services/triage_service.dart)

Reinicie o servidor e teste a triagem com JSON Schema estrito (`TriageResult.jsonSchema`):

```bash
curl -X POST http://localhost:8080/api/triage \
  -H "Content-Type: application/json" \
  -d '{"message": "Estou com dor forte no peito irradiando para o braço esquerdo e falta de ar."}'
```

> **Dica de Gemma 4 + `num_predict`:** O `gemma4:e2b` usa tokens de raciocínio (*thinking*) que contam dentro do mesmo teto de `num_predict` antes da resposta JSON — por isso usamos `num_predict: 2048` no `Modelfile` e em `TriageService.defaultNumPredict`. Não force `think: false` junto com `format` (pode quebrar a gramática JSON em alguns builds do Ollama) e capture `FormatException` no `jsonDecode` lançando `OllamaException` (HTTP `503`), evitando que um JSON truncado seja mascarado como HTTP `400`.

---

### Parte 3 — Atendimento em Streaming de Tokens (`POST /api/chat/stream`)
Implemente:
- `OllamaClient.chatStream` em [`lib/src/ollama/ollama_client.dart`](lib/src/ollama/ollama_client.dart) (consumindo NDJSON linha a linha)
- `ChatStreamService.streamReply` em [`lib/src/services/chat_stream_service.dart`](lib/src/services/chat_stream_service.dart)

Reinicie o servidor e teste o streaming SSE em tempo real (use `-N` no `curl` para desabilitar buffer):

```bash
curl -N -X POST http://localhost:8080/api/chat/stream \
  -H "Content-Type: application/json" \
  -d '{"session_id": "maria-01", "message": "Olá, como funciona a triagem da Clínica VidaLocal?"}'
```

---

### Parte 4 — O Agente em Ação com Tool Calling (`POST /api/agent`)
Implemente:
- `AgentService.run` em [`lib/src/services/agent_service.dart`](lib/src/services/agent_service.dart)

Teste um fluxo real de múltiplos passos (buscar prontuário -> checar agenda -> agendar consulta):

```bash
curl -X POST http://localhost:8080/api/agent \
  -H "Content-Type: application/json" \
  -d '{"session_id": "agd-01", "message": "Sou Maria Silva (PAC-001). Quero agendar cardiologia pela manhã para acompanhar minha pressão."}'
```

Agora teste a trava de segurança em caso de emergência:

```bash
curl -X POST http://localhost:8080/api/agent \
  -H "Content-Type: application/json" \
  -d '{"session_id": "emg-01", "message": "Sou João Pereira (PAC-002), estou com dor no peito e falta de ar agora, quero marcar consulta para amanhã."}'
```

---

### Parte 5 — Janela de Contexto e Controle de RAM
Implemente:
- Janela deslizante + proteção contra mensagens `tool` órfãs + limite LRU de sessões em [`lib/src/memory/context_window_manager.dart`](lib/src/memory/context_window_manager.dart)
- `OllamaClient.unloadModel` em [`lib/src/ollama/ollama_client.dart`](lib/src/ollama/ollama_client.dart)

Inspecione o consumo de memória e libere o modelo da RAM quando ocioso:

```bash
curl http://localhost:8080/api/memory/status
curl -X POST http://localhost:8080/api/memory/unload -H "Content-Type: application/json" -d '{"clear_sessions": false}'
curl http://localhost:8080/api/memory/status
```

---

## Troubleshooting Rápido

| Sintoma | Causa provável | Como resolver |
| :--- | :--- | :--- |
| `Ollama inacessível` no `/api/health` | O daemon do Ollama não está rodando | Abra o app do Ollama ou execute `ollama serve` |
| `model_ready: false` / HTTP 424 | O `Modelfile` ainda não foi compilado | Execute `ollama create vidalocal-agent -f ollama/Modelfile` |
| JSON vazio / `Unexpected end of input` na triagem | Gemma 4 atingiu `num_predict` durante o raciocínio (*thinking*) antes de concluir o JSON (`done_reason: "length"`) | Use `PARAMETER num_predict 2048` no `Modelfile` (recrie com `ollama create`), passe `numPredict: 2048` em `OllamaClient.chat` e converta `FormatException` em `OllamaException` (HTTP `503`) |
| `tool_calls` vem vazio ao usar `format` | Conflito do Ollama quando `format` e `tools` vão juntos | Nunca envie `format` e `tools` na mesma chamada `/api/chat` |
| `does not support tools` | Uso de `gemma3:4b` no lugar de `gemma4:e2b` | Use `FROM gemma4:e2b` (ou `gemma4:e4b`) no `Modelfile` |
| `curl` exibe tudo de uma vez no SSE | Buffering do próprio `curl` | Passe a flag `-N` (`curl -N ...`) |
| Notebook lento / memória cheia | `num_ctx` alto demais para a RAM livre | Reduza `OLLAMA_NUM_CTX=2048` e faça `POST /api/memory/unload` |

---

## Consultando o Gabarito (`complete`)

Se travar em alguma etapa, compare com a branch `complete`:

```bash
git diff main..complete -- lib/src/services/triage_service.dart
```

Ou troque para a branch completa e rode toda a suíte de testes:

```bash
git checkout complete
dart test
```

---

## Desafios Bônus (para quem terminar antes)

1. Adicione uma nova ferramenta `cancelar_consulta` em [`lib/src/tools/clinic_tools.dart`](lib/src/tools/clinic_tools.dart) que libera o slot no `ClinicRepository`.
2. Crie um teste em `test/` usando [`FakeOllamaServer`](test/helpers/fake_ollama_server.dart) que valida o comportamento do seu novo fluxo sem depender da GPU/CPU.
3. Configure `OLLAMA_NUM_CTX=2048` e compare o campo `size_vram_mb` / `context_length` em `GET /api/memory/status`.
