class_name Scenarios
extends RefCounted
## Cenários prontos para construir. Cada um tem tamanho, chão, estação, tempo e hora de começo
## fixos, um entorno próprio (montado por ScenarioScenery) e um elemento vivo sutil
## ("live": folhas, pétalas, vagalumes, vapor...). O "bairro" é o de sempre: o único com
## estação e tempo livres, e onde abrem as casas salvas antes dos cenários existirem.
## O terreno de construir é sempre plano: desnível, água e pedras ficam só em volta.

const BAIRRO := "bairro"

## size = [colunas, linhas]; time = hora em que o cenário abre (o relógio continua livre).
const LIST := [
	{"id": "clareira", "name": "Clareira de outono", "size": [30, 20], "ground": "grama", "season": "outono", "weather": "limpo", "time": 15.5, "live": "folhas",
		"light": {"sun": "ffc58a", "fog": "f2d2b0", "drop": 5.0},
		"desc": "Grama musgosa no meio de árvores alaranjadas, cogumelos, pedras com musgo e um riacho raso no canto."},
	{"id": "prado", "name": "Prado de flores", "size": [30, 20], "ground": "grama", "season": "primavera", "weather": "limpo", "time": 10.5, "live": "carpas",
		"desc": "Campo de margaridas, lavandas e girassóis, cerca rústica e uma pontezinha sobre o lago das carpas."},
	{"id": "cerejeiras", "name": "Jardim de cerejeiras", "size": [20, 15], "ground": "grama", "season": "primavera", "weather": "limpo", "time": 16.0, "live": "petalas",
		"desc": "Cerejeiras cor-de-rosa soltando pétalas, lanternas de pedra e um caminho de lajotas."},
	{"id": "termas", "name": "Vale nevado com termas", "size": [30, 20], "ground": "grama", "season": "inverno", "weather": "neve", "time": 17.0, "live": "vapor",
		"desc": "Neve fofa, pinheiros, cercas de madeira e uma fonte de água quente soltando vapor."},
	{"id": "lavanda", "name": "Campo de lavanda", "size": [30, 20], "ground": "terra", "season": "verao", "weather": "limpo", "time": 18.2, "live": "moinho",
		"desc": "Terra batida no meio de fileiras de lavanda até o horizonte, com um moinho ao longe e o sol se pondo."},
	{"id": "lago", "name": "Margem do lago", "size": [30, 20], "ground": "grama", "season": "verao", "weather": "limpo", "time": 9.5, "live": "agua",
		"desc": "Um gramado que termina num lago calmo com vitórias-régias, juncos e um píer com barquinho."},
	{"id": "ilhota", "name": "Ilhota no lago", "size": [18, 14], "ground": "grama", "season": "verao", "weather": "neblina", "time": 7.5, "live": "agua",
		"desc": "Um pedacinho de terra cercado de água parada, juncos e um píer de madeira. Isolado e tranquilo."},
	{"id": "praia", "name": "Praia com falésia", "size": [40, 28], "ground": "areia", "season": "verao", "weather": "limpo", "time": 11.0, "live": "ondas",
		"desc": "Areia clara com conchas e estrelas-do-mar, um paredão de pedra atrás e ondas mansas na beira."},
	{"id": "pantano", "name": "Pântano dos vagalumes", "size": [30, 20], "ground": "grama", "season": "verao", "weather": "limpo", "time": 20.5, "live": "vagalumes",
		"desc": "Árvores tortas com musgo pendurado, raízes, tábuas boiando na água parada e vagalumes à noite."},
	{"id": "oasis", "name": "Oásis no deserto", "size": [30, 20], "ground": "areia", "season": "verao", "weather": "limpo", "time": 12.0, "live": "agua",
		"desc": "Dunas suaves em volta de um poço d'água com palmeiras e cactos floridos."},
	{"id": "vila", "name": "Rua de vila antiga", "size": [20, 15], "ground": "terra", "season": "outono", "weather": "limpo", "time": 17.5, "live": "fumaca",
		"desc": "Um lote entre duas casinhas numa rua de paralelepípedos, postes antigos e um café ao lado."},
	{"id": "estreito", "name": "Terreno entre prédios", "size": [12, 30], "ground": "terra", "season": "verao", "weather": "limpo", "time": 14.0, "live": "varal",
		"light": {"sun": "ffe0b0", "shadow": "9fb4dc", "drop": 6.0},
		"desc": "Uma faixa estreita e comprida entre duas fachadas, com um poste antigo e uma bicicleta encostada."},
	{"id": "ruinas", "name": "Ruínas com árvore gigante", "size": [40, 28], "ground": "grama", "season": "verao", "weather": "limpo", "time": 16.5, "live": "folhas",
		"desc": "Arcos de pedra quebrados, colunas com hera e uma árvore gigante que já faz parte do lugar."},
	{"id": "montanha", "name": "Terraço na montanha", "size": [30, 20], "ground": "grama", "season": "inverno", "weather": "limpo", "time": 13.0, "live": "nuvens",
		"desc": "Um platô no alto, pinheiros dobrados pelo vento, pedras e nuvens baixas passando lá embaixo."},
	{"id": "ilha_ceu", "name": "Ilha flutuante", "size": [20, 15], "ground": "grama", "season": "verao", "weather": "limpo", "time": 12.5, "live": "cachoeira",
		"desc": "Um pedaço de terra solto entre as nuvens, com raízes penduradas e uma cachoeira caindo no vazio."},
]


static func find(id: String) -> Dictionary:
	for s in LIST:
		if s["id"] == id:
			return s
	return {}


## Cenário com estação e tempo travados (todos menos o bairro).
static func fixed(id: String) -> bool:
	return id != BAIRRO and not find(id).is_empty()


## Luz própria do cenário (vazio = a de sempre): sun = cor do sol de dia, fog = cor da névoa
## de distância (no lugar do azul do céu), drop = graus a menos na altura do sol (sombras longas),
## shadow = tom das sombras (a luz ambiente puxa para ele: azulado deixa a tarde mais ensolarada).
static func light(id: String) -> Dictionary:
	return find(id).get("light", {}) if id != BAIRRO else {}


## Já dá para abrir (o entorno dele está pronto)?
static func ready(id: String) -> bool:
	return ScenarioScenery.has(id)


static func valid(id: String) -> bool:
	return id == BAIRRO or not find(id).is_empty()
