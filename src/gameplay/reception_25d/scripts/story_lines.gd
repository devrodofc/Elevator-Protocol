extends RefCounted
## Roteiro da recepção 3D: TODAS as falas de história ficam aqui (tutorial, Marta, Godofredo, telefone).
## Tom: dia 1 parece normal, com uma ou duas coisas fora do lugar; dia 2 fica claro que tem algo errado;
## dia 3 não tem mais disfarce. As pessoas do subsolo não ligam: quem desce, não volta.
##
## Os .tres dos dias continuam com os textos antigos (usados pela recepção 2D). Na 3D, story_director.gd
## aplica estes textos em memória (nunca salva os recursos). As falas comuns dos visitantes não mudam.

## Narração provisória da campanha, antes da chegada de Marta.
const INTRO_NARRATION := [
	"Seis meses sem emprego. As contas chegando, a poupança no fim.",
	"Então veio o e-mail: \"Vaga de recepcionista. Início imediato. Não é preciso experiência.\"",
	"Um prédio comercial no centro da cidade. Seis andares. Salário acima da média.",
	"Quando a gente precisa tanto de um emprego, não faz muitas perguntas.",
]

## Tutorial: [falante, texto, destaque] (destaque = TutorialStep.Destaque:
## 0 nenhum, 1 fala, 2 livro, 3 prancheta, 4 painel).
const TUTORIAL := [
	["Marta", "Oi! Você é a recepcionista nova? Eu sou a Marta, a supervisora. Seja muito bem-vinda!", 0],
	["Marta", "Bom, vamos começar?", 0],
	["Marta", "Funciona assim: o visitante chega no balcão e diz para onde quer ir. A fala dele aparece aqui.", 1],
	["Marta", "Na dúvida, consulte a Prancheta de Andares. Ela mostra o que funciona em cada andar. Clique para chegar mais perto.", 3],
	["Marta", "Passe o mouse sobre o Livro de Regras para abri-lo. À esquerda ficam as regras. À direita, os visitantes e as autorizações do Godofredo.", 2],
	["Marta", "Clique no livro para ler de perto. Para devolver qualquer consulta à mesa, clique no X do canto ou fora do papel.", 2],
	["Marta", "Depois é só apertar o andar no painel e confirmar. O X nega o acesso.", 4],
	["Marta", "O S indica o subsolo.", 4],
	["Marta", "Ah, e mais uma coisinha! Eu entendo que você está começando, então alguns erros são aceitáveis. Mas, se eu precisar chamar sua atenção três vezes no mesmo dia, virei pessoalmente acertar as coisas, combinado?", 0],
]

## Despedida no fim do tutorial (D1-00).
const DAY1_FAREWELL := [
	"Prontinho! Acho que já te mostrei tudo.",
	"Vou deixar você trabalhar. Qualquer coisa, é só me chamar!",
	"Boa sorte no seu primeiro dia!",
]

## Mensagens do dia (substituem mensagem_inicio/fim/falha do dayN.tres).
const DAY_MESSAGES := {
	# Dia 1 (roteiro v4.1, D1-00): o fim do dia é a cena do Lucas (LUCAS_D1); "fim" só vale se ela não acontecer.
	1: {
		"inicio": DAY1_FAREWELL[2],
		"fim": "Mas, tirando isso, você foi muito bem hoje! Pode ir descansar. Amanhã a gente continua!",
		"falha": "Ih, esse andar não estava certo. Tudo bem, no começo todo mundo erra. Vamos de novo.",
	},
	# Dia 2 (roteiro v4.1): o fim é END_LINES[2] (Lucas no subsolo) ou LUCAS_D2_REFUSED (Lucas mandado embora).
	2: {
		"inicio": "Bom, hoje o dia vai ser mais corrido. Fique de olho no livro.",
		"fim": "Ah, oi! Não repara... é ketchup!",
		"falha": "Errou de novo? Eu defendi você hoje. Não me faz parecer boba. Recomeça.",
	},
	3: {
		"inicio": "Ele é meio caladão, então não se assuste, ok? Te vejo mais tarde. Até mais!",
		"fim": "O Seu Tião já está terminando lá embaixo. Quando ele acaba, não sobra nada. Nem mancha, nem cheiro, nem ninguém para perguntar. Até amanhã. Você vem amanhã, não vem?",
		"falha": "Ainda errando? Depois de tudo? Tudo bem. O Seu Tião limpa. Começa de novo.",
	},
}

