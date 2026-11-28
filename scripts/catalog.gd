class_name Catalog
extends RefCounted
## Catálogo de tudo que pode ser construído.
## Para adicionar um piso ou móvel novo, basta incluir uma linha aqui.

## Chão base: existe em toda célula, por baixo de tudo. Nunca é apagado, só trocado.
const DEFAULT_GROUND := "grama"

## Chão e pisos vêm em FAMÍLIAS: cada família é 1 botão e as variações aparecem como
## amostras de cor. A variação 0 usa o id da família (os saves antigos continuam iguais);
## as outras viram "familia:N". pattern = desenho no 2D. Variação: [nome, cor, cor do desenho].
const GROUND_FAMILIES := [
	{"id": "grama", "name": "Grama", "pattern": "grass", "variants": [
		["Verde", "8bc272", "7aaf62"], ["Escura", "6fa55a", "5e914c"], ["Seca", "b5b56a", "a0a05a"], ["Pisada", "9cb86e", "8aa45f"]]},
	{"id": "terra", "name": "Terra", "pattern": "soil", "variants": [
		["Marrom", "a98467", "93706a"], ["Vermelha", "a0553a", "8a4630"], ["Escura", "6e5440", "5a4434"]]},
	{"id": "areia", "name": "Areia", "pattern": "sand", "variants": [
		["Clara", "e6d5a3", "d2bf88"], ["Dourada", "d9b56c", "c29e58"], ["Branca", "f0e8d4", "dcd2bb"]]},
	{"id": "cimento", "name": "Cimento", "pattern": "dots", "variants": [
		["Cinza", "b9bcc2", "a6a9b0"], ["Queimado", "8f9399", "7c8086"], ["Claro", "d4d6da", "c1c4c9"]]},
	{"id": "brita", "name": "Brita", "pattern": "gravel", "variants": [
		["Cinza", "9aa0a6", "7f858b"], ["Bege", "c9b99b", "ad9d80"]]},
]

## Categorias mostradas nas sub-abas: [id, nome]
const FLOOR_CATEGORIES := [["interna", "Área interna"], ["externa", "Área externa"]]
const OBJECT_CATEGORIES := [
	["sala", "Sala"], ["cozinha", "Cozinha"], ["quarto", "Quarto"],
	["banheiro", "Banheiro"], ["externa", "Área externa"], ["piscina", "Piscina"],
	["lazer", "Lazer"], ["jardim", "Jardim"], ["pets", "Pets"],
]

