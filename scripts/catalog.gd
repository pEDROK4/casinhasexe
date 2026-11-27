class_name Catalog
extends RefCounted
## Catálogo de tudo que pode ser construído.
## Para adicionar um piso ou móvel novo, basta incluir uma linha aqui.

## Chão base: existe em toda célula, por baixo de tudo. Nunca é apagado, só trocado.
const DEFAULT_GROUND := "grama"
const GROUNDS := {
	"grama": {"name": "Grama", "color": "8bc272", "line": "7aaf62"},
	"terra": {"name": "Terra", "color": "a98467", "line": "93706a"},
	"areia": {"name": "Areia", "color": "e6d5a3", "line": "d2bf88"},
	"cimento": {"name": "Cimento", "color": "b9bcc2", "line": "a6a9b0"},
}

## Categorias mostradas nas sub-abas: [id, nome]
const FLOOR_CATEGORIES := [["interna", "Área interna"], ["externa", "Área externa"]]
const OBJECT_CATEGORIES := [
	["sala", "Sala"], ["cozinha", "Cozinha"], ["quarto", "Quarto"],
	["banheiro", "Banheiro"], ["externa", "Área externa"], ["piscina", "Piscina"],
]

## Pisos: ficam por cima do chão base e podem ser apagados.
const FLOORS := {
	"madeira": {"name": "Madeira", "color": "c89a63", "line": "b6874f", "cat": "interna"},
	"azulejo": {"name": "Azulejo", "color": "bfe0e8", "line": "9fc6d1", "cat": "interna"},
	"carpete": {"name": "Carpete", "color": "a58fc4", "line": "a58fc4", "cat": "interna"},
	"calcada": {"name": "Calçada", "color": "cfcac1", "line": "b3aea3", "cat": "externa"},
	"deck": {"name": "Deck", "color": "b88a56", "line": "9d7344", "cat": "externa"},
	"pedra": {"name": "Pedra", "color": "8e9399", "line": "767b81", "cat": "externa"},
	"cascalho": {"name": "Cascalho", "color": "d3c9b6", "line": "b9ad96", "cat": "externa"},
	## Piscina: vários tiles juntos formam uma só; a borda aparece sozinha no contorno.
	"piscina": {"name": "Piscina", "color": "4fb3e8", "line": "9bd6f4", "cat": "externa"},
}

const WALLS := {
	"wall": {"name": "Parede"},
	"door": {"name": "Porta"},
	"window": {"name": "Janela"},
	"door_linked": {"name": "Porta conexa"},
	"window_linked": {"name": "Janela conexa"},
	"half_wall": {"name": "Meia parede"},
	"fence": {"name": "Cerca"},
	"gate": {"name": "Portão"},
}