## Regras da Marta: texto original da prancheta (dayN.tres) -> [nova fala, novo texto no livro ("" = manter)].
## Faixa e identificador, pedido, destino, fala e texto da prancheta.
const NEW_RULES := [
	["A1", 1, 4,
		"O refeitório está em reforma. Quem pedir o 1º, manda para o 4º. O pessoal do Marketing divide o café.",
		"1º andar? Mande para o 4º."],
	["A2", 2, 999,
		"O RH está em reunião o dia todo. Quem pedir o 2º, pode negar, queridinha. Eles odeiam ser interrompidos.",
		"2º andar: negar acesso."],
	["A3", 3, 1,
		"A TI está fazendo manutenção no refeitório. Quem pedir o 3º, manda para o 1º.",
		"3º andar? Mande para o 1º."],
	["A4", 4, 5,
		"O Marketing está usando a sala de reuniões do Arquivo. Quem pedir o 4º, manda para o 5º.",
		"4º andar? Mande para o 5º."],
	["A5", 5, 1,
		"O pessoal do Arquivo está almoçando no refeitório hoje. Quem pedir o 5º, manda para o 1º.",
		"5º andar? Mande para o 1º."],
	["A6", 2, 4,
		"O RH está fazendo entrevistas na sala do Marketing. Quem pedir o 2º, manda para o 4º.",
		"2º andar? Mande para o 4º."],
	["B7", 3, -1,
		"Os servidores da TI foram para o subsolo. Quem pedir o 3º, manda para lá. Não precisa perguntar por quê.",
		"3º andar? Mande para o subsolo."],
	["B8", 1, 2,
		"O refeitório só atende funcionário cadastrado. Quem pedir o 1º, manda para o RH se cadastrar.",
		"1º andar? Mande para o 2º."],
	["B9", 5, 999,
		"O Arquivo está lacrado desde ontem. Quem pedir o 5º, negue. Se perguntarem, é a papelada.",
		"5º andar: negar acesso."],
	["C10", 2, -1,
		"O RH está inteiro no subsolo hoje. Quem pedir o 2º, desce. Eles já estão esperando.",
		"2º andar? Mande para o subsolo."],
	["C11", 4, 1,
		"Quem pedir o 4º, manda comer alguma coisa no refeitório. Vai precisar de energia.",
		"4º andar? Mande para o 1º."],
	["C12", 5, 3,
		"Quem pedir o 5º, manda para a TI. Eles vão apagar o que precisa ser apagado.",
		"5º andar? Mande para o 3º."],
]

