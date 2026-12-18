# Atribuição de recursos externos

Recursos de terceiros incluídos no projeto, com origem e licença conferidas na página de cada
asset. Os licenciados em CC0 não exigem crédito, mas o registro garante a rastreabilidade.

## Texturas

| Arquivos no projeto | Asset | Autor | Origem | Licença | Uso |
|---|---|---|---|---|---|
| `assets/external/polyhaven/laminate_floor_02_diff_1k_rot90.jpg`, `laminate_floor_02_rough_1k_rot90.jpg`, `laminate_floor_02_nor_gl_1k_rot90.jpg` | Laminate Floor 02 (1K: diffuse, roughness, normal OpenGL) | Charlotte Baglioni (fotografia), Dario Barresi (processamento) | <https://polyhaven.com/a/laminate_floor_02> | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) ([licença Poly Haven](https://polyhaven.com/license)) | Piso da recepção (`Material_floor` em `reception.tscn`) |
| `assets/external/ambientcg/floor_albedo.jpg`, `floor_normal.jpg`, `floor_roughness.jpg` | Terrazzo 003 | ambientCG (a página não informa autor individual) | <https://ambientcg.com/a/Terrazzo003> | [CC0 1.0](https://docs.ambientcg.com/license/) | Piso anterior da recepção; mantido no repositório, sem referência em cena |
| `assets/external/ambientcg/wall_albedo.jpg`, `wall_normal.jpg`, `wall_roughness.jpg` | Painted Plaster 017 | ambientCG (a página não informa autor individual) | <https://ambientcg.com/a/PaintedPlaster017> | [CC0 1.0](https://docs.ambientcg.com/license/) | Paredes da recepção |
| `assets/external/ambientcg/ceiling_albedo.jpg`, `ceiling_normal.jpg`, `ceiling_roughness.jpg` | Office Ceiling 001 | ambientCG (a página não informa autor individual) | <https://ambientcg.com/a/OfficeCeiling001> | [CC0 1.0](https://docs.ambientcg.com/license/) | Teto da recepção |

### Modificações

- **Laminate Floor 02:** arquivos JPG 1K baixados em 2026-12-17 da Poly Haven, com MD5 conferido
  pela API (`diff` `34ab81c5882c1083028ffa71d40fe44d`, `rough` `6ef14a4d438a44103689739248ef50b7`,
  `nor_gl` `40f4b1e4a5cafbd3bd1b02e8367cf3b1`). Os três mapas foram girados 90° no sentido
  anti-horário (sufixo `_rot90`) para que as tábuas acompanhem o eixo Z do salão na projeção
  triplanar da Godot. No mapa normal, os canais foram girados junto (R' = 1 − G, G' = R; B
  inalterado). O tom marrom-avermelhado vem de `albedo_color` no material, não dos arquivos.

## Música

Só áudio CC0 pode entrar no jogo: autor, origem e licença de cada faixa precisam ser confirmados
antes do lançamento.

| Arquivo no projeto | Autor e licença | Uso |
|---|---|---|
| `sounds/music/musica_inicio_1.wav` | autor e licença: A CONFIRMAR PELO USUÁRIO | Menu e opções |
| `sounds/music/musica_creditos_1.wav` | autor e licença: A CONFIRMAR PELO USUÁRIO | Créditos |
| `sounds/music/musica_prologo_1.wav` | autor e licença: A CONFIRMAR PELO USUÁRIO | Prólogo, até a entrada no prédio |
| `sounds/music/musica_dia1e2_1.wav` | autor e licença: A CONFIRMAR PELO USUÁRIO | Entrada no prédio, tutorial, dias 1 e 2 |
| `sounds/music/musica_dia3e4_1.wav` | autor e licença: A CONFIRMAR PELO USUÁRIO | Dias 3 e 4 |
| `sounds/music/musica_dia5_1.wav` | autor e licença: A CONFIRMAR PELO USUÁRIO | Dia 5, até entrar no elevador |
| `sounds/music/musica_subsolo_2.mp3` | autor e licença: A CONFIRMAR PELO USUÁRIO | Subsolo, até a perseguição |
| `sounds/music/musica_perseguicao_1.mp3` | autor e licença: A CONFIRMAR PELO USUÁRIO | Perseguição do Dia 5 (a partir de 19 s) |