## Pisos: ficam por cima do chão base e podem ser apagados (mesmo esquema de famílias).
const FLOOR_FAMILIES := [
	{"id": "madeira", "name": "Madeira", "cat": "interna", "pattern": "planks", "variants": [
		["Clara", "c89a63", "b6874f"], ["Mel", "d4a373", "bd8a59"], ["Nogueira", "8a5a3a", "74482c"],
		["Escura", "5c3b26", "4a2e1c"], ["Acinzentada", "a89f94", "958b80"], ["Ipê", "9a5b3c", "834a2f"]]},
	{"id": "taco", "name": "Taco", "cat": "interna", "pattern": "parquet", "variants": [
		["Clássico", "b07a4a", "94643a"], ["Escuro", "6e4429", "5a361f"], ["Claro", "d8b48a", "c19c72"]]},
	{"id": "porcelanato", "name": "Porcelanato", "cat": "interna", "pattern": "bigtile", "variants": [
		["Branco", "e9e7e2", "cfccc5"], ["Areia", "d8cbb5", "c2b49c"], ["Cinza", "a8acb0", "92969b"],
		["Grafite", "55595f", "45494e"], ["Preto", "2e3035", "222428"]]},
	{"id": "marmore", "name": "Mármore", "cat": "interna", "pattern": "marble", "variants": [
		["Carrara", "f0efeb", "bdbdbd"], ["Travertino", "e2d3b8", "c2ad8b"], ["Nero", "2b2b2e", "8a8a8d"], ["Verde", "2f5d4c", "7fa898"]]},
	{"id": "azulejo", "name": "Azulejo", "cat": "interna", "pattern": "grid", "variants": [
		["Azul claro", "bfe0e8", "9fc6d1"], ["Branco", "f2f2f0", "d6d6d2"], ["Verde-água", "b8e2d2", "97c9b6"],
		["Rosa", "f2d0d6", "dcb3bb"], ["Amarelo", "f3e3a8", "dccb88"]]},
	{"id": "ladrilho", "name": "Ladrilho hidráulico", "cat": "interna", "pattern": "hydraulic", "variants": [
		["Azul", "eef0e6", "4f7ea8"], ["Verde", "eef0e6", "3d7a5c"], ["Vermelho", "f2e8dc", "a8473a"], ["Preto e branco", "f0f0ec", "2b2b2e"]]},
	{"id": "pastilha", "name": "Pastilha", "cat": "interna", "pattern": "mosaic", "variants": [
		["Azul", "5ec8f0", "3aa6cf"], ["Verde", "7cc6a4", "5aa886"], ["Preta", "3a3d44", "2b2d33"], ["Branca", "eef1f4", "cfd5db"]]},
	{"id": "ceramica", "name": "Cerâmica rústica", "cat": "interna", "pattern": "grid", "variants": [
		["Terracota", "b5654a", "9a5240"], ["Cotto", "c27a4f", "a8653f"], ["Bege", "d8b48a", "c19c72"]]},
	{"id": "carpete", "name": "Carpete", "cat": "interna", "pattern": "", "variants": [
		["Lilás", "a58fc4", "a58fc4"], ["Bege", "d8c8ad", "d8c8ad"], ["Cinza", "9aa0a8", "9aa0a8"],
		["Vinho", "7a2e3a", "7a2e3a"], ["Azul-marinho", "2e3f63", "2e3f63"], ["Verde", "5f7f5a", "5f7f5a"]]},
	{"id": "calcada", "name": "Calçada", "cat": "externa", "pattern": "grid", "variants": [
		["Cinza", "cfcac1", "b3aea3"], ["Bege", "d9c7a5", "bfae8e"], ["Vermelha", "b5654a", "9a5240"]]},
	{"id": "portuguesa", "name": "Pedra portuguesa", "cat": "externa", "pattern": "waves", "variants": [
		["Preto e branco", "f0efe9", "2b2b2e"], ["Vermelho e branco", "f0efe9", "a8473a"]]},
	{"id": "deck", "name": "Deck", "cat": "externa", "pattern": "planks", "variants": [
		["Natural", "b88a56", "9d7344"], ["Escuro", "7a5230", "62421f"], ["Cinza", "9a948b", "837e75"]]},
	{"id": "pedra", "name": "Pedra", "cat": "externa", "pattern": "stones", "variants": [
		["Cinza", "8e9399", "767b81"], ["Ardósia", "4f5560", "3f444d"], ["Arenito", "c9a27a", "b08c66"]]},
	{"id": "cascalho", "name": "Cascalho", "cat": "externa", "pattern": "dots", "variants": [
		["Bege", "d3c9b6", "b9ad96"], ["Cinza", "a9adb2", "8e9297"], ["Branco", "ebe8e1", "cfcac0"]]},
	## Piscina: vários tiles juntos formam uma só; a borda aparece sozinha no contorno.
	{"id": "piscina", "name": "Piscina", "cat": "externa", "pattern": "water", "variants": [
		["Azul", "4fb3e8", "9bd6f4"]]},
]

## Tabelas id -> definição (geradas a partir das famílias).
static var GROUNDS := _expand(GROUND_FAMILIES)
static var FLOORS := _expand(FLOOR_FAMILIES)


static func _expand(families: Array) -> Dictionary:
	var out := {}
	for f in families:
		for i in f["variants"].size():
			var v: Array = f["variants"][i]
			var id: String = f["id"] if i == 0 else "%s:%d" % [f["id"], i]
			out[id] = {"name": f["name"], "variant_name": v[0], "color": v[1], "line": v[2],
				"cat": f.get("cat", ""), "pattern": f["pattern"], "family": f["id"], "variant": i}
	return out


## Id do piso/chão de uma família numa variação.
static func surface_id(family: String, variant: int) -> String:
	return family if variant <= 0 else "%s:%d" % [family, variant]


## Variações de uma família de piso ("floor") ou chão ("ground"): [[nome, cor, ""], ...].
static func surface_variants(kind: String, family: String) -> Array:
	for f in (FLOOR_FAMILIES if kind == "floor" else GROUND_FAMILIES):
		if f["id"] == family:
			return f["variants"].map(func(v): return [v[0], v[1], ""])
	return []

const WALLS := {
	"wall": {"name": "Parede"},
	"door": {"name": "Porta"},
	"window": {"name": "Janela"},
	"door_linked": {"name": "Porta conexa"},
	"window_linked": {"name": "Janela conexa"},
	"half_wall": {"name": "Meia parede"},
	"high_wall": {"name": "Muro alto"},
	"fence": {"name": "Cerca"},
	"gate": {"name": "Portão"},
}