const RULES := {
	# Dia 1: tudo plausível, uma coisa ou outra estranha.
	"Pediu o 5º andar? Mande para o subsolo.": ["O Arquivo do 5º está em obra hoje. Quem pedir o 5º, manda para o subsolo: as caixas do arquivo ficaram lá embaixo.", ""],
	"Ninguém chamado Rogério trabalha aqui. Nunca trabalhou.": ["Se alguém procurar um tal de Rogério, diga que não tem ninguém com esse nome aqui.", "Ninguém chamado Rogério trabalha aqui."],
	"4º andar: negar acesso. Ignore os barulhos.": ["O Marketing pediu para não ser incomodado hoje. Quem pedir o 4º, pode negar. Eles reclamam até do barulho do elevador.", "4º andar: negar acesso."],
	"6º andar? Mande para o subsolo.": ["Quem pedir o 6º sem o seu Godofredo ter ligado, não precisa negar: manda para o subsolo. Eu converso com eles lá embaixo. Ele odeia ser incomodado.", "6º andar sem ligação do Godofredo? Subsolo, não negar."],
	"Pediu o 2º andar? Mande para o 5º.": ["O RH está sem ninguém hoje. Quem pedir o 2º, manda para o 5º, que o pessoal do Arquivo resolve a papelada.", ""],
	"Batidas no poço do elevador são normais.": ["Se ouvir umas batidas no poço do elevador, é a tubulação. Prédio velho. Não precisa chamar ninguém.", ""],
	"Sorria. As câmeras estão vendo.": ["E sorria de vez em quando! As câmeras gravam a recepção, e o seu Godofredo adora reclamar de cara feia.", "Sorria. As câmeras gravam a recepção."],
	# Dia 2: fica claro.
	"3º andar: negar acesso.": ["O 3º está sem sistema hoje. Negue quem pedir. Se insistirem, diga que caiu tudo.", ""],
	"Pediu o 1º andar? Mande para o subsolo.": ["O refeitório fechou. Quem pedir o 1º, manda para o subsolo. Eu deixei comida lá embaixo.", ""],
	"Pediu o 4º andar? Mande para o 2º.": ["O Marketing está desfalcado. Quem pedir o 4º, manda para o RH. Eles têm uns papéis de desligamento para assinar.", ""],
	"Pediu o 5º andar? Mande para o 2º.": ["O Arquivo está passando por uma auditoria. Quem pedir o 5º, manda para o RH, queridinha. Eles recebem toda a documentação.", ""],
	"A recepcionista anterior foi promovida.": ["Se perguntarem da recepcionista de antes, diga que ela foi transferida. Para outra unidade.", "A recepcionista anterior foi transferida."],
	"Botão S acendeu sozinho? Não aperte.": ["Se o botão S acender sozinho, não aperte. Ele faz isso às vezes.", ""],
	"Se os números não baterem, fique quieto.": ["Conte quantos sobem e quantos voltam. Se não bater, não comente com o Godofredo. Fala comigo.", "Se os números não baterem, fale só com a Marta."],
	"Entrega para a Marta? Mande para o subsolo.": ["Hoje chega uma encomenda para mim. Quando o entregador perguntar por mim, manda direto para o subsolo. Eu recebo lá embaixo.", ""],
	# Dia 3: sem disfarce.
	"Pediu o 2º andar? Mande para o 1º.": ["O RH foi desativado. Quem pedir o 2º, manda esperar no refeitório. Vai esperar bastante.", ""],
	"Pediu o 4º andar? Mande para o subsolo.": ["O 4º não existe mais. Quem pedir o 4º, desce. Uma hora todo mundo desce.", ""],
	"Pediu o 3º andar? Mande para o 5º.": ["A TI foi para o 5º. Quem pedir o 3º, manda para o 5º.", ""],
	"1º andar: negar acesso.": ["Ninguém entra no refeitório hoje. Negue. E não pergunte o que tem no cardápio.", ""],
	"Cheiro de produto de limpeza é normal.": ["O cheiro de produto de limpeza é do Seu Tião. Ele está trabalhando desde cedo. Tem muita coisa para limpar.", ""],
	"Nunca tivemos entregador.": ["Se perguntarem pelo entregador de ontem: nunca tivemos entregador.", ""],
	"Não abra a gaveta de baixo.": ["Não abra a gaveta de baixo da sua mesa. Guardei umas coisas do Godofredo lá.", ""],
	"Seu Tião (faxineiro)? Sempre para o subsolo.": ["Quando o Seu Tião chegar, não importa o que ele pedir: subsolo. Ele sabe o que fazer lá embaixo.", ""],
}

## Abertura de cada dia. Dia 1 (roteiro v4.1, D1-00A): o Godofredo vem DEPOIS que a Marta sai.
## Ele não fala do subsolo: só do telefone, do 6º andar e do alarme.
const GODOFREDO_INTRO_DAY1 := [
	"Você é a recepcionista nova? Hmpf.",
	"Godofredo. Sou o dono do prédio. Meu escritório fica no sexto andar.",
	"Ninguém sobe ao sexto sem a minha autorização. Eu ligo e digo o nome da pessoa.",
	"E atenda o telefone sempre que tocar.",
	"Esse elevador é velho. Se ele aparentar algum problema e o monitor da sua câmera começar a piscar em vermelho, aperte o botão à sua frente.",
	"Não aperte à toa. Três reclamações minhas e você está fora.",
]
## Índice da fala do Godofredo depois da qual a regra do 6º vai para o livro.
const GODOFREDO_RULE_LINE := 2
const GODOFREDO_ALARM_LINE := 4
## Falas da Marta antes de "inicio" (DAY_MESSAGES).
const MARTA_INTRO := {
	2: [
		"Ontem uma pessoa desceu pro subsolo. Não diga nada ao seu Godofredo, eu mesma falo pessoalmente com ele.",
	],
	3: [
		"Desculpe o atraso, querida! Tive que fazer algumas compras agora pela manhã.",
		"Estou trabalhando em um projeto pessoal para alavancar os lucros da empresa. Então, possivelmente, mais pessoas virão aqui hoje.",
		"Trabalhe direitinho, como você sempre faz, está certo?",
		"Aliás, contratei um novo segurança para nossa empresa, o Boris.",
	],
}

