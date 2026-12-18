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

## Fonte

| Arquivos no projeto | Fonte | Autor | Origem | Licença | Uso |
|---|---|---|---|---|---|
| `assets/fonts/pixeloid_sans.ttf`, `pixeloid_sans_bold.ttf`, `pixeloid_mono.ttf` | Pixeloid (Sans, Sans Bold, Mono) | GGBot (© 2020 GGBot) | <https://ggbot.itch.io/pixeloid-font> | [SIL Open Font License 1.1](https://openfontlicense.org); texto em `assets/fonts/OFL.txt` | HUD, diálogos, menus e transições |

## Engine

| Componente | Licença | Copyright | Onde fica o texto completo |
|---|---|---|---|
| Godot Engine 4.7.2 | [MIT](https://godotengine.org/license) | © 2014-presente Godot Engine contributors; © 2007-2014 Juan Linietsky, Ariel Manzur | O editor exibe o texto em Ajuda > Sobre a Godot > Licença (e em Componentes de terceiros). O jogo exportado inclui o aviso exigido; nenhum arquivo `LICENSE` da engine é versionado neste repositório |

O addon de testes GUT (`addons/gut/`, MIT, © 2018 Tom "Butch" Wesley) traz a própria licença em
`addons/gut/LICENSE.md` e a fonte Anonymous Pro em `addons/gut/fonts/OFL.txt`. O preset de exportação não filtra `addons/`; se o GUT for no pacote, essas licenças devem acompanhá-lo.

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
| `sounds/music/musica_marta_sangrenta.wav` | autor e licença: A CONFIRMAR PELO USUÁRIO | Fim do Dia 2, cena da Marta ensanguentada (do apagão ao fim da cena) |

## Efeitos sonoros

Os 54 arquivos de `sounds/sfx/` vêm do Freesound, todos em [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/),
conferidos pela API (`licenca_api` em `sounds/sfx/LICENSES.csv`, que guarda também MD5 do original,
SHA-256 do convertido, duração e formato). Recortes e volumes são aplicados em tempo de execução
(`autoload/audio/sfx_catalog.gd`); a única cópia tratada está descrita em
`docs/audio/sprint45_tratamentos.md`.

| ID | Arquivo no projeto | Título | Autor | Licença | Origem |
|---|---|---|---|---|---|
| A01 | `sounds/sfx/reception/a01_key_press.wav` | Keyboard - Press down | Foxfire- | CC0 1.0 | <https://freesound.org/people/Foxfire-/sounds/570754/> |
| A02 | `sounds/sfx/reception/a02_confirm.wav` | Button Clicking 3 (Single) | Sheyvan | CC0 1.0 | <https://freesound.org/people/Sheyvan/sounds/494489/> |
| A06 | `sounds/sfx/reception/a06_phone_pickup.wav` | Phone Pickup.wav | ThunderQuads | CC0 1.0 | <https://freesound.org/people/ThunderQuads/sounds/467199/> |
| A07 | `sounds/sfx/reception/a07_phone_disconnect.wav` | phone-hang-up.wav | SkooledZone | CC0 1.0 | <https://freesound.org/people/SkooledZone/sounds/584422/> |
| B01 | `sounds/sfx/elevators/b01_elevator_open.wav` | elevator door open 1a | Yoyodaman234 | CC0 1.0 | <https://freesound.org/people/Yoyodaman234/sounds/257906/> |
| B02 | `sounds/sfx/elevators/b02_elevator_close.wav` | Opening and closing elevator doors | nomerodin1 | CC0 1.0 | <https://freesound.org/people/nomerodin1/sounds/723110/> |
| B03 | `sounds/sfx/elevators/b03_elevator_motor.ogg` | Elevator; ambience.wav | TylerAM | CC0 1.0 | <https://freesound.org/people/TylerAM/sounds/389661/> |
| C03 | `sounds/sfx/horror/c03_knock_01.wav` | Door Knock - with urgency.wav | FreqMan | CC0 1.0 | <https://beta.freesound.org/people/FreqMan/sounds/144510/> |
| C03 | `sounds/sfx/horror/c03_knock_02.wav` | Knock on Door | Ultra-Edward | CC0 1.0 | <https://freesound.org/people/Ultra-Edward/sounds/789382/> |
| C03 | `sounds/sfx/horror/c03_knock_03.wav` | Knock on door metal | MarcelWagner | CC0 1.0 | <https://freesound.org/people/MarcelWagner/sounds/639658/> |
| C07 | `sounds/sfx/horror/c07_marta_laugh.wav` | Female Evil Laugh | mvVoiceActing | CC0 1.0 | <https://freesound.org/people/mvVoiceActing/sounds/219778/> |
| D01 | `sounds/sfx/basement/d01_running_concrete.ogg` | Footsteps Running On Concrete Floor Fast Pace.wav | ralph.whitehead | CC0 1.0 | <https://freesound.org/people/ralph.whitehead/sounds/565708/> |
| D02 | `sounds/sfx/basement/d02_walking_concrete.ogg` | walking indoors on concrete floor 1 | FOSSarts | CC0 1.0 | <https://freesound.org/people/FOSSarts/sounds/740419/> |
| D05 | `sounds/sfx/basement/d05_service_door.wav` | Door sliding along a metal track | wlabarron | CC0 1.0 | <https://freesound.org/people/wlabarron/sounds/509114/> |
| D07 | `sounds/sfx/basement/d07_shovel_hit.wav` | Shovel Thwack 2.wav | snardin42 | CC0 1.0 | <https://freesound.org/people/snardin42/sounds/73201/> |
| D11 | `sounds/sfx/basement/d11_game_over.wav` | Quiet Thud | ominouswhoosh | CC0 1.0 | <https://freesound.org/people/ominouswhoosh/sounds/679774/> |
| E01 | `sounds/sfx/prologue/e01_sidewalk_steps.ogg` | concrete footsteps | seth-m | CC0 1.0 | <https://freesound.org/people/seth-m/sounds/271039/> |
| A03 | `sounds/sfx/reception/a03_reject.wav` | UIClick_clay plop various negative UI_Funky Audio_FASS.wav | Funky_Audio | CC0 1.0 | <https://freesound.org/people/Funky_Audio/sounds/702999/> |
| A04 | `sounds/sfx/reception/a04_clipboard.wav` | CLIPBOARD_DROPPED.WAV | dansotak | CC0 1.0 | <https://freesound.org/people/dansotak/sounds/137714/> |
| A04 | `sounds/sfx/reception/a04_paper.wav` | picking_up_putting_down_paper | steenish | CC0 1.0 | <https://freesound.org/people/steenish/sounds/831374/> |
| A05 | `sounds/sfx/reception/a05_rulebook.wav` | Book grab open and close hard.wav | johnvand | CC0 1.0 | <https://freesound.org/people/johnvand/sounds/450139/> |
| G01 | `sounds/sfx/dialogue/g01_dialogue_blip.wav` | Talking - [Rpg] 1 | colorsCrimsonTears | CC0 1.0 | <https://freesound.org/people/colorsCrimsonTears/sounds/641903/> |
| B04 | `sounds/sfx/elevators/b04_basement_descent.ogg` | Elevator - lift - small - old - mecanic - building -metal - door - button - outside - inside.wav | ValentinPetiteau | CC0 1.0 | <https://freesound.org/people/ValentinPetiteau/sounds/564391/> |
| B05 | `sounds/sfx/elevators/b05_floor_beep.wav` | beep.wav | MeTwo99 | CC0 1.0 | <https://freesound.org/people/MeTwo99/sounds/148694/> |
| C01 | `sounds/sfx/horror/c01_fluorescent_hum.ogg` | Flickering Fluorescent Light with Background Hum (Seamless Loop, 44100 Hz Mono) | kentspublicdomain | CC0 1.0 | <https://freesound.org/people/kentspublicdomain/sounds/777053/> |
| C01 | `sounds/sfx/horror/c01_flicker.wav` | Light switch fluorescent flickering electric bulb BANFF 190107.flac | TRP | CC0 1.0 | <https://freesound.org/people/TRP/sounds/574100/> |
| C02 | `sounds/sfx/horror/c02_blackout.wav` | Circuit Breaker 1 SP.wav | sribubba | CC0 1.0 | <https://freesound.org/people/sribubba/sounds/130152/> |
| C04 | `sounds/sfx/horror/c04_distant_metal.wav` | Clangs Distant Creepy | AVstudent | CC0 1.0 | <https://freesound.org/people/AVstudent/sounds/732772/> |
| D03 | `sounds/sfx/basement/d03_breathing.wav` | woman run and breath.wav | MelvinJaepel | CC0 1.0 | <https://freesound.org/people/MelvinJaepel/sounds/435468/> |
| D04 | `sounds/sfx/basement/d04_male_grunt.wav` | VO_Grunt 3 | _MokeyMokey | CC0 1.0 | <https://freesound.org/people/_MokeyMokey/sounds/788783/> |
| D06 | `sounds/sfx/basement/d06_glass_door.wav` | Opening Glass Door | Kraftaggregat | CC0 1.0 | <https://freesound.org/people/Kraftaggregat/sounds/736559/> |
| D06 | `sounds/sfx/basement/d06_entrance_bell.wav` | door open close with bell.wav | BPlayers | CC0 1.0 | <https://freesound.org/people/BPlayers/sounds/506817/> |
| D08 | `sounds/sfx/basement/d08_shovel_whoosh.wav` | Whoosh - Thin wand Bamboo stick - OS ST 2 | Sadiquecat | CC0 1.0 | <https://freesound.org/people/Sadiquecat/sounds/855728/> |
| D09 | `sounds/sfx/basement/d09_body_fall.wav` | Falling body hits the floor | courtneyeck | CC0 1.0 | <https://freesound.org/people/courtneyeck/sounds/673424/> |
| D10 | `sounds/sfx/basement/d10_hammer.wav` | Hammer hitting an anvil | draftcraft | CC0 1.0 | <https://freesound.org/people/draftcraft/sounds/434339/> |
| D14 | `sounds/sfx/basement/d14_police_siren.ogg` | Distant police siren | TuneSeeker | CC0 1.0 | <https://freesound.org/people/TuneSeeker/sounds/802079/> |
| D14 | `sounds/sfx/basement/d14_car_door.wav` | cardoorslam.wav | Mihacappy | CC0 1.0 | <https://freesound.org/people/Mihacappy/sounds/823813/> |
| E02 | `sounds/sfx/prologue/e02_lobby_steps.ogg` | Footsteps marble NYC Interior Lobby Foot step footsteps footstep shuffle steps walking light run.wav | simong1006 | CC0 1.0 | <https://freesound.org/people/simong1006/sounds/544602/> |
| F01 | `sounds/sfx/menu/f01_hover.wav` | Menu UI Hover | avaol | CC0 1.0 | <https://freesound.org/people/avaol/sounds/739251/> |
| F02 | `sounds/sfx/menu/f02_select.wav` | vg_select.wav | Mihacappy | CC0 1.0 | <https://freesound.org/people/Mihacappy/sounds/829014/> |
| F03 | `sounds/sfx/menu/f03_cancel.ogg` | guiclick2.ogg | farpro | CC0 1.0 | <https://freesound.org/people/farpro/sounds/264763/> |
| A08 | `sounds/sfx/reception/a08_stamp.wav` | Stamp | kermite607 | CC0 1.0 | <https://freesound.org/people/kermite607/sounds/362624/> |
| B06 | `sounds/sfx/elevators/b06_elevator_stop.wav` | 3_Lift_STOP.wav | ValentinPetiteau | CC0 1.0 | <https://freesound.org/people/ValentinPetiteau/sounds/564406/> |
| C05 | `sounds/sfx/horror/c05_heartbeat.ogg` | heartbeat-60bpm.wav | loudernoises | CC0 1.0 | <https://freesound.org/people/loudernoises/sounds/332821/> |
| C06 | `sounds/sfx/horror/c06_crt_static.ogg` | TV Static Looping | dotY21 | CC0 1.0 | <https://freesound.org/people/dotY21/sounds/335203/> |
| D12 | `sounds/sfx/basement/d12_chain.wav` | Light Metal Chain Shake | loganzsound | CC0 1.0 | <https://freesound.org/people/loganzsound/sounds/874471/> |
| D12 | `sounds/sfx/basement/d12_chair_creak.wav` | FX SaSc Wood Chair Periodic Creaking Squeak Movement.wav | Profispiesser | CC0 1.0 | <https://freesound.org/people/Profispiesser/sounds/583286/> |
| D13 | `sounds/sfx/basement/d13_water_drip.ogg` | Drip drops leaky basement | antwerpsounddesign | CC0 1.0 | <https://freesound.org/people/antwerpsounddesign/sounds/547253/> |
| D15 | `sounds/sfx/basement/d15_police_steps.wav` | Three People Walking on Concrete – Group Footsteps | ZackSoundLab | CC0 1.0 | <https://freesound.org/people/ZackSoundLab/sounds/789609/> |
| E03 | `sounds/sfx/prologue/e03_phone_vibration.wav` | Phone notification on vibrate | Froey_ | CC0 1.0 | <https://freesound.org/people/Froey_/sounds/759616/> |
| E04 | `sounds/sfx/prologue/e04_chair_sit.wav` | Office Chair - Sitting Down 2.wav | MWsfx | CC0 1.0 | <https://freesound.org/people/MWsfx/sounds/573719/> |
| F04 | `sounds/sfx/menu/f04_pause_open.wav` | PauseMenu_Appear | BaggoNotes | CC0 1.0 | <https://freesound.org/people/BaggoNotes/sounds/721512/> |
| F04 | `sounds/sfx/menu/f04_pause_close.wav` | UI Close menu | SamsterBirdies | CC0 1.0 | <https://freesound.org/people/SamsterBirdies/sounds/587834/> |
| F05 | `sounds/sfx/menu/f05_day_transition.wav` | Low frequency whoosh | DianneLaChauveSouris | CC0 1.0 | <https://freesound.org/people/DianneLaChauveSouris/sounds/398638/> |
| D14 (tratado) | `sounds/sfx/tratados/d14_police_siren_ganho.ogg` | Distant police siren (cópia com ganho de +42,2 dB) | TuneSeeker | CC0 1.0 | <https://freesound.org/people/TuneSeeker/sounds/802079/> |
