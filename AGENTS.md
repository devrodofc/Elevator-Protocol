# Elevator Protocol — instruções para Codex e Claude Code

## Projeto e fontes

Elevator Protocol é um jogo de terror psicológico em Godot e GDScript. O roteiro aprovado v4.1 prevê prólogo, cinco dias de gameplay e três finais. No checkout auditado, o menu abre o tutorial 3D e a recepção percorre as agendas dos dias 1 a 3 até a tela de créditos.

| Fonte | Decisão que fundamenta |
|---|---|
| [Roteiro v4.1](docs/game-design/Elevator_Protocol_Roteiro_v4_1.md) | Requisitos aprovados de narrativa e gameplay. |
| Código, cenas, recursos e `project.godot` | Implementação atual, pontos de entrada, dependências e dados efetivamente carregados. |
| Testes e fixtures | Comportamentos cobertos e regressões observáveis. Um fixture pode refletir uma versão anterior. |
| Pedido e GitHub Issue correspondente | Unidade de trabalho autorizada, limites, dependências e critérios de aceite. |
| `AGENTS.md` | Regras compartilhadas de desenvolvimento. |
| Documentação técnica | Referências de [arquitetura](docs/technical/ARCHITECTURE.md), [desenvolvimento](docs/technical/DEVELOPMENT.md), [problemas conhecidos](docs/technical/KNOWN_ISSUES.md), [testes](docs/technical/TESTING.md) e [histórico](docs/technical/MIGRATION_HISTORY.md). |

Antes de alterar progressão, falas, decisões, consequências ou finais, confronte o trecho aprovado, a issue aplicável e o fluxo executado. Preserve a continuidade entre dias e os contratos fora do escopo. Se faltar a fonte necessária ou houver conflito, identifique as referências e peça decisão sobre o ponto afetado. Um resumo do backlog, um texto legado ou um teste verde, isoladamente, não estabelece o cânone.

## Escopo e investigação

- Comece pelo pedido. Quando houver issue, leia descrição, dependências e aceite. Cite seu número na entrega. Criar, editar, comentar ou fechar issues exige pedido explícito.
- Antes de editar, confira a branch, `git status --short` e os diffs dos arquivos envolvidos, inclusive os preparados para commit. Preserve alterações locais, remoções, arquivos não rastreados, indentação e finais de linha.
- Localize arquivos com `rg --files` ou `rg -l` e referências com `rg -n`. Restrinja diretórios e extensões. Exclua caches, `.godot/` e `builds/` das buscas comuns. Confirme caminhos e dependências no checkout.
- Consulte sob demanda os trechos pertinentes da documentação técnica, incluindo os incidentes de recursos antes de editar cenas ou agendas. Preserve decisões, incidentes e procedimentos. Aproveite verificações anteriores e evite leituras integrais, logs extensos e buscas repetidas quando um trecho basta.
- Skills são opcionais, de instalação individual e fora do versionamento. Quando uma skill disponível for útil à tarefa, consulte seu `SKILL.md` e as referências necessárias. Sem ela, siga o código e a documentação do projeto.
- Faça a menor mudança que atenda ao pedido. Reutilize scripts, recursos e sistemas existentes. Evite abstrações, dependências, arquivos, refatorações, reformatação e correções de avisos fora do escopo.

## GDScript e recursos Godot

- Use a versão de `.godothub/.godotrc` (4.7.2 estável, sem .NET). Siga o estilo do script e use tipos compatíveis nas assinaturas e coleções. Preserve APIs, sinais e campos exportados usados por cenas e chamadores. Na recepção, mantenha fila e decisões em `ReceptionSession` e a validação em `RuleValidator`. Revise callbacks e esperas que possam sobreviver à troca de cena.
- Em `.tscn` e `.tres`, faça edições textuais mínimas. Preserve UIDs, IDs de recursos, nós, hierarquia, transformações, sinais, propriedades e listas exportadas fora da mudança solicitada. Evite salvar pelo editor apenas para trocar um caminho.
- Nas agendas em `src/gameplay/schedules/`, registre listas e referências originais antes da edição e compare depois. Interrompa a etapa se houver perda ou alteração não autorizada de dados exportados. Consulte os incidentes de listas vazias e IDs ausentes em [problemas conhecidos](docs/technical/KNOWN_ISSUES.md).
- Em movimentações autorizadas, mantenha os `.gd.uid` e `.import` correspondentes, os UIDs e os parâmetros de importação. Atualize e confira caminhos `res://` e referências `uid://` afetados.

## Validação e regressões

- Escolha verificações proporcionais ao risco. Para documentação, confira referências e diff. Para GDScript, use `gdparse` para sintaxe, `gdlint` para estilo e `gdformat --check` ou `--diff` para inspecionar formatação, quando relevantes. Restrinja aos scripts afetados. Aplicar o formatador ou verificar estilo no projeto inteiro exige solicitação.
- Priorize a CLI da Godot indicada acima para carregar cenas, scripts e recursos. Se a importação puder regravar dados locais, use uma cópia temporária e execute `"$G" --headless --path "$PROJETO" --import` com as variáveis apontando para o executável e a cópia.
- Selecione o teste que exercita o contrato alterado. Há GUT em `test/unit/`, regressões de sessão e agendas em `tests/gameplay_regression/` e testes de recepção em `src/gameplay/reception_25d/tests/`. Consulte o [guia de testes](docs/technical/TESTING.md) para autoloads em scripts SceneTree, FPS fixo e limitações dos hashes. Compare erros e avisos com o estado anterior. Antes de atualizar um fixture, explique a mudança esperada.
- Verifique pelo fluxo normal quando houver risco de integração. Use F5 pelo menu e F6 para a cena isolada conforme a necessidade. Registre verificações visuais, interativas e auditivas como realizadas somente após executá-las. Repita testes aprovados apenas se a mudança posterior puder afetá-los.

## Git e conclusão

- Respeite a branch e o escopo autorizados. A integração usa `develop`. O fluxo de PR está no [guia de desenvolvimento](docs/technical/DEVELOPMENT.md). Não execute `reset`, `clean`, `stash` ou `merge` sem autorização explícita. Commit e push exigem pedido explícito. Preserve `builds/` e `export_presets.cfg` salvo solicitação específica.
- Antes de concluir, confronte o resultado com o pedido e o aceite da issue, revise `git diff`, execute `git diff --check` e confira o status final. Distinga seu trabalho das alterações preexistentes.
- Na resposta final, informe **alterações e arquivos**, **validação executada**, **resultado** e **pendências** (erros, riscos ou testes não realizados). Ajuste o detalhe à tarefa e identifique qualquer critério ainda sem verificação.