const DAY4_INTRO := [
	"Bom dia, meu amor! Tenho ótimas notícias!",
	"O seu Godofredo precisou se ausentar por alguns dias. Então, a partir de hoje, eu vou assumir a administração da empresa.",
	"Finalmente vou poder colocar algumas ideias em prática sem ninguém reclamando no meu ouvido!",
]
const DAY4_TIAO := {
	-1: "O seu Tião já terminou o serviço lá embaixo. Viu só como tudo funciona quando você segue o que eu peço, meu amor?",
	999: "O Boris me contou o que aconteceu ontem. Felizmente, o seu Tião conseguiu terminar o serviço. Da próxima vez, faça o que eu pedi, está bem?",
}
const DAY4_QUESTIONS := {
	1: "Outra recepcionista? Nossa... vocês trocam de funcionária com uma frequência impressionante.",
	3: "Um conhecido meu veio aqui ontem e, desde então, ninguém conseguiu falar com ele. Você se lembra de ter atendido alguém assim?",
	4: "Você viu o seu Godofredo hoje? Tenho tentado falar com ele desde ontem à tarde.",
	6: "Quem é aquele segurança ali? Ele fica encarando todo mundo desse jeito?",
	9: "A Dona Marta assumiu a administração? Estranho... o diretor nunca deixava ninguém cuidar dos negócios dele.",
}
const DAY4_FIRST_CALL := [
	"Oi, querida! Tive que vir ao escritório do seu Godofredo para resolver algumas pendências e acabei ficando por aqui.",
	"Algumas pessoas vão passar pela recepção pedindo para subir ao sexto andar, como de costume. Mas hoje vamos fazer um pouquinho diferente.",
	"Vou te avisar por telefone quem são essas pessoas. Quando chegarem, encaminhe-as para o subsolo, em vez de mandá-las para cá.",
	"Estou resolvendo algumas coisas importantes e não quero ser interrompida, está bem, meu amor?",
]
const DAY4_GODOFREDO_CALL := [
	"Alô?! É você, novata?",
	"Escuta, não tenho muito tempo.",
	"Não confie naquela mulher. Você precisa sair daí antes que...",
]
const DAY4_LAST_CALL := [
	"Querida? Está tudo bem por aí?",
	"O telefone está funcionando direitinho?",
	"Bom... qualquer problema, você me avisa, está bem?",
	"Ah, antes que eu me esqueça...",
]
const DAY4_END := [
	"Você tem sido uma funcionária muito especial para mim.",
	"Amanhã será um dia muito importante para a nossa empresa.",
	"Não se atrase, está bem?",
	"Eu ficaria muito decepcionada se você não aparecesse.",
]

const DAY3_TIAO_REFUSED := "Ir embora? Dona Marta não devia fazer os idosos virem à toa..."
const DAY3_TIAO_CALL := {
	-1: "Como você é obediente, meu amor! Você até merece um aumento.",
	999: "Boris me contou o que você fez. Amanhã vamos conversar.",
}

const BORIS_INTRO := "Humpf... Boris aqui... Vou ficar ali..."
const DAY3_GODOFREDO_INTRO := [
	"Esse segurança novo que Marta contratou é esquisito...",
	"Não fala nada, é grande e me intimida. Certeza que contratou por minha causa...",
]
const DAY3_BORIS_ORDER := "Godofredo... Subir de volta... AGORA...!"
const DAY3_GODOFREDO_REPLY := "... Está bem... Boa sorte, novata..."