## Paletas de variação dos móveis: [nome, cor principal, cor de detalhe ("" = a do modelo)].
## A variação 0 de cada móvel é sempre a cor original do catálogo ("Padrão").
const V_TECIDO := [
	["Cinza", "8d939b", ""], ["Verde-musgo", "6f8f5a", ""], ["Mostarda", "c9a03b", ""], ["Terracota", "b8644a", ""],
	["Bege", "d8c8ad", ""], ["Rosa", "d99aa8", ""], ["Preto", "3a3d44", ""], ["Vinho", "7a2e3a", ""],
	["Azul-petróleo", "2f6f7a", ""], ["Azul", "7a8fc4", ""]]
const V_MADEIRA := [
	["Nogueira", "6b4a2b", ""], ["Clara", "d8b48a", ""], ["Branca", "f2efe8", ""], ["Preta", "2b2b2e", ""],
	["Cinza", "8d939b", ""], ["Ipê", "9a5b3c", ""], ["Verde-sálvia", "9fb59a", ""], ["Azul", "5f7fa6", ""], ["Carvalho", "a8794a", ""]]
const V_CAMA := [
	["Azul", "7aa0d9", "8a6a46"], ["Verde", "8fbf8a", "c9a574"], ["Branca", "eeeeee", "5c3b26"], ["Cinza", "9aa0a8", "2b2b2e"],
	["Amarela", "f1d27a", "8a6a46"], ["Lilás", "b39ad9", "d8c8ad"], ["Vermelha", "c0392b", "2b2b2e"]]
const V_ESTANTE := [
	["Nogueira", "5c3b26", "5c3b26"], ["Clara", "c9a574", "c9a574"], ["Branca", "efece6", "efece6"],
	["Preta", "2b2b2e", "2b2b2e"], ["Azul", "4f6f99", "4f6f99"], ["Verde", "6f8f7a", "6f8f7a"]]
const V_BANCADA := [
	["Madeira e branco", "a8794a", "f2efe8"], ["Preta e mármore", "2b2b2e", "eeeeec"], ["Verde e madeira", "7f9a7a", "c9a574"],
	["Azul e branco", "5f7fa6", "f2efe8"], ["Cinza e preto", "9aa0a8", "2b2b2e"], ["Branca e madeira", "f2efe8", "a8794a"]]
const V_ELETRO := [
	["Branca", "f4f6f8", ""], ["Preta", "2b2b2e", ""], ["Vermelha retrô", "c0392b", ""], ["Azul retrô", "7fb8c8", ""],
	["Creme", "f1e4c4", ""], ["Inox", "cfd6dd", ""]]
const V_CUPULA := [
	["Branca", "f4f6f8", ""], ["Preta", "2b2b2e", ""], ["Laranja", "e67e22", ""], ["Verde", "7cb342", ""], ["Azul", "5f7fa6", ""]]
const V_TAPETE := [
	["Azul", "4f7ea8", ""], ["Verde", "7f9a7a", ""], ["Bege", "d8c8ad", ""], ["Marinho", "2e3f63", ""],
	["Mostarda", "c98b3b", ""], ["Roxo", "8e44ad", ""], ["Cinza", "8d939b", ""]]

