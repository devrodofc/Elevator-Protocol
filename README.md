# Elevator Protocol

Jogo de terror psicológico e dedução da equipe Coffee & Games. Você assume o turno na recepção de um prédio comercial, confere crachás, consulta as regras e decide quem pode usar o elevador. Com o passar do expediente, a rotina começa a dar sinais de que algo está errado.

## Como abrir e jogar

1. Use a **Godot 4.7.2 estável, sem .NET**, conforme [a configuração do projeto](.godothub/.godotrc).
2. No gerenciador de projetos da Godot, importe o [project.godot](project.godot) na raiz do checkout.
3. Depois da importação dos recursos, pressione **F5** para abrir o menu e escolha **Jogar**.

O checkout inclui os recursos do jogo e o plugin GUT em `addons/gut/` para testes. Skills e ferramentas de lint são opcionais.

## Estrutura do repositório

| Caminho | Conteúdo |
|---|---|
| [src/gameplay/](src/gameplay/) | Recepção, tutorial, HUD, agendas e lógica do atendimento |
| [src/npcs/](src/npcs/) e [src/ui/menus/](src/ui/menus/) | Visitantes, diálogos, menus e telas de interface |
| [autoload/](autoload/), [assets/](assets/) e [sounds/](sounds/) | Serviços globais, arte e áudio |
| [test/](test/) e [tests/](tests/) | Testes unitários e de regressão |
| [docs/](docs/) | Documentação técnica, decisões e design |

## Documentação

- [Arquitetura](docs/technical/ARCHITECTURE.md) e [README da recepção 3D](src/gameplay/reception_25d/README.md)
- [Ambiente e desenvolvimento](docs/technical/DEVELOPMENT.md) e [testes](docs/technical/TESTING.md)
- [Problemas conhecidos](docs/technical/KNOWN_ISSUES.md) e [histórico da recepção](docs/technical/MIGRATION_HISTORY.md)
- [Roteiro de produção v4.1, com spoilers](docs/game-design/Elevator_Protocol_Roteiro_v4_1.md)

## Contribuição

Crie uma branch de tarefa a partir de `develop` atualizada e abra o Pull Request para `develop`. Mantenha a mudança no escopo da tarefa e informe no PR a issue aplicável, as verificações executadas e as limitações. Para trabalhar com agentes, siga as [instruções compartilhadas](AGENTS.md).
