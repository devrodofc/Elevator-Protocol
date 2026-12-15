# Figuras PAPER na rua

O menu e a rua vista da recepção usam a mesma população comum. A rotação do
pedestre acompanha o deslocamento. O sprite PAPER aplica o quadro frontal ou
traseiro conforme o ângulo da câmera e mantém o perfil visível durante o giro.

Em `Pedestrians > Looks`, associe `Paper Animation` aos perfis de
`src/npcs/assets/`. `Frames` fornece a pose original para as artes sem perfil
dedicado. As duas variantes masculinas têm caminhada frontal, e `npc_male_2`
também tem caminhada traseira. O ritmo padrão da caminhada é de 6 fps, ajustável
em `UrbanPedestrian > Sprite > Walk Animation Fps`.

A rua da recepção usa os limites locais de `Fixed Route`, as duas posições de
calçada e os parâmetros de população e velocidade de `Pedestrians` e `Traffic`.
O menu mantém seus limites calculados conforme o formato da tela.
