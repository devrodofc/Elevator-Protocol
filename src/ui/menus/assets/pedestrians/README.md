# Figuras de papel do menu urbano

Como na recepção, a face frontal é o eixo local +Z e acompanha o deslocamento no
chão. Na espera, o pedestre mantém a orientação da rota. A câmera vê o plano de
frente, pelo verso ou de perfil conforme sua posição na órbita.

No Inspector, edite `Pedestrians > Looks > Frames`. Use `walk_front` e
`idle_front` para a face frontal. Por enquanto, essa face pode ser vista dos
dois lados do papel. Quando houver arte traseira, adicione `walk_back` e
`idle_back` ao mesmo recurso. O segundo plano, voltado para o lado oposto,
passa a mostrar o verso fisicamente. Se faltar uma animação de um dos estados,
o verso usa a outra disponível e congela a marcha ao parar.

Mantenha a base de cada quadro na linha dos pés e use a mesma escala de pixel
para as duas faces. Marta e NPC masculino 1 já têm marcha frontal. Os demais
perfis têm uma pose frontal estática. Todos aguardam arte traseira.