## size = tamanho em células (largura, altura) com rotação 0.
## mount = em que "camada" o móvel fica: "floor" (padrão, no chão), "wall" (preso na parede,
##   na altura "y") ou "surface" (em cima de um móvel que tenha "top" = altura do tampo).
##   Cada camada só colide com ela mesma: um armário de parede pode ficar em cima da pia.
## on = (opcional, itens "surface") só pode ficar em cima destes móveis.
## size_q = tamanho em 1/4 de tile (para itens pequenos); senão "size" em tiles.
## place = onde pode ficar: "land" (padrão, fora da água), "water" (só dentro da piscina)
## ou "edge" (na beira: encostando na água e na borda).
## cats = em quais sub-abas o móvel aparece. h = altura (em tiles) na visão 3D.
const OBJECTS := {
	"sofa": {"name": "Sofá", "tag": "SOFA", "size": Vector2i(2, 1), "color": "7a8fc4", "h": 0.8, "cats": ["sala"]},
	"cama": {"name": "Cama", "tag": "CAMA", "size": Vector2i(1, 2), "color": "d98ca3", "h": 0.5, "cats": ["quarto"]},
	"mesa": {"name": "Mesa", "tag": "MESA", "size": Vector2i(2, 2), "color": "a8794a", "h": 0.75, "top": 0.76, "cats": ["sala", "cozinha"]},
	"planta": {"name": "Planta", "tag": "PLT", "size": Vector2i(1, 1), "color": "4f9a58", "h": 1.0, "cats": ["sala", "externa"]},
	"vaso": {"name": "Vaso", "tag": "WC", "size": Vector2i(1, 1), "color": "8fa6b3", "h": 0.45, "cats": ["banheiro"]},
	"banheira": {"name": "Banheira", "tag": "BAN", "size": Vector2i(2, 1), "color": "6fb7d6", "h": 0.55, "cats": ["banheiro"]},
	"tv": {"name": "TV", "tag": "TV", "size": Vector2i(1, 1), "color": "3d4452", "h": 0.7, "cats": ["sala", "quarto"]},
	"fogao": {"name": "Fogão", "tag": "FOG", "size": Vector2i(1, 1), "color": "b0b4bb", "h": 0.9, "cats": ["cozinha"]},
	"geladeira": {"name": "Geladeira", "tag": "GEL", "size": Vector2i(1, 1), "color": "cfd6dd", "h": 1.8, "cats": ["cozinha"]},
	"estante": {"name": "Estante", "tag": "EST", "size": Vector2i(2, 1), "color": "8a6a46", "h": 1.7, "cats": ["sala", "quarto"]},
	"carro": {"name": "Carro", "tag": "CARRO", "size": Vector2i(2, 3), "color": "d65c4f", "h": 1.3, "cats": ["externa"]},
	"poltrona": {"name": "Poltrona", "tag": "POLT", "size": Vector2i(1, 1), "color": "c4806a", "h": 0.9, "cats": ["sala", "quarto"]},
	"sofa3": {"name": "Sofá 3 lugares", "tag": "SOF3", "size": Vector2i(3, 1), "color": "6f9a8a", "h": 0.9, "cats": ["sala"]},
	"mesa_centro": {"name": "Mesa de centro", "tag": "MC", "size": Vector2i(2, 1), "color": "a8794a", "h": 0.4, "top": 0.41, "cats": ["sala"]},
	"rack": {"name": "Rack de TV", "tag": "RACK", "size": Vector2i(2, 1), "color": "7a5a3a", "h": 0.6, "top": 0.64, "cats": ["sala", "quarto"]},
	"luminaria": {"name": "Luminária", "tag": "LUM", "size": Vector2i(1, 1), "color": "f4e3b1", "h": 1.7, "cats": ["sala", "quarto"]},
	"piano": {"name": "Piano", "tag": "PIANO", "size": Vector2i(2, 1), "color": "2a2a30", "h": 1.1, "cats": ["sala"]},
	"lareira": {"name": "Lareira", "tag": "LAR", "size": Vector2i(2, 1), "color": "9a9a9a", "h": 1.2, "cats": ["sala"]},
	"cadeira": {"name": "Cadeira", "tag": "CAD", "size": Vector2i(1, 1), "color": "b8864b", "h": 0.9, "cats": ["sala", "cozinha", "quarto"]},
	"pia": {"name": "Pia de cozinha", "tag": "PIA", "size": Vector2i(2, 1), "color": "d9d4c7", "h": 1.0, "top": 0.845, "cats": ["cozinha"]},
	"balcao": {"name": "Balcão", "tag": "BAL", "size": Vector2i(1, 1), "color": "d9d4c7", "h": 0.85, "top": 0.845, "cats": ["cozinha"]},
	"armario": {"name": "Armário alto", "tag": "ARM", "size": Vector2i(1, 1), "color": "c9b48a", "h": 1.8, "cats": ["cozinha"]},
	"ilha": {"name": "Ilha de cozinha", "tag": "ILHA", "size": Vector2i(3, 1), "color": "d9d4c7", "h": 0.9, "top": 0.88, "cats": ["cozinha"]},
	"cama_casal": {"name": "Cama de casal", "tag": "CASAL", "size": Vector2i(2, 2), "color": "8fa8d9", "h": 0.9, "cats": ["quarto"]},
	"guarda_roupa": {"name": "Guarda-roupa", "tag": "GR", "size": Vector2i(2, 1), "color": "a77b4d", "h": 1.9, "cats": ["quarto"]},
	"criado": {"name": "Criado-mudo", "tag": "CRI", "size": Vector2i(1, 1), "color": "a77b4d", "h": 0.5, "top": 0.5, "cats": ["quarto"]},
	"comoda": {"name": "Cômoda", "tag": "COM", "size": Vector2i(2, 1), "color": "b58a5a", "h": 0.8, "top": 0.845, "cats": ["quarto"]},
	"escrivaninha": {"name": "Escrivaninha", "tag": "ESC", "size": Vector2i(2, 1), "color": "c9a574", "h": 0.95, "top": 0.75, "cats": ["quarto"]},
	"pia_banheiro": {"name": "Pia de banheiro", "tag": "PIAB", "size": Vector2i(1, 1), "color": "f2f4f6", "h": 1.0, "cats": ["banheiro"]},
	"box": {"name": "Box de chuveiro", "tag": "BOX", "size": Vector2i(1, 1), "color": "cfe6ee", "h": 1.8, "cats": ["banheiro"]},
	"lavadora": {"name": "Máquina de lavar", "tag": "LAV", "size": Vector2i(1, 1), "color": "f2f4f6", "h": 0.9, "top": 0.9, "cats": ["banheiro", "cozinha"]},
	"arvore": {"name": "Árvore", "tag": "ARV", "size": Vector2i(2, 2), "color": "4f9a58", "h": 2.9, "cats": ["externa"]},
	"arbusto": {"name": "Arbusto", "tag": "ARB", "size": Vector2i(1, 1), "color": "5aa860", "h": 0.9, "cats": ["externa"]},
	"churrasqueira": {"name": "Churrasqueira", "tag": "CHUR", "size": Vector2i(1, 1), "color": "a85a45", "h": 1.7, "cats": ["externa"]},
	"espreguicadeira": {"name": "Espreguiçadeira", "tag": "ESPR", "size": Vector2i(1, 2), "color": "f3e0b0", "h": 0.5, "cats": ["externa"]},
	"mesa_piquenique": {"name": "Mesa de piquenique", "tag": "PIQ", "size": Vector2i(2, 2), "color": "b88a56", "h": 0.8, "top": 0.78, "cats": ["externa"]},
	"caixa_correio": {"name": "Caixa de correio", "tag": "CORR", "size": Vector2i(1, 1), "color": "c0392b", "h": 1.3, "cats": ["externa"]},
	"poste": {"name": "Poste de luz", "tag": "POSTE", "size": Vector2i(1, 1), "color": "fff0a0", "h": 2.7, "cats": ["externa"]},
	"casinha_cachorro": {"name": "Casinha de cachorro", "tag": "DOG", "size": Vector2i(1, 1), "color": "c0834f", "h": 0.8, "cats": ["externa"]},
	"escada_piscina": {"name": "Escada de piscina", "tag": "ESCP", "size": Vector2i(1, 1), "color": "c7ccd2", "h": 0.9, "cats": ["piscina"], "place": "edge"},
	"boia_anel": {"name": "Boia de anel", "tag": "BOIA", "size": Vector2i(1, 1), "color": "e74c3c", "h": 0.2, "cats": ["piscina"], "place": "water"},
	"boia_colchao": {"name": "Colchão inflável", "tag": "COLC", "size": Vector2i(1, 2), "color": "f1c40f", "h": 0.25, "cats": ["piscina"], "place": "water"},
	"boia_flamingo": {"name": "Boia de flamingo", "tag": "FLAM", "size": Vector2i(1, 1), "color": "f48fb1", "h": 0.9, "cats": ["piscina"], "place": "water"},
	# --- em cima de móveis (mount "surface") ---
	"vaso_pequeno": {"name": "Vasinho de planta", "tag": "VASI", "size_q": Vector2i(2, 2), "color": "4f9a58", "mount": "surface", "cats": ["sala", "quarto", "cozinha"]},
	"livros": {"name": "Livros", "tag": "LIV", "size_q": Vector2i(2, 1), "color": "b94a48", "mount": "surface", "cats": ["sala", "quarto"]},
	"tv_mesa": {"name": "TV de mesa", "tag": "TVM", "size_q": Vector2i(4, 2), "color": "20242c", "mount": "surface", "cats": ["sala", "quarto"]},
	"abajur": {"name": "Abajur", "tag": "ABA", "size_q": Vector2i(2, 2), "color": "f4e3b1", "mount": "surface", "cats": ["quarto", "sala"]},
	"fruteira": {"name": "Fruteira", "tag": "FRU", "size_q": Vector2i(2, 2), "color": "a8794a", "mount": "surface", "cats": ["cozinha"]},
	"notebook": {"name": "Notebook", "tag": "NOTE", "size_q": Vector2i(2, 2), "color": "9aa3ad", "mount": "surface", "cats": ["quarto"]},
	"cooktop": {"name": "Cooktop", "tag": "COOK", "size_q": Vector2i(3, 2), "color": "1c1c1e", "mount": "surface", "on": ["balcao", "pia", "ilha"], "cats": ["cozinha"]},
	"micro_ondas": {"name": "Micro-ondas", "tag": "MICR", "size_q": Vector2i(3, 2), "color": "eef1f4", "mount": "surface", "cats": ["cozinha"]},
	# --- presos na parede (mount "wall"; y = altura da base, em tiles) ---
	"arandela": {"name": "Arandela", "tag": "ARAN", "size_q": Vector2i(2, 1), "color": "f4e3b1", "mount": "wall", "y": 1.05, "cats": ["sala", "quarto", "banheiro"]},
	"armario_parede": {"name": "Armário de parede", "tag": "ARMP", "size_q": Vector2i(4, 2), "color": "d9d4c7", "mount": "wall", "y": 1.0, "cats": ["cozinha"]},
	"tv_parede": {"name": "TV de parede", "tag": "TVP", "size_q": Vector2i(6, 1), "color": "20242c", "mount": "wall", "y": 0.75, "cats": ["sala", "quarto"]},
	"quadro": {"name": "Quadro", "tag": "QUAD", "size_q": Vector2i(4, 1), "color": "6fa8dc", "mount": "wall", "y": 0.85, "cats": ["sala", "quarto"]},
	"prateleira": {"name": "Prateleira", "tag": "PRAT", "size_q": Vector2i(4, 1), "color": "a77b4d", "mount": "wall", "y": 0.9, "cats": ["sala", "quarto", "cozinha"]},
	"espelho": {"name": "Espelho", "tag": "ESP", "size_q": Vector2i(2, 1), "color": "c7ccd2", "mount": "wall", "y": 0.55, "cats": ["banheiro", "quarto"]},
	"relogio": {"name": "Relógio de parede", "tag": "REL", "size_q": Vector2i(2, 1), "color": "8a5a2b", "mount": "wall", "y": 1.15, "cats": ["sala", "cozinha"]},
}


## Tamanho do móvel em tiles (pode ser fracionado nos itens pequenos).
static func size_tiles(type: String) -> Vector2:
	var d: Dictionary = OBJECTS[type]
	if d.has("size_q"):
		return Vector2(d["size_q"]) / float(BuildData.SUB)
	return Vector2(d["size"])


## Camada do móvel: "floor", "wall" ou "surface".
static func mount(type: String) -> String:
	return OBJECTS[type].get("mount", "floor")
