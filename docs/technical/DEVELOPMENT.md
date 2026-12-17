# Desenvolvimento

## Ambiente

Abra a raiz do projeto (`project.godot`) na Godot 4.7.2 estável sem .NET, conforme [a configuração do GodotHub](../../.godothub/.godotrc). O GodotHub gera `.godothub/project.json`. O único plugin habilitado em `project.godot` é GUT, incluído em `addons/gut/` para testes.

O desenvolvimento das próximas sprints do menu e da campanha ocorre no projeto original
`~/Godot/Elevator-Protocol`, na branch `feat/main-menu-3d`. As worktrees auxiliares
`Elevator-Protocol-integration` e `Elevator-Protocol-develop` servem de referência.

As regras de escopo, recursos e Git estão em [AGENTS.md](../../AGENTS.md). Use `rg` para localizar arquivos e referências. Quando disponíveis, `gdparse`, `gdlint` e `gdformat --check` ou `--diff` ajudam a inspecionar mudanças GDScript. A Godot CLI valida compilação, carregamento e comportamento. Essas ferramentas auxiliares e as skills pessoais são opcionais. Guarde instalações de skills fora do versionamento do projeto.

## Edição de conteúdo

Consulte o [roteiro v4.1](../game-design/Elevator_Protocol_Roteiro_v4_1.md) para mudanças narrativas e de gameplay e registre o estado original de listas e referências de recursos antes da edição. Veja os [incidentes de serialização](KNOWN_ISSUES.md) e os [testes](TESTING.md) para escolher as verificações.

| Quero mudar | Onde |
|---|---|
| Visitantes do dia, ordem, quantidade (campanha 3D) | `src/gameplay/schedules/campaign/campaign_dayN.tres` → `interacoes`; os `dayN.tres` legados servem à 2D e aos testes I0–I6 |
| Momentos das regras da Marta (campanha) | `campaign_dayN.tres` → `marcos_regras`, `marcos_telefone`, `chance_complemento` |
| Visita roteirizada (Lucas, Tião, Geraldo) | interação FIXA → grupo "Decisão roteirizada": `botoes_permitidos`, `escolha_livre`, `alarme_bloqueado`, `chave_escolha`, `evento`, `fala_saida` |
| Encadeamento de agendas | No fluxo atual, `dia_numero` identifica a agenda, `proximo_dia` encadeia a próxima e `cena_final` aponta para a tela após a última. Reutilizar uma agenda existente pode ajudar a preparar dados, mas a expansão exige as regras de progressão e finais do roteiro v4.1. |
| Epílogo e créditos finais | `src/ui/menus/scripts/end_screen.gd` → consts `EPILOGO` e `CREDITOS` |
| Suspense / sprite da Marta no fim | `dayN.tres` → `suspense_antes_do_fim`, `sprite_marta_fim` |
| Regras da Marta e intervalo | `dayN.tres` → grupo "Regras da Marta" |
| Falas/andar de um NPC | `.tres` em `src/npcs/resources/Day*/` ou `src/npcs/dialogue/` |
| Livro de andares | `src/gameplay/resources/company_directory.tres` |
| Passos do tutorial 2D legado | `src/gameplay/tutorial/resources/tutorial_intro.tres` |
| **Diálogos da 3D (o jogo)**: tutorial, Marta, Godofredo, telefone, regras da Marta, mensagens do dia | `src/gameplay/reception_25d/scripts/story_lines.gd` (sobrescreve em memória os textos dos `.tres`; nada é salvo) |
| Lista de nomes | `src/npcs/resources/visitors/male_names.tres` |
| Ritmo da recepção 2D | nó `Reception`: `delay_between_visitors`, `visitor_move_speed` |
| Título da transição do tutorial 2D | `src/gameplay/tutorial/scenes/tutorial.tscn` → `titulo_dia` |
| Tradução para o inglês | `translations/strings.csv` → coluna `en` (ver abaixo) |

## Tradução (PT→EN)

O português é o idioma-fonte e a chave de `translations/strings.csv` (colunas `keys,en,pt_BR`). O autoload `Locale` aplica o idioma escolhido em "Idioma / Language" (menu urbano → Vídeo, `options.tscn` e `options_pause.tscn`) e o grava na seção `[locale]` de `user://menu_preferences.cfg`. O padrão é inglês, mesmo com o sistema em português. `ELEVATOR_LOCALE=pt_BR` força um idioma sem gravar, para QA.

- Textos de cena (`text`, abas, itens de menu) e `Label.text` com o texto exato da chave são traduzidos automaticamente pela Godot. Texto montado com `%s`/`%d` precisa de `tr()` no modelo antes de formatar: `tr("Advertências: %d/%d") % [n, max]`.
- Depois de mudar textos, rode `godot --headless --path . -s res://tools/i18n_extract.gd` (`-- --dry-run` só lista). Chaves novas entram com `en` vazio; traduções preenchidas são preservadas.
- Chave sem `en` cai no português. Não deixe `pt_BR` vazio: a Godot usaria o inglês. Mantenha `%s`, `%d`, `%02d`, `{nome}` e os espaços das pontas. `tools/i18n_parity.gd` valida o CSV.
- Testes que comparam texto em português chamam `root.get_node("Locale").apply_language("pt_BR")` no `_initialize`: o idioma muda só naquela execução, sem gravar preferências.
- Os `.translation` são gerados pela importação e não são versionados. O `.import` do CSV usa `unescape_keys=true` para chaves com `\n`.

## Integração

Para preparar uma contribuição, parta de `develop` atualizada, trabalhe em uma branch de tarefa e direcione o Pull Request para `develop`. Informe o escopo, a issue aplicável, os testes executados e as limitações. Coordenadas e recursos compartilhados merecem revisão com quem trabalha na mesma cena. Siga as permissões de Git do [AGENTS.md](../../AGENTS.md).

### Registro do fluxo anterior

- Branch principal de integração: **`develop`** (remoto atual `devrodofc/Elevator-Protocol`, anteriormente documentado como `devrodofc/GameJamPlus-2026`).
- No fluxo de PR adotado pela equipe, uma branch por tarefa era criada a partir da `develop` atualizada (`feat/...`, `fix/...`).
  A equipe evitava manter upstream apontando para a develop (`git branch --unset-upstream`) para prevenir push errado.
- No fluxo com Gustavo, ele revisa no Source Control antes de pedir o commit ou push. Um commit autorizado inclui só os arquivos com mudança real.
- Na revisão de mudanças de gameplay antes do commit, a equipe rodava o jogo/headless e conferia `git diff --ignore-cr-at-eol --stat`.
- A equipe coordenava alterações em `reception.tscn` e `reception_manager.gd` por serem arquivos compartilhados entre vários colaboradores.