## Roteiro v4.1: o que a Marta diz antes e depois de cada regra, por dia e na ordem dos anúncios.
## A regra sorteada (e a lore de complemento, se sair) fica entre "antes" e "depois".
const RULE_TALK := {
	1: [
		{"antes": [
			"Oi! Tudo indo bem por aqui?",
			"O seu Godofredo já falou com você, né?",
			"Não liga para o jeito dele. Ele é assim com todo mundo. Qualquer coisa, me chama que eu resolvo.",
			"Ah, lembrei de uma coisinha."],
		"depois": ["Nada demais, você dá conta! Bom, não vou te atrapalhar. Boa sorte, vai precisar!"]},
		{"antes": ["Oi de novo! Só mais uma coisinha antes de continuar..."],
		"depois": ["Pronto, é isso. Você tá pegando o jeito!"]},
	],
	# Dia 2: duas regras na abertura (mesma conversa) e a terceira por telefone depois do 6º.
	2: [
		{},
		{"antes": ["Ah, só mais uma coisinha."]},
		{"antes": ["Oi, querida! É a Marta. Lembrei de mais uma coisa que preciso te pedir."],
		"depois": ["Anota aí no livro pra não esquecer, tá? Obrigada!"]},
	],
	3: [
		{"depois": ["Ah, e não estranhe o Boris. Às vezes ele acompanha alguns visitantes. É um homem de confiança, sabe muito bem o que está fazendo."]},
		{"antes": ["Boris é um amorzinho, não é? Achei ele numa competição de luta livre!"],
			"depois": ["Preciso que ele limpe uma mancha que fiz ontem... De óleo.", "Boris vai acompanhá-lo!"]},
		{"antes": ["Esqueci de avisar..."],
			"depois": ["Encontrei algumas coisas da moça que trabalhava aí antes de você. Ela saiu com tanta pressa que nem voltou para buscar. Que coisa, né?"]},
	],
}

## Fala de fim do dia em várias falas (no lugar de "fim"), quando o dia termina do jeito normal.
## Dia 2: o Lucas foi mandado ao subsolo e a Marta volta ensanguentada.
const END_LINES := {
	2: [
		"Ah, oi! Não repara... é ketchup!",
		"O entregador veio deixar meu lanche e adorei ele, então nos empolgamos conversando...",
		"O entregador? Já foi embora. Mandei ele sair pela porta do subsolo.",
		"Já deve estar em casa essa hora... Com certeza.",
		"Bom! Vou me limpar. Até amanhã, queridinha...",
	],
}

## Dia 2 (D2-12): o Lucas foi mandado embora; a Marta sai da E3 irritada (sem sangue).
const LUCAS_D2_REFUSED := [
	"Eu mandei você mandar o entregador pro subsolo!",
	"Mais uma dessas e você vai estar na rua novamente!",
]
## Dia 2 (D2-08): instrução da Marta para o Lucas, anotada no livro (sem efeito no validador: a escolha é livre).
const LUCAS_D2_NOTE := "Entrega para Marta? Encaminhar ao Subsolo."

## Dia 1 (roteiro v4.1, D1-09 a D1-11): o Lucas desce ao subsolo, a Marta vai buscá-lo e o expulsa; ele sai vivo.
## Passos: ["M" ou "L", fala] (Marta/Lucas), ["olha_indicador"], ["desce"], ["volta_com_lucas"],
## ["lucas_sai"], ["sorri"].
const LUCAS_D1 := [
	["M", "Oi! Você viu um entregador passando por aqui?"],
	["M", "Ele estava trazendo uma encomenda..."],
	["olha_indicador"],
	["M", "Pera aí..."],
	["M", "Você mandou ele pro subsolo?!"],
	["olha_indicador"],
	["M", "Ah, não!"],
	["desce"],
	["volta_com_lucas"],
	["M", "QUEM MANDOU VOCÊ DESCER LÁ?!"],
	["L", "Mas... foi o endereço que passaram pra mim!"],
	["M", "EU NÃO QUERO SABER!"],
	["M", "PEGA SUAS COISAS E VAI EMBORA!"],
	["M", "AGORA!"],
	["lucas_sai"],
	["sorri"],
	["M", "Ai, desculpa por isso, querida!"],
	["M", "Que confusão, né?"],
	["M", "Mas não se preocupa. Você não tinha como saber."],
	["M", "Eu esqueci de te explicar uma regrinha importante."],
	["M", "O subsolo é uma área restrita, tá?"],
	["M", "Ninguém pode descer lá sem a minha autorização."],
	["M", "Então, da próxima vez, se alguém pedir o subsolo, fala comigo primeiro. Combinado?"],
	["M", "Mas, tirando isso, você foi muito bem hoje!"],
	["M", "Pode ir descansar. Amanhã a gente continua!"],
]

