# Sprint 45 — Tratamentos de áudio

Os originais de `sounds/sfx/<grupo>/` não foram editados (sha256 iguais aos de `LICENSES.csv`).
Recortes (trechos de arquivos longos) são feitos no player, sem cópia: início e duração ficam em
`autoload/audio/sfx_catalog.gd` (campo `clips`) e estão listados em `sprint45_mapa.md`.

## Cópias tratadas (`sounds/sfx/tratados/`)

| Arquivo | Origem | Motivo | Comando |
|---|---|---|---|
| `d14_police_siren_ganho.ogg` | `basement/d14_police_siren.ogg` (CC0, TuneSeeker, freesound 802079) | Original muito baixo: pico −45,2 dBFS, RMS −63,8 dB. Só ganho; mesma duração (19,25 s), formato e canais. Depois: pico −2,9 dBFS, RMS −21,7 dB. O volume de jogo (−14 dB no catálogo) mantém a sirene distante. | `ffmpeg -i basement/d14_police_siren.ogg -af "volume=42.2dB" -c:a libvorbis -q:a 5 tratados/d14_police_siren_ganho.ogg` |

sha256 da cópia: `98f4325ca547f2f7afff5d0136a110b9a2f358e3a89827cb226ee0ca12bd25f4`.

O D11 (Game Over, pico −24 dBFS) não foi copiado: o ganho de +14 dB é aplicado no player (catálogo).