## size = tamanho em células (largura, altura) com rotação 0.
## mount = em que "camada" o móvel fica: "floor" (padrão, no chão), "rug" (tapete: por baixo
##   dos móveis, que podem ficar em cima), "wall" (preso na parede,
##   na altura "y") ou "surface" (em cima de um móvel que tenha "top" = altura do tampo).
##   Cada camada só colide com ela mesma: um armário de parede pode ficar em cima da pia.
## on = (opcional, itens "surface") só pode ficar em cima destes móveis.
## variants = paleta de variações de cor (ver V_* acima).
## size_q = tamanho em 1/4 de tile (para itens pequenos); senão "size" em tiles.
## place = onde pode ficar: "land" (padrão, fora da água), "water" (só dentro da piscina)
## ou "edge" (na beira: encostando na água e na borda).
## cats = em quais sub-abas o móvel aparece. h = altura (em tiles) na visão 3D.
const OBJECTS := {
	"sofa": {"name": "Sofá", "tag": "SOFA", "size": Vector2i(2, 1), "color": "7a8fc4", "h": 0.8, "variants": V_TECIDO, "cats": ["sala"]},
	"cama": {"name": "Cama", "tag": "CAMA", "size": Vector2i(1, 2), "color": "d98ca3", "h": 0.5, "variants": V_CAMA, "cats": ["quarto"]},
	"mesa": {"name": "Mesa", "tag": "MESA", "size": Vector2i(2, 2), "color": "a8794a", "h": 0.75, "top": 0.76, "variants": V_MADEIRA, "cats": ["sala", "cozinha"]},
	"planta": {"name": "Planta", "tag": "PLT", "size": Vector2i(1, 1), "color": "4f9a58", "h": 1.0, "cats": ["sala", "externa", "jardim"]},
	"vaso": {"name": "Vaso", "tag": "WC", "size": Vector2i(1, 1), "color": "8fa6b3", "h": 0.45, "cats": ["banheiro"]},
	"banheira": {"name": "Banheira", "tag": "BAN", "size": Vector2i(2, 1), "color": "6fb7d6", "h": 0.55, "cats": ["banheiro"]},
	"tv": {"name": "TV", "tag": "TV", "size": Vector2i(1, 1), "color": "3d4452", "h": 0.7, "cats": ["sala", "quarto"]},
	"fogao": {"name": "Fogão", "tag": "FOG", "size": Vector2i(1, 1), "color": "b0b4bb", "h": 0.9, "variants": V_ELETRO, "cats": ["cozinha"]},
	"geladeira": {"name": "Geladeira", "tag": "GEL", "size": Vector2i(1, 1), "color": "cfd6dd", "h": 1.8, "variants": V_ELETRO, "cats": ["cozinha"]},
	"estante": {"name": "Estante", "tag": "EST", "size": Vector2i(2, 1), "color": "8a6a46", "h": 1.7, "variants": V_ESTANTE, "cats": ["sala", "quarto"]},
	"carro": {"name": "Carro", "tag": "CARRO", "size": Vector2i(2, 3), "color": "d65c4f", "h": 1.3, "cats": ["externa"]},
	"poltrona": {"name": "Poltrona", "tag": "POLT", "size": Vector2i(1, 1), "color": "c4806a", "h": 0.9, "variants": V_TECIDO, "cats": ["sala", "quarto"]},
	"sofa3": {"name": "Sofá 3 lugares", "tag": "SOF3", "size": Vector2i(3, 1), "color": "6f9a8a", "h": 0.9, "variants": V_TECIDO, "cats": ["sala"]},
	"mesa_centro": {"name": "Mesa de centro", "tag": "MC", "size": Vector2i(2, 1), "color": "a8794a", "h": 0.4, "top": 0.41, "variants": V_MADEIRA, "cats": ["sala"]},
	"rack": {"name": "Rack de TV", "tag": "RACK", "size": Vector2i(2, 1), "color": "7a5a3a", "h": 0.6, "top": 0.64, "variants": V_MADEIRA, "cats": ["sala", "quarto"]},
	"luminaria": {"name": "Luminária", "tag": "LUM", "size": Vector2i(1, 1), "color": "f4e3b1", "h": 1.7, "variants": V_CUPULA, "cats": ["sala", "quarto"], "light": {"part": 2, "range": 5.0, "energy": 1.1}},
	"piano": {"name": "Piano", "tag": "PIANO", "size": Vector2i(2, 1), "color": "2a2a30", "h": 1.1, "cats": ["sala"]},
	"lareira": {"name": "Lareira", "tag": "LAR", "size": Vector2i(2, 1), "color": "9a9a9a", "h": 1.2, "cats": ["sala"], "light": {"part": 2, "range": 4.5, "energy": 1.0, "color": "ff9a4a"}},
	"cadeira": {"name": "Cadeira", "tag": "CAD", "size": Vector2i(1, 1), "color": "b8864b", "h": 0.9, "variants": V_MADEIRA, "cats": ["sala", "cozinha", "quarto"]},
	"pia": {"name": "Pia de cozinha", "tag": "PIA", "size": Vector2i(2, 1), "color": "d9d4c7", "h": 1.0, "top": 0.845, "variants": V_BANCADA, "cats": ["cozinha"]},
	"balcao": {"name": "Balcão", "tag": "BAL", "size": Vector2i(1, 1), "color": "d9d4c7", "h": 0.85, "top": 0.845, "variants": V_BANCADA, "cats": ["cozinha"]},
	"armario": {"name": "Armário alto", "tag": "ARM", "size": Vector2i(1, 1), "color": "c9b48a", "h": 1.8, "variants": V_MADEIRA, "cats": ["cozinha"]},
	"ilha": {"name": "Ilha de cozinha", "tag": "ILHA", "size": Vector2i(3, 1), "color": "d9d4c7", "h": 0.9, "top": 0.88, "variants": V_BANCADA, "cats": ["cozinha"]},
	"cama_casal": {"name": "Cama de casal", "tag": "CASAL", "size": Vector2i(2, 2), "color": "8fa8d9", "h": 0.9, "variants": V_CAMA, "cats": ["quarto"]},
	"guarda_roupa": {"name": "Guarda-roupa", "tag": "GR", "size": Vector2i(2, 1), "color": "a77b4d", "h": 1.9, "variants": V_MADEIRA, "cats": ["quarto"]},
	"criado": {"name": "Criado-mudo", "tag": "CRI", "size": Vector2i(1, 1), "color": "a77b4d", "h": 0.5, "top": 0.5, "variants": V_MADEIRA, "cats": ["quarto"]},
	"comoda": {"name": "Cômoda", "tag": "COM", "size": Vector2i(2, 1), "color": "b58a5a", "h": 0.8, "top": 0.845, "variants": V_MADEIRA, "cats": ["quarto"]},
	"escrivaninha": {"name": "Escrivaninha", "tag": "ESC", "size": Vector2i(2, 1), "color": "c9a574", "h": 0.95, "top": 0.75, "variants": V_MADEIRA, "cats": ["quarto"]},
	"pia_banheiro": {"name": "Pia de banheiro", "tag": "PIAB", "size": Vector2i(1, 1), "color": "f2f4f6", "h": 1.0, "cats": ["banheiro"]},
	"box": {"name": "Box de chuveiro", "tag": "BOX", "size": Vector2i(1, 1), "color": "cfe6ee", "h": 1.8, "cats": ["banheiro"]},
	"lavadora": {"name": "Máquina de lavar", "tag": "LAV", "size": Vector2i(1, 1), "color": "f2f4f6", "h": 0.9, "top": 0.9, "variants": V_ELETRO, "cats": ["banheiro", "cozinha"]},
	"arvore": {"name": "Árvore", "tag": "ARV", "size": Vector2i(2, 2), "color": "4f9a58", "h": 2.9, "cats": ["externa", "jardim"]},
	"arbusto": {"name": "Arbusto", "tag": "ARB", "size": Vector2i(1, 1), "color": "5aa860", "h": 0.9, "cats": ["externa", "jardim"]},
	"churrasqueira": {"name": "Churrasqueira", "tag": "CHUR", "size": Vector2i(1, 1), "color": "a85a45", "h": 1.7, "cats": ["externa"]},
	"espreguicadeira": {"name": "Espreguiçadeira", "tag": "ESPR", "size": Vector2i(1, 2), "color": "f3e0b0", "h": 0.5, "cats": ["externa"]},
	"mesa_piquenique": {"name": "Mesa de piquenique", "tag": "PIQ", "size": Vector2i(2, 2), "color": "b88a56", "h": 0.8, "top": 0.78, "cats": ["externa"]},
	"caixa_correio": {"name": "Caixa de correio", "tag": "CORR", "size": Vector2i(1, 1), "color": "c0392b", "h": 1.3, "cats": ["externa"]},
	"poste": {"name": "Poste de luz", "tag": "POSTE", "size": Vector2i(1, 1), "color": "fff0a0", "h": 2.7, "cats": ["externa"], "light": {"part": 2, "range": 7.0, "energy": 1.4, "color": "ffe2a8"}},
	"casinha_cachorro": {"name": "Casinha de cachorro", "tag": "DOG", "size": Vector2i(1, 1), "color": "c0834f", "h": 0.8, "cats": ["externa", "pets"]},
	"escada_piscina": {"name": "Escada de piscina", "tag": "ESCP", "size": Vector2i(1, 1), "color": "c7ccd2", "h": 0.9, "cats": ["piscina"], "place": "edge"},
	"boia_anel": {"name": "Boia de anel", "tag": "BOIA", "size": Vector2i(1, 1), "color": "e74c3c", "h": 0.2, "cats": ["piscina"], "place": "water"},
	"boia_colchao": {"name": "Colchão inflável", "tag": "COLC", "size": Vector2i(1, 2), "color": "f1c40f", "h": 0.25, "cats": ["piscina"], "place": "water"},
	"boia_flamingo": {"name": "Boia de flamingo", "tag": "FLAM", "size": Vector2i(1, 1), "color": "f48fb1", "h": 0.9, "cats": ["piscina"], "place": "water"},
	# --- em cima de móveis (mount "surface") ---
	"vaso_pequeno": {"name": "Vasinho de planta", "tag": "VASI", "size_q": Vector2i(2, 2), "color": "4f9a58", "mount": "surface", "cats": ["sala", "quarto", "cozinha"]},
	"livros": {"name": "Livros", "tag": "LIV", "size_q": Vector2i(2, 1), "color": "b94a48", "mount": "surface", "cats": ["sala", "quarto"]},
	"tv_mesa": {"name": "TV de mesa", "tag": "TVM", "size_q": Vector2i(4, 2), "color": "20242c", "mount": "surface", "cats": ["sala", "quarto"]},
	"abajur": {"name": "Abajur", "tag": "ABA", "size_q": Vector2i(2, 2), "color": "f4e3b1", "mount": "surface", "variants": V_CUPULA, "cats": ["quarto", "sala"], "light": {"part": 2, "range": 3.5, "energy": 0.8}},
	"fruteira": {"name": "Fruteira", "tag": "FRU", "size_q": Vector2i(2, 2), "color": "a8794a", "mount": "surface", "cats": ["cozinha"]},
	"notebook": {"name": "Notebook", "tag": "NOTE", "size_q": Vector2i(2, 2), "color": "9aa3ad", "mount": "surface", "cats": ["quarto"]},
	"cooktop": {"name": "Cooktop", "tag": "COOK", "size_q": Vector2i(3, 2), "color": "1c1c1e", "mount": "surface", "on": ["balcao", "pia", "ilha"], "cats": ["cozinha"]},
	"micro_ondas": {"name": "Micro-ondas", "tag": "MICR", "size_q": Vector2i(3, 2), "color": "eef1f4", "mount": "surface", "variants": V_ELETRO, "cats": ["cozinha"]},
	# --- presos na parede (mount "wall"; y = altura da base, em tiles) ---
	"arandela": {"name": "Arandela", "tag": "ARAN", "size_q": Vector2i(2, 1), "color": "f4e3b1", "mount": "wall", "y": 1.05, "cats": ["sala", "quarto", "banheiro"], "light": {"part": 2, "range": 4.0, "energy": 0.8}},
	"armario_parede": {"name": "Armário de parede", "tag": "ARMP", "size_q": Vector2i(4, 2), "color": "d9d4c7", "mount": "wall", "y": 1.0, "cats": ["cozinha"]},
	"tv_parede": {"name": "TV de parede", "tag": "TVP", "size_q": Vector2i(6, 1), "color": "20242c", "mount": "wall", "y": 0.75, "cats": ["sala", "quarto"]},
	"quadro": {"name": "Quadro", "tag": "QUAD", "size_q": Vector2i(4, 1), "color": "6fa8dc", "mount": "wall", "y": 0.85, "cats": ["sala", "quarto"]},
	"prateleira": {"name": "Prateleira", "tag": "PRAT", "size_q": Vector2i(4, 1), "color": "a77b4d", "mount": "wall", "y": 0.9, "cats": ["sala", "quarto", "cozinha"]},
	"espelho": {"name": "Espelho", "tag": "ESP", "size_q": Vector2i(2, 1), "color": "c7ccd2", "mount": "wall", "y": 0.55, "cats": ["banheiro", "quarto"]},
	"relogio": {"name": "Relógio de parede", "tag": "REL", "size_q": Vector2i(2, 1), "color": "8a5a2b", "mount": "wall", "y": 1.15, "cats": ["sala", "cozinha"]},
	# --- itens novos ---
	"laranjeira": {"name": "Laranjeira", "tag": "LARA", "size": Vector2i(2, 2), "color": "3f8f3a", "cats": ["jardim"]},
	"macieira": {"name": "Macieira", "tag": "MACI", "size": Vector2i(2, 2), "color": "4f9a58", "cats": ["jardim"]},
	"mangueira": {"name": "Mangueira", "tag": "MANG", "size": Vector2i(2, 2), "color": "2f7d32", "cats": ["jardim"]},
	"limoeiro": {"name": "Limoeiro", "tag": "LIMO", "size": Vector2i(2, 2), "color": "3e8e41", "cats": ["jardim"]},
	"jabuticabeira": {"name": "Jabuticabeira", "tag": "JABU", "size": Vector2i(2, 2), "color": "2e6b2f", "cats": ["jardim"]},
	"bananeira": {"name": "Bananeira", "tag": "BANA", "size": Vector2i(2, 2), "color": "6aa84f", "cats": ["jardim"]},
	"coqueiro": {"name": "Coqueiro", "tag": "COCO", "size": Vector2i(2, 2), "color": "4f9a58", "cats": ["jardim", "externa"]},
	"morangueiro": {"name": "Pé de morango", "tag": "MORA", "size": Vector2i(1, 1), "color": "3f8f3a", "cats": ["jardim"]},
	"tomateiro": {"name": "Pé de tomate", "tag": "TOMA", "size": Vector2i(1, 1), "color": "3f8f3a", "cats": ["jardim"]},
	"abacaxizeiro": {"name": "Pé de abacaxi", "tag": "ABAC", "size": Vector2i(1, 1), "color": "5b8f3a", "cats": ["jardim"]},
	"pimenteira": {"name": "Pé de pimenta", "tag": "PIMEN", "size": Vector2i(1, 1), "color": "3f8f3a", "cats": ["jardim"]},
	"pe_maconha": {"name": "Pé de maconha", "tag": "MACO", "size": Vector2i(1, 1), "color": "3f8f3a", "cats": ["jardim"]},
	"estufa": {"name": "Estufa de cultivo", "tag": "ESTU", "size": Vector2i(1, 1), "color": "2b2b2b", "cats": ["jardim"]},
	"gol": {"name": "Gol", "tag": "GOL", "size": Vector2i(3, 1), "color": "f4f6f8", "cats": ["lazer", "externa"]},
	"bola_futebol": {"name": "Bola de futebol", "tag": "BOLA", "size_q": Vector2i(1, 1), "color": "f4f6f8", "cats": ["lazer", "externa"]},
	"cesta_basquete": {"name": "Cesta de basquete", "tag": "BASQ", "size": Vector2i(1, 1), "color": "e67e22", "cats": ["lazer", "externa"]},
	"rede_volei": {"name": "Rede de vôlei", "tag": "VOLEI", "size": Vector2i(6, 1), "color": "2b2b2b", "cats": ["lazer", "externa", "piscina"]},
	"pole_dance": {"name": "Barra de pole dance", "tag": "POLE", "size": Vector2i(1, 1), "color": "d6d9dd", "cats": ["lazer", "quarto"]},
	"videogame": {"name": "Videogame", "tag": "GAME", "size_q": Vector2i(2, 2), "color": "1c1c1e", "mount": "surface", "cats": ["sala", "quarto", "lazer"]},
	"hidromassagem": {"name": "Hidromassagem", "tag": "HIDRO", "size": Vector2i(2, 2), "color": "5ec8f0", "cats": ["lazer", "banheiro", "externa"]},
	"ofuro": {"name": "Ofurô", "tag": "OFURO", "size_q": Vector2i(6, 6), "color": "5ec8f0", "cats": ["lazer", "banheiro", "externa"]},
	"varal": {"name": "Varal com roupas", "tag": "VARAL", "size": Vector2i(3, 1), "color": "9aa3ad", "cats": ["externa"]},
	"cachoeira_piscina": {"name": "Cachoeira de piscina", "tag": "CACH", "size": Vector2i(1, 1), "color": "8e9399", "place": "edge", "cats": ["piscina"]},
	"churrasqueira_grande": {"name": "Churrasqueira grande", "tag": "CHUR2", "size": Vector2i(2, 1), "color": "a85a45", "top": 0.84, "cats": ["externa", "lazer"]},
	"som_torre": {"name": "Caixa de som torre", "tag": "SOM", "size_q": Vector2i(2, 2), "color": "1c1c1e", "cats": ["sala", "lazer"]},
	"whisky": {"name": "Garrafa de whisky", "tag": "WHIS", "size_q": Vector2i(1, 1), "color": "b5651d", "mount": "surface", "cats": ["sala", "cozinha", "lazer"]},
	"baseado": {"name": "Baseado", "tag": "BASE", "size_q": Vector2i(1, 1), "color": "f4f1ea", "mount": "surface", "cats": ["sala", "quarto", "lazer"]},
	"bong": {"name": "Bong", "tag": "BONG", "size_q": Vector2i(1, 1), "color": "9fd8e8", "mount": "surface", "cats": ["sala", "quarto", "lazer"]},
	"cachorro": {"name": "Cachorro", "tag": "DOG", "size_q": Vector2i(2, 4), "color": "a0703f", "cats": ["pets", "externa"]},
	"gato": {"name": "Gato", "tag": "GATO", "size_q": Vector2i(2, 3), "color": "e08a3c", "cats": ["pets", "sala"]},
	"pote_racao": {"name": "Pote de ração e água", "tag": "POTE", "size_q": Vector2i(2, 1), "color": "d32f2f", "cats": ["pets", "cozinha"]},
	"brinquedo_cachorro": {"name": "Ossinho de brinquedo", "tag": "OSSO", "size_q": Vector2i(2, 1), "color": "f3e0b0", "cats": ["pets"]},
	"tapete": {"name": "Tapete", "tag": "TAP", "size": Vector2i(3, 2), "color": "b0574a", "mount": "rug", "variants": V_TAPETE, "cats": ["sala", "quarto"]},
	"tapete_redondo": {"name": "Tapete pequeno", "tag": "TAP2", "size": Vector2i(2, 2), "color": "4f7ea8", "mount": "rug", "variants": V_TAPETE, "cats": ["sala", "quarto"]},
	"tapete_banheiro": {"name": "Tapete de banheiro", "tag": "TAPB", "size_q": Vector2i(4, 2), "color": "7fb8c8", "mount": "rug", "variants": V_TAPETE, "cats": ["banheiro"]},
	"puff": {"name": "Puff", "tag": "PUFF", "size_q": Vector2i(3, 3), "color": "c46a8a", "variants": V_TECIDO, "cats": ["sala", "quarto"]},
	"ventilador": {"name": "Ventilador de chão", "tag": "VENT", "size_q": Vector2i(2, 2), "color": "dfe3e8", "cats": ["sala", "quarto"]},
	"cama_redonda": {"name": "Cama redonda", "tag": "REDON", "size": Vector2i(2, 2), "color": "c0392b", "variants": V_CAMA, "cats": ["quarto"]},
	"mesa_jantar": {"name": "Mesa de jantar comprida", "tag": "JANT", "size_q": Vector2i(16, 6), "color": "8a5a3a", "top": 0.76, "variants": V_MADEIRA, "cats": ["sala", "cozinha"]},
	"sofa_l": {"name": "Sofá em L", "tag": "SOFAL", "size": Vector2i(3, 2), "color": "8d939b", "variants": V_TECIDO, "cats": ["sala"]},
	"poltrona_moderna": {"name": "Poltrona moderna", "tag": "POLM", "size": Vector2i(1, 1), "color": "c98b3b", "variants": V_TECIDO, "cats": ["sala", "quarto"]},
	"mesa_lateral": {"name": "Mesa lateral", "tag": "MLAT", "size_q": Vector2i(2, 2), "color": "f2efe8", "top": 0.52, "variants": V_MADEIRA, "cats": ["sala", "quarto"]},
	"aparador": {"name": "Aparador", "tag": "APAR", "size": Vector2i(2, 1), "color": "6b4a2b", "top": 0.775, "variants": V_MADEIRA, "cats": ["sala"]},
	"tv_parede_grande": {"name": "TV de parede grande", "tag": "TVG", "size_q": Vector2i(10, 1), "color": "20242c", "mount": "wall", "y": 0.6, "cats": ["sala", "quarto"]},
	"espelho_grande": {"name": "Espelho grande", "tag": "ESPG", "size_q": Vector2i(4, 1), "color": "c7ccd2", "mount": "wall", "y": 0.25, "cats": ["banheiro", "quarto"]},
	"gabinete_banheiro": {"name": "Gabinete com cuba", "tag": "GABI", "size": Vector2i(2, 1), "color": "8a6a46", "top": 0.84, "cats": ["banheiro"]},
	"toalheiro": {"name": "Toalheiro", "tag": "TOAL", "size_q": Vector2i(3, 1), "color": "7fb8c8", "mount": "wall", "y": 0.9, "cats": ["banheiro"]},
	"armario_espelho": {"name": "Armário com espelho", "tag": "ARME", "size_q": Vector2i(3, 1), "color": "f4f6f8", "mount": "wall", "y": 0.75, "cats": ["banheiro"]},
	"cesto_roupa": {"name": "Cesto de roupa", "tag": "CEST", "size_q": Vector2i(2, 2), "color": "c2a46b", "cats": ["banheiro", "quarto"]},
	"lixeira": {"name": "Lixeira", "tag": "LIXO", "size_q": Vector2i(1, 1), "color": "aab2ba", "cats": ["banheiro", "cozinha"]},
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


## Variações de cor de um móvel: [[nome, cor principal, cor de detalhe], ...]; a 0 é a original.
static func variants(type: String) -> Array:
	var d: Dictionary = OBJECTS[type]
	var out: Array = [["Padrão", d["color"], ""]]
	out.append_array(d.get("variants", []))
	return out