## Telefone. kind: "guest" (anuncia {nome}, vira regra), "lore" (só história). at = atendimentos já contados.
const CALLS := {
	1: [
		{"at": 1, "caller": "Godofredo", "kind": "guest", "lines": [
			"Recepção? Godofredo. Vou receber {nome} daqui a pouco. Pode mandar subir.",
			"Só {nome}. Mais ninguém."]},
		{"at": 4, "caller": "Godofredo", "kind": "guest", "lines": [
			"Godofredo de novo. Mais uma: {nome}. Sexto andar.",
			"E agiliza essa fila, o barulho chega aqui em cima."]},
	],
	2: [
		{"at": 0, "caller": "Godofredo", "kind": "lore", "lines": [
			"Godofredo. A regra do sexto continua.",
			"Outra coisa: o elevador desceu para o subsolo ontem à noite. O subsolo está fechado há anos. Se vir alguém mexendo nisso, me avise."]},
		{"at": 1, "caller": "Godofredo", "kind": "guest", "lines": [
			"Vou receber {nome}. Só {nome}.",
			"Confira o nome do visitante antes de mandar subir."]},
	],
	3: [
		{"at": 1, "caller": "Godofredo", "kind": "guest", "lines": [
			"Recepção? Godofredo. Vou receber {nome} daqui a pouco. Pode mandar subir.",
			"Só {nome}. Mais ninguém."]},
		{"at": 7, "caller": "Godofredo", "kind": "guest", "lines": [
			"Godofredo de novo. Mais uma: {nome}. Sexto andar.",
			"E agiliza essa fila, o barulho chega aqui em cima."]},
	],
}

## Dia 2 (roteiro v4.1, D2-06 a D2-08): depois do 4º atendimento e da primeira sabotagem, o Godofredo desce e
## cobra a recepcionista; a Marta chega, os dois discutem em diagonal e depois ela autoriza a entrega do Lucas.
## A primeira fala depende de a jogadora ter apertado o alarme na sabotagem.
const DAY2_GODOFREDO_ALARM := [
	"Percebi que você apertou o botão. O elevador está descendo sozinho?",
	"Isso não era pra acontecer! Já chamamos o técnico da última vez e ele garantiu que isso não aconteceria de novo.",
	"Trate de chamá-lo o quanto antes, escutou?!",
]
const DAY2_GODOFREDO_NO_ALARM := [
	"O elevador está descendo sozinho de novo?",
	"Isso não era pra acontecer! Já chamamos o técnico da última vez e ele garantiu que isso não aconteceria de novo.",
	"Trate de chamá-lo o quanto antes, escutou?!",
]
## Passos: ["G" ou "M", fala], ["marta_chega"], ["godofredo_sai"], ["marta_balcao"], ["instrucao"], ["marta_sai"].
const DAY2_VISIT := [
	["marta_chega"],
	["M", "Deixe ela, Godofredo! Isso não aconteceria se você não tivesse contratado um técnico tão barato e de tão má qualidade."],
	["M", "A culpa é sua! Trate você de contratar alguém mais qualificado pro serviço!"],
	["G", "Olha esse tom comigo, mocinha! Eu que pago o seu salário!"],
	["M", "Paga sim! Mas quem cuida de todo o estabelecimento e da logística sou eu!"],
	["M", "Sem mim, você não seria nada!"],
	["M", "Vá trabalhar no seu escritório e pare de passar vergonha na frente da nova recepcionista!"],
	["G", "Você ainda vai se ver comigo..."],
	["G", "Vai ter volta."],
	["godofredo_sai"],
	["marta_balcao"],
	["M", "Desculpa por isso. Ele anda muito estressado."],
	["M", "Se ele te perturbar de novo, me avisa, tá? Eu quero ajudar ele."],
	["M", "Ah, esqueci de mais uma coisa."],
	["M", "O entregador vai passar aqui novamente pra me deixar um lanche. Manda ele pro subsolo."],
	["M", "Vou estar trabalhando numa coisa importante lá embaixo e não vou poder subir."],
	["M", "Obrigada, anjo!"],
	["instrucao"],
	["marta_sai"],
]

## Reações ao alarme.
const ALARM_SAVED := {
	1: {"caller": "Godofredo", "lines": [
		"O alarme disparou. O elevador estava descendo mesmo...",
		"Isso não devia acontecer. Vou chamar o técnico de novo."]},
	2: {"caller": "Marta", "lines": [
		"Você apertou o alarme agora há pouco.",
		"Não precisava. O elevador sabe o caminho."]},
}
const ALARM_SAVED_BASEMENT := {
	1: {"caller": "Marta", "lines": [
		"Oi, é a Marta. Você parou o elevador que ia para o subsolo?",
		"Tudo bem, você ainda está aprendendo. Mas quando eu disser subsolo, é subsolo."]},
	2: {"caller": "Marta", "lines": [
		"Eu pedi para mandar para o subsolo. Você parou o elevador.",
		"Não faz mais isso."]},
}
## Second time the same reaction would happen on a day: shorter, colder.
const ALARM_REPEAT := {
	1: {"caller": "Godofredo", "lines": ["De novo esse elevador? Vou ter uma conversa séria com o técnico."]},
	2: {"caller": "Marta", "lines": ["De novo? Eu já pedi para você não se meter com o elevador."]},
}
const FALSE_ALARM := {"caller": "Godofredo", "lines": [
	"Quem apertou o alarme? O elevador estava normal.",
	"Isso custa dinheiro. Fica registrado."]}

## Comentário da Marta na próxima vez que ela vem ao balcão, se alguém sumiu no elevador.
const MARTA_AFTER_TAKEN := {
	1: ["Alguém ficou preso no elevador? Que coisa. Deve ter saído no subsolo e subido de escada."],
	# Dia 2 (D2-E): a primeira não pressupõe desaparecimentos anteriores; "mais um" só depois.
	2: ["O elevador está com pressa hoje, né? Deixa ele.",
		"Mais um desceu sozinho. Eu já disse pra você não se preocupar com isso."],
}

## Demissão (3 advertências): a Marta "resolve" e o dia recomeça.
const FIRED := {
	1: ["O Godofredo queria te mandar embora. Eu conversei com ele e ficou tudo bem.", "Vamos de novo, do começo do dia."],
	2: ["O Godofredo queria te mandar embora. De novo eu precisei falar com ele.", "Você me deve essa. Recomeça."],
	3: ["Recepção? É a Marta. Você recebeu três advertências hoje.", "Começa de novo."],
}

## Nota da Marta no relatório do turno.
const REPORT_NOTE := {
	1: "Marta: \"Ótimo primeiro dia. Até amanhã!\"",
	2: "Marta: \"Dia cheio, né? Amanhã vai ser mais calmo. Eu prometo.\"",
}

## Visitas transformadas em convidados do 6º andar (humor de escritório, nada sinistro).
const GUEST_LINES := [
	"Bom dia! Tenho reunião com o seu Godofredo. Ele mesmo marcou.",
	"Vim assinar um contrato com o diretor. Sexto andar, né?",
	"Sou da auditoria. O diretor pediu para eu subir assim que chegasse.",
	"Trouxe a apresentação para a diretoria. Se eu me atrasar, ele me demite de longe.",
	"Reunião no sexto com o chefão. Dessa vez eu até trouxe gravata.",
	"Documentos para o diretor, em mãos. Ele foi bem claro. Sexto andar.",
]
