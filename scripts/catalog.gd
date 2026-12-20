class_name Catalog
extends RefCounted
## Catálogo de tudo que pode ser construído.
## Para adicionar um piso ou móvel novo, basta incluir uma linha aqui.

## Chão base: existe em toda célula, por baixo de tudo. Nunca é apagado, só trocado.
const DEFAULT_GROUND := "grama"

## Chão e pisos vêm em FAMÍLIAS: cada família é 1 botão e as variações aparecem como
## amostras de cor. A variação 0 usa o id da família (os saves antigos continuam iguais);
## as outras viram "familia:N". A imagem em textures/ tem o nome da família. Variação: [nome, cor, cor do desenho].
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
	["banheiro", "Banheiro"], ["teto", "Luzes de teto"], ["externa", "Área externa"], ["piscina", "Piscina"],
	["lazer", "Lazer"], ["jardim", "Jardim"], ["pets", "Pets"],
	["bar", "Bar"], ["restaurante", "Restaurante"], ["escola", "Escola"], ["escritorio", "Escritório"], ["garagem", "Garagem"], ["comercio", "Lojas e rua"], ["natal", "Natal"],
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
		["Azul", "4fb3e8", "9bd6f4"], ["Pedra hijau", "5cc2b0", "a8e6da"], ["Azul-escuro", "2b7bbf", "6fb2e6"],
		["Prainha", "8fd6d0", "c6ece6"], ["Pastilha verde", "3fa58f", "86d1bf"]]},
	{"id": "atermica", "name": "Pedra de piscina", "cat": "externa", "pattern": "bigtile", "variants": [
		["Areia", "e6d7b8", "d1c09e"], ["Branca", "f0ebe0", "dad3c4"], ["Cinza", "c9c6bf", "b1aea6"], ["Arenito", "d8b48a", "c19c72"]]},
]

## Pinturas e revestimentos de parede (aba Pintura). Mesmo esquema de famílias e variações;
## pattern = imagem em textures/ (ver SurfaceTex). Cada LADO da parede tem a sua.
const PAINT_FAMILIES := [
	{"id": "tinta", "name": "Tinta lisa", "pattern": "w_plain", "variants": [
		["Branco gelo", "f2efe8", "dedad2"], ["Areia", "e8dcc4", "d2c6ae"], ["Cinza claro", "d6d6d2", "c0c0bc"], ["Azul bebê", "cfe0e8", "b8cad2"],
		["Verde-sálvia", "c9dfc4", "b3c9ae"], ["Rosa chá", "f0cfd0", "dab9ba"], ["Amarelo", "f1e4a8", "dbce92"], ["Terracota", "c98b6a", "b37554"],
		["Azul-marinho", "2e3f63", "26354f"], ["Verde-musgo", "6f8f5a", "5f7f4a"], ["Grafite", "4f5560", "41464f"], ["Vinho", "7a2e3a", "68262f"]]},
	{"id": "cimento_q", "name": "Cimento queimado", "pattern": "w_cimento", "variants": [
		["Médio", "a9adb2", "8e9297"], ["Claro", "c9ccd0", "b0b3b8"], ["Escuro", "6f7378", "5c6065"]]},
	{"id": "tijolo", "name": "Tijolo aparente", "pattern": "w_tijolo", "variants": [
		["Vermelho", "a85a45", "d8cfc0"], ["Claro", "c98b6a", "e6dccb"], ["Pintado de branco", "eeeae2", "c9c3b8"], ["Cinza", "8e9399", "c9c6bf"]]},
	{"id": "metro", "name": "Azulejo metrô", "pattern": "w_metro", "variants": [
		["Branco", "f2f2f0", "bdbdb8"], ["Verde", "7cb69a", "dfe8e2"], ["Azul-marinho", "2e3f63", "d0d4dc"], ["Preto", "2b2b2e", "8a8a8d"]]},
	{"id": "azulejo_p", "name": "Azulejo", "pattern": "w_azulejo", "variants": [
		["Branco", "f2f2f0", "d6d6d2"], ["Azul claro", "bfe0e8", "9fc6d1"], ["Verde-água", "b8e2d2", "97c9b6"], ["Rosa", "f2d0d6", "dcb3bb"], ["Amarelo", "f3e3a8", "dccb88"]]},
	{"id": "pedra_p", "name": "Pedra canjiquinha", "pattern": "w_pedra", "variants": [
		["Cinza", "9a9a96", "6f6f6b"], ["Bege", "c9b99b", "a39478"], ["Ardósia", "4f5560", "3a3f48"]]},
	{"id": "ripado", "name": "Madeira ripada", "pattern": "w_ripado", "variants": [
		["Natural", "c89a63", "5c3b26"], ["Mel", "d4a373", "6b4a2b"], ["Escura", "5c3b26", "2b1d14"], ["Branca", "eeeae2", "b8b2a6"]]},
	{"id": "toras", "name": "Toras de madeira", "pattern": "w_toras", "variants": [
		["Natural", "a8784a", "e6dcc4"], ["Mel", "c08a52", "efe4cc"], ["Escura", "6b4a2b", "d8cdb4"], ["Acinzentada", "8e8478", "d6d0c4"]]},
	{"id": "listras", "name": "Papel listrado", "pattern": "w_listras", "variants": [
		["Creme e rosa", "f4ead8", "e8b4b8"], ["Azul e branco", "f4f1ea", "8fb2d6"], ["Verde e creme", "f2ead6", "9fbf8a"], ["Cinza", "e6e6e2", "b5b8bd"]]},
	{"id": "poa", "name": "Papel poá", "pattern": "w_poa", "variants": [
		["Rosa", "f6d6dc", "ffffff"], ["Amarelo", "f8e8a8", "ffffff"], ["Menta", "cdeee0", "ffffff"], ["Azul", "2e3f63", "f4f1ea"]]},
]

## Tabelas id -> definição (geradas a partir das famílias).
## Teto (aba Pintura). Todo cômodo fechado já tem o liso branco; "aberto" deixa sem teto.
const CEIL_FAMILIES := [
	{"id": "liso", "name": "Teto liso", "pattern": "", "variants": [
		["Branco", "ece8e0", ""], ["Creme", "f1e2c0", ""], ["Cinza", "a9adb2", ""], ["Grafite", "4a4e55", ""], ["Azul-céu", "a9d3ea", ""],
		["Azul-noite", "2c3a5c", ""], ["Verde-água", "a9d8c6", ""], ["Rosa", "eebfc8", ""], ["Lilás", "c6b6e2", ""], ["Terracota", "c57a56", ""]]},
	{"id": "forro", "name": "Forro de madeira", "pattern": "", "variants": [
		["Clara", "c89a63", ""], ["Mel", "d4a373", ""], ["Nogueira", "8a5a3a", ""], ["Escura", "5c3b26", ""], ["Acinzentada", "a89f94", ""], ["Ipê", "9a5b3c", ""]]},
	{"id": "aberto", "name": "Sem teto", "pattern": "", "variants": [["Céu aberto", "bfe3f5", ""]]},
]

static var GROUNDS := _expand(GROUND_FAMILIES)
static var FLOORS := _expand(FLOOR_FAMILIES)
static var PAINTS := _expand(PAINT_FAMILIES)
static var CEILINGS := _expand(CEIL_FAMILIES)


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
	var fams: Array = {"floor": FLOOR_FAMILIES, "ground": GROUND_FAMILIES, "paint": PAINT_FAMILIES, "ceil": CEIL_FAMILIES}.get(kind, [])
	for f in fams:
		if f["id"] == family:
			return f["variants"].map(func(v): return [v[0], v[1], ""])
	return []

## Cores das portas (folha) e das janelas (moldura). A variação 0 é a cor padrão do estilo.
const V_PORTA := [["Branca", "f2efe8", ""], ["Preta", "2b2b2e", ""], ["Azul", "2e4a6b", ""], ["Verde", "3d6b4a", ""],
	["Vermelha", "7a2b2b", ""], ["Amarela", "e0b23a", ""], ["Madeira clara", "c9a574", ""], ["Madeira escura", "4a2e1c", ""]]
const V_JANELA := [["Preta", "2b2b2e", ""], ["Madeira", "8a5a2b", ""], ["Verde", "3d6b4a", ""], ["Azul", "2e4a6b", ""],
	["Vermelha", "a8473a", ""], ["Amarela", "e0b23a", ""]]

## Porta rústica: madeira em primeiro lugar, e as cores de casa de campo.
const V_RUSTICA := [["Madeira", "7a5434", ""], ["Mel", "b07a45", ""], ["Madeira escura", "4a2e1c", ""], ["Verde", "3d6b4a", ""],
	["Vermelha", "7a2b2b", ""], ["Azul", "2e4a6b", ""], ["Branca", "f2efe8", ""]]

## Fachada de loja (porta, vitrine, letreiro): cores de lojinha antiga.
const V_FACHADA := [["Verde-garrafa", "2f5a44", ""], ["Bordô", "6b2a2e", ""], ["Azul-marinho", "2e3f63", ""], ["Preto", "2b2b2e", ""],
	["Madeira", "8a5a2b", ""], ["Creme", "e8dcc4", ""], ["Mostarda", "b8862e", ""]]

## Tudo que vai nas arestas da grade. Portas e janelas têm estilos (ids) e cores (":N").
const WALLS := {
	"wall": {"name": "Parede"},
	"door": {"name": "Porta", "color": "8a5a2b", "variants": V_PORTA},
	"door_panel": {"name": "Porta almofadada", "color": "6b4a2b", "variants": V_PORTA},
	"door_glass": {"name": "Porta de vidro", "color": "2b2b2e", "variants": V_PORTA},
	"door_modern": {"name": "Porta moderna", "color": "3a3d44", "variants": V_PORTA},
	"door_barn": {"name": "Porta de celeiro", "color": "a8473a", "variants": V_PORTA},
	"door_arch": {"name": "Porta em arco", "color": "8a5a2b", "variants": V_PORTA},
	"door_rustic": {"name": "Porta rústica", "color": "7a5434", "variants": V_RUSTICA},
	"window": {"name": "Janela", "color": "f2efe9", "variants": V_JANELA},
	"window_colonial": {"name": "Janela colonial", "color": "f2efe9", "variants": V_JANELA},
	"window_shutters": {"name": "Janela com venezianas", "color": "3d6b4a", "variants": V_PORTA},
	"window_round": {"name": "Janela redonda", "color": "f2efe9", "variants": V_JANELA},
	"window_tall": {"name": "Porta-janela", "color": "f2efe9", "variants": V_JANELA},
	"window_slim": {"name": "Janela basculante", "color": "2b2b2e", "variants": V_JANELA},
	"door_linked": {"name": "Porta conexa", "color": "8a5a2b", "variants": V_PORTA},
	"door_shop": {"name": "Porta de loja", "color": "2f5a44", "variants": V_FACHADA},
	"window_shop": {"name": "Vitrine", "color": "2f5a44", "variants": V_FACHADA},
	"window_small": {"name": "Janela pequena", "color": "f2efe9", "variants": V_JANELA},
	"window_arched": {"name": "Janela em arco", "color": "f2efe9", "variants": V_JANELA},
	# aberturas sem porta (contam como porta nas regras: fecham cômodo, juntam lado a lado)
	"door_opening": {"name": "Passagem"},
	"door_archway": {"name": "Arco"},
	"window_linked": {"name": "Janela conexa", "color": "f2efe9", "variants": V_JANELA},
	"half_wall": {"name": "Meia parede"},
	"high_wall": {"name": "Muro alto"},
	"fence": {"name": "Cerca"},
	"gate": {"name": "Portão"},
	"hedge": {"name": "Cerca viva"},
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
const V_PENDENTE := [
	["Branco", "f4f1ea", ""], ["Preto", "2b2b2e", ""], ["Verde", "5f8f6a", ""], ["Azul", "4f6f99", ""], ["Cobre", "b87348", ""], ["Amarelo", "e8c14a", ""]]
const V_METAL_TETO := [["Dourado", "d4b24a", ""], ["Preto", "2b2b2e", ""], ["Prata", "c7ccd2", ""], ["Cobre", "b87348", ""], ["Branco", "f4f1ea", ""]]
const V_PAPEL := [["Vermelha", "d9574a", ""], ["Rosa", "f0b3c0", ""], ["Azul", "9cc3dd", ""], ["Verde", "b5d3a0", ""]]
const V_FELTRO := [
	["Azul", "2f5d9a", ""], ["Vermelho", "8e2a2a", ""], ["Roxo", "5e35b1", ""], ["Preto", "2b2b2e", ""], ["Cinza", "7d8590", ""]]
## Acabamentos de parede (aba Pintura): rodapé embaixo, friso no meio, moldura em cima.
const TRIMS := {"rodape": "Rodapé", "friso": "Friso", "moldura": "Moldura de teto", "guarnicao": "Guarnição"}
const V_TRIM := [["Branco", "f4f1ea", ""], ["Madeira clara", "c9a574", ""], ["Madeira escura", "5c3b26", ""],
	["Preto", "2b2b2e", ""], ["Cinza", "8d939b", ""], ["Dourado", "d4b24a", ""], ["Verde", "3d6b4a", ""], ["Azul", "2e4a6b", ""]]
const V_COLUNA := [["Bege", "e8dcc4", ""], ["Cinza", "8d939b", ""], ["Concreto", "b3ada3", ""], ["Preta", "2b2b2e", ""], ["Terracota", "c98b6a", ""]]
const V_METAL := [
	["Preto fosco", "2b2b2e", ""], ["Dourado", "d4b24a", ""], ["Cobre", "c07a4f", ""], ["Branco", "eef1f4", ""], ["Grafite", "5a6068", ""]]
const V_CANTO := [
	["Branco e azul", "f2efe8", "4f7ea8"], ["Escura e verde", "5c3b26", "6f8f5a"], ["Clara e bege", "d8b48a", "d8c8ad"],
	["Preto e mostarda", "2b2b2e", "c9a03b"], ["Cinza e rosa", "8d939b", "d99aa8"]]
const V_FOLHA := [["Verde-escura", "2f6b2f", ""], ["Verde-limão", "7cb342", ""], ["Outono", "b5553a", ""], ["Variegada", "9fbf6a", ""]]
const V_FLOR := [["Branca", "f4f1ea", ""], ["Laranja", "f39c12", ""], ["Roxa", "8e44ad", ""], ["Vermelha", "c0392b", ""], ["Amarela", "f1c40f", ""]]
const V_GUARDASOL := [["Azul", "2e86c1", ""], ["Verde", "27ae60", ""], ["Amarelo", "f1c40f", ""], ["Bege", "d8c8ad", ""], ["Laranja", "e67e22", ""], ["Preto", "2b2b2e", ""]]
const V_GOURMET := [["Tijolo claro", "c98b6a", ""], ["Pedra cinza", "8e9399", "2b2b2e"], ["Branca", "f2efe8", "2b2b2e"],
	["Tijolo e granito bege", "a85a45", "d8c8ad"], ["Pedra e granito claro", "7d8187", "c9c6bf"]]
const V_CAO := [["Preto", "2b2b2e", ""], ["Branco", "f4f1ea", ""], ["Cinza", "8d939b", ""], ["Chocolate", "5c3b26", ""],
	["Dourado", "e8b04a", ""], ["Dálmata", "f4f1ea", "2b2b2e"], ["Malhado", "f4f1ea", "8a5a2b"], ["Preto e branco", "2b2b2e", "f4f1ea"],
	["Caramelo com branco", "c98b3b", "f4f1ea"], ["Tricolor", "8a5a2b", "f4f1ea"]]
const V_GATO := [["Preto", "2b2b2e", ""], ["Branco", "f4f1ea", ""], ["Cinza", "8d939b", ""], ["Tigrado cinza", "9aa0a8", "4f5560"],
	["Tigrado laranja", "e08a3c", "a8551e"], ["Frajola", "2b2b2e", "f4f1ea"], ["Siamês", "efe2c8", "5c3b26"], ["Cinza e branco", "6f747b", "f4f1ea"]]
const V_CALOPSITA := [["Lutino", "f4ecc4", "f4e27a"], ["Cara branca", "8d939b", "f4f1ea"], ["Canela", "a89078", "f4e27a"], ["Pérola", "c4baa6", "f4e27a"]]
const V_TOALHA := [["Vermelha", "c0392b", "f4f1ea"], ["Bege", "e8dcc4", "7a2e3a"], ["Verde", "5f7f5a", "f4f1ea"],
	["Preta", "2b2b2e", "d4b24a"], ["Azul", "2e3f63", "f4f1ea"]]
const V_BALCAO_BAR := [["Madeira clara", "c9a574", "2b2b2e"], ["Preto", "2b2b2e", "8a5a2b"], ["Branco", "f2efe8", "3b2a1e"], ["Verde", "3d6b4a", "3b2a1e"]]
const V_NEON := [["Azul", "4fc3f7", ""], ["Verde", "69f0ae", ""], ["Amarelo", "ffd740", ""], ["Roxo", "b388ff", ""], ["Vermelho", "ff5252", ""]]
const V_LOCKER := [["Vermelho", "c0392b", ""], ["Verde", "27ae60", ""], ["Amarelo", "f1c40f", ""], ["Cinza", "8d939b", ""], ["Laranja", "e67e22", ""]]
const V_CARRO := [["Azul", "2e86c1", ""], ["Preto", "2b2b2e", ""], ["Branco", "ecf0f1", ""], ["Prata", "9aa3ad", ""], ["Verde", "27ae60", ""],
	["Amarelo", "f1c40f", ""], ["Laranja", "e67e22", ""], ["Roxo", "8e44ad", ""], ["Vinho", "7a2e3a", ""], ["Vermelho", "c0392b", ""]]
## Modelos de veículo que passam na rua e ficam nas garagens dos vizinhos.
const CAR_MODELS := ["carro", "hatch", "suv", "picape", "van", "esportivo", "carro_antigo"]
const V_TOLDO := [["Verde", "2f6b4a", ""], ["Vermelho", "b23a3a", ""], ["Azul", "2e5a8a", ""], ["Rosa", "d9708a", ""],
	["Amarelo", "e0b23a", ""], ["Preto", "2b2b2e", ""], ["Terracota", "c06a45", ""], ["Bordô", "7a2e3a", ""]]
const V_TAMPO := [["Mármore preto", "2b2b2e", ""], ["Madeira", "a8794a", ""], ["Granito", "8d939b", ""], ["Verde", "3d6b4a", ""], ["Azulejo", "4f7ea8", ""]]
const V_PALHINHA := [["Verde", "3d6b4a", ""], ["Vermelha", "a8473a", ""], ["Preta", "2b2b2e", ""], ["Bege", "c9a574", ""], ["Amarela", "e0b23a", ""]]
const V_HIDRANTE := [["Amarelo", "e0b23a", ""], ["Verde", "3d6b4a", ""], ["Prata", "9aa3ad", ""], ["Azul", "2e5a8a", ""]]
const V_FLOREIRA := [["Madeira", "8a6a46", ""], ["Terracota", "b5654a", ""], ["Grafite", "4f5560", ""], ["Branca", "e8e4da", ""]]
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
	"sofa": {"name": "Sofá", "tag": "SOFA", "size": Vector2i(2, 1), "color": "7a8fc4", "h": 0.8, "variants": V_TECIDO, "cats": ["sala", "escritorio"]},
	"cama": {"name": "Cama", "tag": "CAMA", "size": Vector2i(1, 2), "color": "d98ca3", "h": 0.5, "variants": V_CAMA, "cats": ["quarto"]},
	"mesa": {"name": "Mesa", "tag": "MESA", "size": Vector2i(2, 2), "color": "a8794a", "h": 0.75, "top": 0.76, "variants": V_MADEIRA, "cats": ["sala", "cozinha"], "table": true},
	"planta": {"name": "Planta", "tag": "PLT", "size": Vector2i(1, 1), "color": "4f9a58", "h": 1.0, "cats": ["sala", "externa", "jardim", "restaurante", "escritorio", "escola"]},
	"vaso": {"name": "Vaso", "tag": "WC", "size": Vector2i(1, 1), "color": "8fa6b3", "h": 0.45, "cats": ["banheiro"]},
	"banheira": {"name": "Banheira", "tag": "BAN", "size": Vector2i(2, 1), "color": "6fb7d6", "h": 0.55, "cats": ["banheiro"]},
	"tv": {"name": "TV", "tag": "TV", "size": Vector2i(1, 1), "color": "3d4452", "h": 0.7, "cats": ["sala", "quarto"]},
	"fogao": {"name": "Fogão", "tag": "FOG", "size": Vector2i(1, 1), "color": "b0b4bb", "h": 0.9, "variants": V_ELETRO, "cats": ["cozinha"]},
	"geladeira": {"name": "Geladeira", "tag": "GEL", "size": Vector2i(1, 1), "color": "cfd6dd", "h": 1.5, "variants": V_ELETRO, "cats": ["cozinha"]},
	"estante": {"name": "Estante", "tag": "EST", "size": Vector2i(2, 1), "color": "8a6a46", "h": 1.5, "variants": V_ESTANTE, "cats": ["sala", "quarto"]},
	"carro": {"name": "Carro", "tag": "CARRO", "size": Vector2i(2, 3), "color": "d65c4f", "h": 1.3, "variants": V_CARRO, "cats": ["externa", "garagem"]},
	"poltrona": {"name": "Poltrona", "tag": "POLT", "size": Vector2i(1, 1), "color": "c4806a", "h": 0.9, "variants": V_TECIDO, "cats": ["sala", "quarto"]},
	"sofa3": {"name": "Sofá 3 lugares", "tag": "SOF3", "size": Vector2i(3, 1), "color": "6f9a8a", "h": 0.9, "variants": V_TECIDO, "cats": ["sala"]},
	"mesa_centro": {"name": "Mesa de centro", "tag": "MC", "size": Vector2i(2, 1), "color": "a8794a", "h": 0.4, "top": 0.41, "variants": V_MADEIRA, "cats": ["sala"], "table": true},
	"rack": {"name": "Rack de TV", "tag": "RACK", "size": Vector2i(2, 1), "color": "7a5a3a", "h": 0.6, "top": 0.64, "variants": V_MADEIRA, "cats": ["sala", "quarto"]},
	"luminaria": {"name": "Luminária", "tag": "LUM", "size": Vector2i(1, 1), "color": "f4e3b1", "h": 1.47, "variants": V_CUPULA, "cats": ["sala", "quarto"], "light": {"part": 2, "range": 5.0, "energy": 1.1}},
	"piano": {"name": "Piano", "tag": "PIANO", "size": Vector2i(2, 1), "color": "2a2a30", "h": 1.1, "cats": ["sala"]},
	"lareira": {"name": "Lareira", "tag": "LAR", "size": Vector2i(2, 1), "color": "9a9a9a", "h": 1.2, "cats": ["sala"], "light": {"part": 2, "range": 4.5, "energy": 1.0, "color": "ff9a4a"}},
	"cadeira": {"name": "Cadeira", "tag": "CAD", "size": Vector2i(1, 1), "color": "b8864b", "h": 0.9, "variants": V_MADEIRA, "cats": ["sala", "cozinha", "quarto", "restaurante", "escola"], "tuck": true},
	"pia": {"name": "Pia de cozinha", "tag": "PIA", "size": Vector2i(2, 1), "color": "d9d4c7", "h": 1.0, "top": 0.845, "variants": V_BANCADA, "cats": ["cozinha"]},
	"balcao": {"name": "Balcão", "tag": "BAL", "size": Vector2i(1, 1), "color": "d9d4c7", "h": 0.85, "top": 0.845, "variants": V_BANCADA, "cats": ["cozinha"], "table": true},
	"armario": {"name": "Armário alto", "tag": "ARM", "size": Vector2i(1, 1), "color": "c9b48a", "h": 1.52, "variants": V_MADEIRA, "cats": ["cozinha"]},
	"ilha": {"name": "Ilha de cozinha", "tag": "ILHA", "size": Vector2i(3, 1), "color": "d9d4c7", "h": 0.9, "top": 0.88, "variants": V_BANCADA, "cats": ["cozinha"], "table": true},
	"cama_casal": {"name": "Cama de casal", "tag": "CASAL", "size": Vector2i(2, 2), "color": "8fa8d9", "h": 0.9, "variants": V_CAMA, "cats": ["quarto"]},
	"guarda_roupa": {"name": "Guarda-roupa", "tag": "GR", "size": Vector2i(2, 1), "color": "a77b4d", "h": 1.53, "variants": V_MADEIRA, "cats": ["quarto"]},
	"criado": {"name": "Criado-mudo", "tag": "CRI", "size": Vector2i(1, 1), "color": "a77b4d", "h": 0.5, "top": 0.5, "variants": V_MADEIRA, "cats": ["quarto"]},
	"comoda": {"name": "Cômoda", "tag": "COM", "size": Vector2i(2, 1), "color": "b58a5a", "h": 0.8, "top": 0.845, "variants": V_MADEIRA, "cats": ["quarto"]},
	"escrivaninha": {"name": "Escrivaninha", "tag": "ESC", "size": Vector2i(2, 1), "color": "c9a574", "h": 0.95, "top": 0.75, "variants": V_MADEIRA, "cats": ["quarto"], "table": true},
	"pia_banheiro": {"name": "Pia de banheiro", "tag": "PIAB", "size": Vector2i(1, 1), "color": "f2f4f6", "h": 1.0, "cats": ["banheiro"]},
	"box": {"name": "Box de chuveiro", "tag": "BOX", "size": Vector2i(1, 1), "color": "cfe6ee", "h": 1.52, "cats": ["banheiro"]},
	"lavadora": {"name": "Máquina de lavar", "tag": "LAV", "size": Vector2i(1, 1), "color": "f2f4f6", "h": 0.9, "top": 0.9, "variants": V_ELETRO, "cats": ["banheiro", "cozinha"]},
	"arvore": {"name": "Árvore", "tag": "ARV", "size": Vector2i(2, 2), "color": "4f9a58", "h": 2.9, "cats": ["externa", "jardim"]},
	"arbusto": {"name": "Arbusto", "tag": "ARB", "size": Vector2i(1, 1), "color": "5aa860", "h": 0.9, "cats": ["externa", "jardim"]},
	"churrasqueira": {"name": "Churrasqueira", "tag": "CHUR", "size": Vector2i(1, 1), "color": "a85a45", "h": 1.7, "cats": ["externa"]},
	"espreguicadeira": {"name": "Espreguiçadeira", "tag": "ESPR", "size": Vector2i(1, 2), "color": "f3e0b0", "h": 0.5, "cats": ["externa"]},
	"mesa_piquenique": {"name": "Mesa de piquenique", "tag": "PIQ", "size": Vector2i(2, 2), "color": "b88a56", "h": 0.8, "top": 0.78, "cats": ["externa"], "table": true},
	"caixa_correio": {"name": "Caixa de correio", "tag": "CORR", "size": Vector2i(1, 1), "color": "c0392b", "h": 1.3, "cats": ["externa"]},
	"poste": {"name": "Poste de luz", "tag": "POSTE", "size": Vector2i(1, 1), "color": "fff0a0", "h": 2.7, "cats": ["externa"], "light": {"part": 2, "range": 7.0, "energy": 1.4, "color": "ffe2a8"}},
	"casinha_cachorro": {"name": "Casinha de cachorro", "tag": "DOG", "size": Vector2i(1, 1), "color": "c0834f", "h": 0.8, "cats": ["externa", "pets"]},
	"escada_piscina": {"name": "Escada de piscina", "tag": "ESCP", "size": Vector2i(1, 1), "color": "c7ccd2", "h": 0.9, "cats": ["piscina"], "place": "edge"},
	"boia_anel": {"name": "Boia de anel", "tag": "BOIA", "size": Vector2i(1, 1), "color": "e74c3c", "h": 0.2, "cats": ["piscina"], "place": "water"},
	"boia_colchao": {"name": "Colchão inflável", "tag": "COLC", "size": Vector2i(1, 2), "color": "f1c40f", "h": 0.25, "cats": ["piscina"], "place": "water"},
	"boia_flamingo": {"name": "Boia de flamingo", "tag": "FLAM", "size": Vector2i(1, 1), "color": "f48fb1", "h": 0.9, "cats": ["piscina"], "place": "water"},
	# --- em cima de móveis (mount "surface") ---
	"vaso_pequeno": {"name": "Vasinho de planta", "tag": "VASI", "size_q": Vector2i(2, 2), "color": "4f9a58", "mount": "surface", "cats": ["sala", "quarto", "cozinha"]},
	"livros": {"name": "Livros", "tag": "LIV", "size_q": Vector2i(2, 1), "color": "b94a48", "mount": "surface", "cats": ["sala", "quarto", "escola", "escritorio"]},
	"tv_mesa": {"name": "TV de mesa", "tag": "TVM", "size_q": Vector2i(4, 2), "color": "20242c", "mount": "surface", "cats": ["sala", "quarto"]},
	"abajur": {"name": "Abajur", "tag": "ABA", "size_q": Vector2i(2, 2), "color": "f4e3b1", "mount": "surface", "variants": V_CUPULA, "cats": ["quarto", "sala"], "light": {"part": 2, "range": 3.5, "energy": 0.8}},
	"fruteira": {"name": "Fruteira", "tag": "FRU", "size_q": Vector2i(2, 2), "color": "a8794a", "mount": "surface", "cats": ["cozinha"]},
	"notebook": {"name": "Notebook", "tag": "NOTE", "size_q": Vector2i(2, 2), "color": "9aa3ad", "mount": "surface", "cats": ["quarto", "escritorio", "escola"]},
	"cooktop": {"name": "Cooktop", "tag": "COOK", "size_q": Vector2i(3, 2), "color": "1c1c1e", "mount": "surface", "on": ["balcao", "pia", "ilha", "bancada_gourmet", "bancada_gourmet_dupla", "churrasqueira_grande"], "cats": ["cozinha", "externa"]},
	"micro_ondas": {"name": "Micro-ondas", "tag": "MICR", "size_q": Vector2i(3, 2), "color": "eef1f4", "mount": "surface", "variants": V_ELETRO, "cats": ["cozinha"]},
	# --- presos no teto (mount "ceiling"). "hang" = altura em que o fio encontra a base do teto: 9/0
	# desce a luminária e o fio estica a partir dali (sem "hang" ela fica colada no teto) ---
	"plafon": {"name": "Plafon", "tag": "PLAF", "size_q": Vector2i(2, 2), "color": "fff4dc", "mount": "ceiling", "cats": ["teto", "quarto", "banheiro", "cozinha"], "light": {"part": 0, "range": 5.5, "energy": 1.0}},
	"spot_teto": {"name": "Spot embutido", "tag": "SPOT", "size_q": Vector2i(1, 1), "color": "fff4dc", "mount": "ceiling", "cats": ["teto", "banheiro", "cozinha"], "light": {"part": 0, "range": 3.5, "energy": 0.8}},
	"trilho_spots": {"name": "Trilho com spots", "tag": "TRIL", "size_q": Vector2i(6, 1), "color": "2b2b2e", "mount": "ceiling", "variants": V_METAL_TETO, "cats": ["teto", "sala", "escritorio"], "light": {"part": 0, "range": 5.0, "energy": 1.0}},
	"painel_led": {"name": "Painel de LED", "tag": "LED", "size_q": Vector2i(4, 2), "color": "f7fbff", "mount": "ceiling", "cats": ["teto", "cozinha", "escritorio", "escola", "garagem"], "light": {"part": 0, "range": 6.0, "energy": 1.1, "color": "f0f4ff"}},
	"lampada_fio": {"name": "Lâmpada no fio", "tag": "LFIO", "size_q": Vector2i(1, 1), "color": "2b2b2e", "mount": "ceiling", "hang": 0.4, "cats": ["teto", "garagem", "bar"], "light": {"part": 0, "range": 4.5, "energy": 0.9, "color": "ffc27a"}},
	"pendente": {"name": "Pendente", "tag": "PEND", "size_q": Vector2i(2, 2), "color": "e67e22", "mount": "ceiling", "hang": 0.52, "variants": V_PENDENTE, "cats": ["teto", "sala", "cozinha", "restaurante"], "light": {"part": 0, "range": 5.0, "energy": 1.0}},
	"pendente_trio": {"name": "Pendente triplo", "tag": "PEN3", "size_q": Vector2i(6, 2), "color": "2b2b2e", "mount": "ceiling", "hang": 0.5, "hang_x": [-0.5, 0.0, 0.5], "variants": V_PENDENTE, "cats": ["teto", "cozinha", "bar", "restaurante"], "light": {"part": 0, "range": 5.5, "energy": 1.1}},
	"pendente_palha": {"name": "Pendente de palha", "tag": "PALH", "size_q": Vector2i(3, 3), "color": "c9a574", "mount": "ceiling", "hang": 0.56, "variants": V_MADEIRA, "cats": ["teto", "sala", "externa", "restaurante"], "light": {"part": 0, "range": 5.0, "energy": 1.0, "color": "ffc98a"}},
	"lanterna_papel": {"name": "Lanterna de papel", "tag": "LPAP", "size_q": Vector2i(3, 3), "color": "fbf4e4", "mount": "ceiling", "hang": 0.62, "variants": V_PAPEL, "cats": ["teto", "quarto", "sala"], "light": {"part": 0, "range": 5.0, "energy": 1.0}},
	"lustre": {"name": "Lustre clássico", "tag": "LUST", "size_q": Vector2i(4, 4), "color": "d4b24a", "mount": "ceiling", "hang": 0.66, "variants": V_METAL_TETO, "cats": ["teto", "sala", "restaurante"], "light": {"part": 0, "range": 6.5, "energy": 1.2}},
	"lustre_moderno": {"name": "Lustre em anéis", "tag": "LMOD", "size_q": Vector2i(4, 4), "color": "2b2b2e", "mount": "ceiling", "hang": 0.6, "variants": V_METAL_TETO, "cats": ["teto", "sala", "quarto"], "light": {"part": 0, "range": 6.0, "energy": 1.1, "color": "ffe6c0"}},
	"lustre_roda": {"name": "Lustre de roda", "tag": "LROD", "size_q": Vector2i(5, 5), "color": "7a5230", "mount": "ceiling", "hang": 0.58, "variants": V_MADEIRA, "cats": ["teto", "sala", "bar", "restaurante"], "light": {"part": 0, "range": 6.0, "energy": 1.1, "color": "ffb765"}},
	"ventilador_teto": {"name": "Ventilador de teto com luz", "tag": "VENT", "size_q": Vector2i(6, 6), "color": "a8794a", "mount": "ceiling", "hang": 0.34, "variants": V_MADEIRA, "cats": ["teto", "quarto", "sala"], "light": {"part": 0, "range": 5.5, "energy": 1.0}},
	"globo_discoteca": {"name": "Globo de discoteca", "tag": "GLOB", "size_q": Vector2i(2, 2), "color": "cfd6dd", "mount": "ceiling", "hang": 0.46, "cats": ["teto", "bar", "lazer"], "light": {"part": 0, "range": 6.0, "energy": 1.1, "color": "ff6fbf"}},
	# --- presos na parede (mount "wall"; y = altura da base, em tiles) ---
	"arandela": {"name": "Arandela", "tag": "ARAN", "size_q": Vector2i(2, 1), "color": "f4e3b1", "mount": "wall", "y": 1.05, "cats": ["sala", "quarto", "banheiro"], "light": {"part": 2, "range": 4.0, "energy": 0.8}},
	"armario_parede": {"name": "Armário de parede", "tag": "ARMP", "size_q": Vector2i(4, 2), "color": "d9d4c7", "mount": "wall", "y": 1.0, "cats": ["cozinha"]},
	"tv_parede": {"name": "TV de parede", "tag": "TVP", "size_q": Vector2i(6, 1), "color": "20242c", "mount": "wall", "y": 0.75, "cats": ["sala", "quarto", "bar", "restaurante"]},
	"quadro": {"name": "Quadro", "tag": "QUAD", "size_q": Vector2i(4, 1), "color": "6fa8dc", "mount": "wall", "y": 0.85, "cats": ["sala", "quarto", "escritorio", "restaurante"]},
	"prateleira": {"name": "Prateleira", "tag": "PRAT", "size_q": Vector2i(4, 1), "color": "a77b4d", "mount": "wall", "y": 0.9, "cats": ["sala", "quarto", "cozinha"]},
	"espelho": {"name": "Espelho", "tag": "ESP", "size_q": Vector2i(2, 1), "color": "c7ccd2", "mount": "wall", "y": 0.55, "cats": ["banheiro", "quarto"]},
	"relogio": {"name": "Relógio de parede", "tag": "REL", "size_q": Vector2i(2, 1), "color": "8a5a2b", "mount": "wall", "y": 1.15, "cats": ["sala", "cozinha", "escola", "escritorio"]},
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
	"som_torre": {"name": "Caixa de som torre", "tag": "SOM", "size_q": Vector2i(2, 2), "color": "1c1c1e", "cats": ["sala", "lazer", "bar"]},
	"whisky": {"name": "Garrafa de whisky", "tag": "WHIS", "size_q": Vector2i(1, 1), "color": "b5651d", "mount": "surface", "cats": ["sala", "cozinha", "lazer", "bar"]},
	"baseado": {"name": "Baseado", "tag": "BASE", "size_q": Vector2i(1, 1), "color": "f4f1ea", "mount": "surface", "cats": ["sala", "quarto", "lazer"]},
	"bong": {"name": "Bong", "tag": "BONG", "size_q": Vector2i(1, 1), "color": "9fd8e8", "mount": "surface", "cats": ["sala", "quarto", "lazer"]},
	"cachorro": {"name": "Cachorro", "tag": "DOG", "size_q": Vector2i(2, 4), "color": "a0703f", "variants": V_CAO, "cats": ["pets", "externa"]},
	"gato": {"name": "Gato", "tag": "GATO", "size_q": Vector2i(2, 3), "color": "e08a3c", "variants": V_GATO, "cats": ["pets", "sala"]},
	"pote_racao": {"name": "Pote de ração e água", "tag": "POTE", "size_q": Vector2i(2, 1), "color": "d32f2f", "cats": ["pets", "cozinha"]},
	"brinquedo_cachorro": {"name": "Ossinho de brinquedo", "tag": "OSSO", "size_q": Vector2i(2, 1), "color": "f3e0b0", "cats": ["pets"]},
	"tapete": {"name": "Tapete", "tag": "TAP", "size": Vector2i(3, 2), "color": "b0574a", "mount": "rug", "variants": V_TAPETE, "cats": ["sala", "quarto"]},
	"tapete_redondo": {"name": "Tapete pequeno", "tag": "TAP2", "size": Vector2i(2, 2), "color": "4f7ea8", "mount": "rug", "variants": V_TAPETE, "cats": ["sala", "quarto"]},
	"tapete_banheiro": {"name": "Tapete de banheiro", "tag": "TAPB", "size_q": Vector2i(4, 2), "color": "7fb8c8", "mount": "rug", "variants": V_TAPETE, "cats": ["banheiro"]},
	"puff": {"name": "Puff", "tag": "PUFF", "size_q": Vector2i(3, 3), "color": "c46a8a", "variants": V_TECIDO, "cats": ["sala", "quarto", "escola"], "tuck": true},
	"ventilador": {"name": "Ventilador de chão", "tag": "VENT", "size_q": Vector2i(2, 2), "color": "dfe3e8", "cats": ["sala", "quarto"]},
	"cama_redonda": {"name": "Cama redonda", "tag": "REDON", "size": Vector2i(2, 2), "color": "c0392b", "variants": V_CAMA, "cats": ["quarto"]},
	"mesa_jantar": {"name": "Mesa de jantar comprida", "tag": "JANT", "size_q": Vector2i(16, 6), "color": "8a5a3a", "top": 0.76, "variants": V_MADEIRA, "cats": ["sala", "cozinha", "restaurante"], "table": true},
	"sofa_l": {"name": "Sofá em L", "tag": "SOFAL", "size": Vector2i(3, 2), "color": "8d939b", "variants": V_TECIDO, "cats": ["sala"]},
	"poltrona_moderna": {"name": "Poltrona moderna", "tag": "POLM", "size": Vector2i(1, 1), "color": "c98b3b", "variants": V_TECIDO, "cats": ["sala", "quarto"]},
	"mesa_lateral": {"name": "Mesa lateral", "tag": "MLAT", "size_q": Vector2i(2, 2), "color": "f2efe8", "top": 0.52, "variants": V_MADEIRA, "cats": ["sala", "quarto"], "table": true},
	"aparador": {"name": "Aparador", "tag": "APAR", "size": Vector2i(2, 1), "color": "6b4a2b", "top": 0.775, "variants": V_MADEIRA, "cats": ["sala"]},
	"tv_parede_grande": {"name": "TV de parede grande", "tag": "TVG", "size_q": Vector2i(10, 1), "color": "20242c", "mount": "wall", "y": 0.6, "cats": ["sala", "quarto"]},
	"espelho_grande": {"name": "Espelho grande", "tag": "ESPG", "size_q": Vector2i(4, 1), "color": "c7ccd2", "mount": "wall", "y": 0.25, "cats": ["banheiro", "quarto"]},
	"gabinete_banheiro": {"name": "Gabinete com cuba", "tag": "GABI", "size": Vector2i(2, 1), "color": "8a6a46", "top": 0.84, "cats": ["banheiro"]},
	"toalheiro": {"name": "Toalheiro", "tag": "TOAL", "size_q": Vector2i(3, 1), "color": "7fb8c8", "mount": "wall", "y": 0.9, "cats": ["banheiro"]},
	"armario_espelho": {"name": "Armário com espelho", "tag": "ARME", "size_q": Vector2i(3, 1), "color": "f4f6f8", "mount": "wall", "y": 0.75, "cats": ["banheiro"]},
	"cesto_roupa": {"name": "Cesto de roupa", "tag": "CEST", "size_q": Vector2i(2, 2), "color": "c2a46b", "cats": ["banheiro", "quarto"]},
	"chuveiro": {"name": "Chuveiro", "tag": "CHUV", "size_q": Vector2i(2, 1), "color": "c7ccd2", "mount": "wall", "y": 0.45, "variants": V_METAL, "cats": ["banheiro"]},
	"canto_alemao": {"name": "Mesa canto alemão", "tag": "CANT", "size": Vector2i(2, 2), "color": "a8794a", "top": 0.765, "variants": V_CANTO, "cats": ["cozinha", "sala"], "table": true},
	"hera": {"name": "Trepadeira hera", "tag": "HERA", "size_q": Vector2i(4, 1), "color": "3f8f3a", "mount": "wall", "y": 0.0, "walls": ["wall", "high_wall", "half_wall", "fence"], "variants": V_FOLHA, "cats": ["jardim", "externa", "sala", "quarto"]},
	"buganvilia": {"name": "Trepadeira com flores", "tag": "BUGA", "size_q": Vector2i(4, 1), "color": "d81b60", "mount": "wall", "y": 0.0, "walls": ["wall", "high_wall", "half_wall", "fence"], "variants": V_FLOR, "cats": ["jardim", "externa"]},
	"trepadeira_vaso": {"name": "Trepadeira de vaso", "tag": "TREP", "size_q": Vector2i(2, 2), "color": "4f9a58", "variants": V_FOLHA, "cats": ["sala", "quarto", "banheiro", "jardim"]},
	"airfryer": {"name": "Airfryer", "tag": "AIRF", "size_q": Vector2i(2, 2), "color": "2b2b2e", "mount": "surface", "variants": V_ELETRO, "cats": ["cozinha"]},
	"guarda_sol": {"name": "Guarda-sol", "tag": "GSOL", "size_q": Vector2i(2, 2), "color": "c0392b", "tuck": true, "variants": V_GUARDASOL, "cats": ["piscina", "externa", "lazer"]},
	"pedras": {"name": "Pedras decorativas", "tag": "PEDR", "size": Vector2i(1, 1), "color": "9a9a96", "cats": ["piscina", "jardim", "externa"]},
	"bancada_gourmet": {"name": "Bancada gourmet", "tag": "BGOU", "size": Vector2i(1, 1), "color": "a85a45", "top": 0.84, "table": true, "variants": V_GOURMET, "cats": ["externa", "lazer"]},
	"bancada_gourmet_dupla": {"name": "Bancada gourmet dupla", "tag": "BGO2", "size": Vector2i(2, 1), "color": "a85a45", "top": 0.84, "table": true, "variants": V_GOURMET, "cats": ["externa", "lazer"]},
	"pia_gourmet": {"name": "Pia gourmet", "tag": "PGOU", "size": Vector2i(2, 1), "color": "a85a45", "top": 0.84, "variants": V_GOURMET, "cats": ["externa", "lazer"]},
	"frigobar_gourmet": {"name": "Frigobar gourmet", "tag": "FGOU", "size": Vector2i(1, 1), "color": "a85a45", "top": 0.84, "variants": V_GOURMET, "cats": ["externa", "lazer"]},
	"forno_pizza": {"name": "Forno de pizza", "tag": "FORN", "size": Vector2i(1, 1), "color": "a85a45", "variants": V_GOURMET, "cats": ["externa", "lazer"], "light": {"part": 0, "range": 3.5, "energy": 0.9, "color": "ff9a4a"}},
	"calopsita": {"name": "Calopsita", "tag": "CALO", "size_q": Vector2i(1, 1), "color": "9aa0a8", "mount": "surface", "variants": V_CALOPSITA, "cats": ["pets"]},
	"gaiola_calopsita": {"name": "Gaiola com pedestal", "tag": "GAIO", "size_q": Vector2i(3, 3), "color": "f4f1ea", "variants": V_METAL, "cats": ["pets", "sala"]},
	"poleiro_calopsita": {"name": "Poleiro de calopsita", "tag": "POLE2", "size_q": Vector2i(2, 2), "color": "9aa0a8", "variants": V_CALOPSITA, "cats": ["pets", "sala"]},
	"gaiola_mesa": {"name": "Gaiolinha de mesa", "tag": "GAIM", "size_q": Vector2i(2, 2), "color": "f4f1ea", "mount": "surface", "variants": V_METAL, "cats": ["pets"]},
	"ninho_calopsita": {"name": "Ninho de calopsita", "tag": "NINH", "size_q": Vector2i(2, 1), "color": "a8794a", "mount": "wall", "y": 0.9, "cats": ["pets"]},
	"alpiste": {"name": "Alpiste", "tag": "ALPI", "size_q": Vector2i(1, 1), "color": "f1c40f", "mount": "surface", "cats": ["pets"]},
	# --- BAR ---
	"balcao_bar": {"name": "Balcão de bar", "tag": "BBAR", "size": Vector2i(3, 1), "color": "6b3e26", "top": 0.98, "table": true, "variants": V_BALCAO_BAR, "cats": ["bar"]},
	"banqueta_bar": {"name": "Banqueta de bar", "tag": "BQBR", "size_q": Vector2i(2, 2), "color": "7a2e3a", "tuck": true, "variants": V_TECIDO, "cats": ["bar", "cozinha"]},
	"prateleira_bar": {"name": "Prateleira de bebidas", "tag": "PBAR", "size": Vector2i(2, 1), "color": "4a2e1c", "variants": V_MADEIRA, "cats": ["bar"]},
	"chopeira": {"name": "Chopeira", "tag": "CHOP", "size_q": Vector2i(2, 1), "color": "c0392b", "mount": "surface", "cats": ["bar"]},
	"barril_chope": {"name": "Barril de chope", "tag": "BARR", "size_q": Vector2i(2, 2), "color": "c0392b", "cats": ["bar"]},
	"mesa_bistro": {"name": "Mesa alta bistrô", "tag": "MBIS", "size_q": Vector2i(3, 3), "color": "2b2b2e", "top": 0.86, "table": true, "variants": V_MADEIRA, "cats": ["bar", "restaurante"]},
	"letreiro_neon": {"name": "Letreiro neon", "tag": "NEON", "size_q": Vector2i(6, 1), "color": "ff4fa3", "mount": "wall", "y": 0.85, "variants": V_NEON, "cats": ["bar", "lazer"], "light": {"part": 0, "range": 4.0, "energy": 0.9, "color": "ff7ac0"}},
	"alvo_dardos": {"name": "Alvo de dardos", "tag": "DARD", "size_q": Vector2i(2, 1), "color": "6b3e26", "mount": "wall", "y": 0.85, "cats": ["bar", "lazer"]},
	"jukebox": {"name": "Jukebox", "tag": "JUKE", "size": Vector2i(1, 1), "color": "a8473a", "cats": ["bar", "lazer"], "light": {"part": 0, "range": 3.0, "energy": 0.8, "color": "ffb347"}},
	"caixa_registradora": {"name": "Caixa registradora", "tag": "CAIX", "size_q": Vector2i(2, 2), "color": "8d939b", "mount": "surface", "cats": ["bar", "restaurante"]},
	"drinks": {"name": "Drinks", "tag": "DRIN", "size_q": Vector2i(2, 1), "color": "f8bbd0", "mount": "surface", "cats": ["bar", "restaurante"]},
	"balde_cerveja": {"name": "Balde de cerveja", "tag": "BALD", "size_q": Vector2i(1, 1), "color": "b8c0c8", "mount": "surface", "cats": ["bar"]},
	"adega_vinho": {"name": "Adega de vinhos", "tag": "ADEG", "size": Vector2i(1, 1), "color": "6b4a2b", "variants": V_MADEIRA, "cats": ["bar", "restaurante", "cozinha"]},
	# --- RESTAURANTE ---
	"mesa_restaurante": {"name": "Mesa para dois", "tag": "MRES", "size": Vector2i(1, 1), "color": "f4f1ea", "top": 0.76, "table": true, "variants": V_TOALHA, "cats": ["restaurante"]},
	"mesa_redonda": {"name": "Mesa redonda com toalha", "tag": "MRED", "size": Vector2i(2, 2), "color": "f4f1ea", "top": 0.76, "table": true, "variants": V_TOALHA, "cats": ["restaurante", "sala"]},
	"cadeira_bistro": {"name": "Cadeira bistrô", "tag": "CBIS", "size": Vector2i(1, 1), "color": "7a2e3a", "tuck": true, "variants": V_TECIDO, "cats": ["restaurante", "bar", "cozinha"]},
	"arranjo_mesa": {"name": "Arranjo de mesa", "tag": "ARRJ", "size_q": Vector2i(1, 1), "color": "e57373", "mount": "surface", "cats": ["restaurante"]},
	"prato_comida": {"name": "Prato servido", "tag": "PRAT2", "size_q": Vector2i(2, 1), "color": "f4f6f8", "mount": "surface", "cats": ["restaurante", "cozinha"]},
	"pizza_servida": {"name": "Pizza", "tag": "PIZZ", "size_q": Vector2i(2, 2), "color": "e8b45a", "mount": "surface", "cats": ["restaurante", "cozinha"]},
	"quadro_cardapio": {"name": "Cavalete de cardápio", "tag": "CARD", "size_q": Vector2i(2, 2), "color": "8a5a2b", "variants": V_MADEIRA, "cats": ["restaurante", "bar"]},
	"recepcao_restaurante": {"name": "Recepção", "tag": "RECP", "size": Vector2i(1, 1), "color": "4a2e1c", "variants": V_MADEIRA, "cats": ["restaurante", "escritorio"]},
	"fogao_industrial": {"name": "Fogão industrial", "tag": "FIND", "size": Vector2i(2, 1), "color": "cfd6dd", "top": 0.88, "cats": ["restaurante", "cozinha"]},
	"bancada_inox": {"name": "Bancada de inox", "tag": "BINX", "size": Vector2i(2, 1), "color": "d6dbe0", "top": 0.86, "table": true, "cats": ["restaurante", "cozinha"]},
	"coifa_inox": {"name": "Coifa de inox", "tag": "COIF", "size_q": Vector2i(8, 2), "color": "cfd6dd", "mount": "wall", "y": 1.15, "cats": ["restaurante", "cozinha"]},
	"vitrine_doces": {"name": "Vitrine de doces", "tag": "VITR", "size": Vector2i(2, 1), "color": "f2efe8", "cats": ["restaurante", "bar"]},
	# --- ESCOLA ---
	"carteira_escolar": {"name": "Carteira escolar", "tag": "CART", "size": Vector2i(1, 1), "color": "c9a574", "cats": ["escola"]},
	"mesa_infantil": {"name": "Mesa infantil", "tag": "MINF", "size": Vector2i(2, 2), "color": "f2efe8", "top": 0.44, "cats": ["escola", "quarto"]},
	"mesa_professor": {"name": "Mesa do professor", "tag": "MPRO", "size": Vector2i(2, 1), "color": "a8794a", "top": 0.75, "table": true, "variants": V_MADEIRA, "cats": ["escola"]},
	"lousa": {"name": "Lousa", "tag": "LOUS", "size_q": Vector2i(12, 1), "color": "2d4a3b", "mount": "wall", "y": 0.45, "cats": ["escola"]},
	"quadro_branco": {"name": "Quadro branco", "tag": "QBRA", "size_q": Vector2i(8, 1), "color": "fbfbfb", "mount": "wall", "y": 0.5, "cats": ["escola", "escritorio"]},
	"mapa_mundi": {"name": "Mapa-múndi", "tag": "MAPA", "size_q": Vector2i(6, 1), "color": "6fb2e6", "mount": "wall", "y": 0.7, "cats": ["escola", "escritorio"]},
	"mural_cortica": {"name": "Mural de cortiça", "tag": "MURA", "size_q": Vector2i(4, 1), "color": "c9a06a", "mount": "wall", "y": 0.7, "cats": ["escola", "escritorio", "quarto"]},
	"cartaz_alfabeto": {"name": "Cartaz do alfabeto", "tag": "ALFA", "size_q": Vector2i(8, 1), "color": "e53935", "mount": "wall", "y": 1.0, "cats": ["escola", "quarto"]},
	"armario_escolar": {"name": "Armários escolares", "tag": "LOCK", "size": Vector2i(2, 1), "color": "2e86c1", "variants": V_LOCKER, "cats": ["escola"]},
	"globo": {"name": "Globo terrestre", "tag": "GLOB", "size_q": Vector2i(1, 1), "color": "4f8fd0", "mount": "surface", "cats": ["escola", "escritorio", "quarto"]},
	"microscopio": {"name": "Microscópio", "tag": "MICR2", "size_q": Vector2i(1, 1), "color": "f4f6f8", "mount": "surface", "cats": ["escola"]},
	"mochila": {"name": "Mochila", "tag": "MOCH", "size_q": Vector2i(2, 1), "color": "e53935", "variants": V_TECIDO, "cats": ["escola", "quarto"]},
	"bebedouro": {"name": "Bebedouro", "tag": "BEBE", "size_q": Vector2i(2, 2), "color": "c7ccd2", "cats": ["escola"]},
	"estante_infantil": {"name": "Estante infantil", "tag": "EINF", "size": Vector2i(2, 1), "color": "f2efe8", "top": 0.62, "cats": ["escola", "quarto"]},
	# --- ESCRITÓRIO ---
	"mesa_escritorio": {"name": "Mesa de escritório", "tag": "MESC", "size": Vector2i(2, 1), "color": "f2efe8", "top": 0.75, "table": true, "variants": V_MADEIRA, "cats": ["escritorio", "quarto"]},
	"mesa_escritorio_l": {"name": "Mesa em L", "tag": "MESL", "size": Vector2i(2, 2), "color": "c9a574", "top": 0.75, "table": true, "variants": V_MADEIRA, "cats": ["escritorio"]},
	"cadeira_escritorio": {"name": "Cadeira de escritório", "tag": "CESC", "size": Vector2i(1, 1), "color": "2b2b2e", "tuck": true, "variants": V_TECIDO, "cats": ["escritorio", "quarto", "escola"]},
	"mesa_reuniao": {"name": "Mesa de reunião", "tag": "MREU", "size": Vector2i(4, 2), "color": "6b4a2b", "top": 0.75, "table": true, "variants": V_MADEIRA, "cats": ["escritorio"]},
	"arquivo": {"name": "Arquivo de aço", "tag": "ARQV", "size": Vector2i(1, 1), "color": "8d939b", "top": 1.0, "variants": V_ELETRO, "cats": ["escritorio", "escola"]},
	"impressora": {"name": "Impressora multifuncional", "tag": "IMPR", "size": Vector2i(1, 1), "color": "e8e8e6", "cats": ["escritorio", "escola"]},
	"bebedouro_galao": {"name": "Bebedouro de galão", "tag": "GALA", "size_q": Vector2i(2, 2), "color": "f4f6f8", "cats": ["escritorio", "cozinha"]},
	"estacao_trabalho": {"name": "Baia de trabalho", "tag": "BAIA", "size": Vector2i(2, 2), "color": "d8c8ad", "table": true, "cats": ["escritorio"]},
	"armario_pastas": {"name": "Estante de pastas", "tag": "PAST", "size": Vector2i(2, 1), "color": "f2efe8", "variants": V_MADEIRA, "cats": ["escritorio", "escola"]},
	"telefone": {"name": "Telefone", "tag": "TELF", "size_q": Vector2i(1, 1), "color": "2b2b2e", "mount": "surface", "cats": ["escritorio"]},
	"luminaria_mesa": {"name": "Luminária de mesa", "tag": "LMES", "size_q": Vector2i(1, 1), "color": "2b2b2e", "mount": "surface", "variants": V_CUPULA, "cats": ["escritorio", "quarto", "escola"], "light": {"part": 2, "range": 2.5, "energy": 0.7}},
	"porta_documentos": {"name": "Porta-documentos", "tag": "PDOC", "size_q": Vector2i(2, 1), "color": "2b2b2e", "mount": "surface", "cats": ["escritorio"]},
	"fragmentadora": {"name": "Fragmentadora", "tag": "FRAG", "size_q": Vector2i(2, 1), "color": "8d939b", "cats": ["escritorio"]},
	"hatch": {"name": "Carro hatch", "tag": "HATC", "size": Vector2i(2, 3), "color": "2e86c1", "variants": V_CARRO, "cats": ["garagem", "externa"]},
	"suv": {"name": "SUV", "tag": "SUV", "size": Vector2i(2, 3), "color": "2b2b2e", "variants": V_CARRO, "cats": ["garagem", "externa"]},
	"picape": {"name": "Picape", "tag": "PICA", "size": Vector2i(2, 3), "color": "9aa3ad", "variants": V_CARRO, "cats": ["garagem", "externa"]},
	"van": {"name": "Van", "tag": "VAN", "size": Vector2i(2, 3), "color": "27ae60", "variants": V_CARRO, "cats": ["garagem", "externa"]},
	"esportivo": {"name": "Esportivo", "tag": "ESPO", "size": Vector2i(2, 3), "color": "f1c40f", "variants": V_CARRO, "cats": ["garagem", "externa"]},
	"carro_antigo": {"name": "Carro antigo", "tag": "ANTI", "size": Vector2i(2, 3), "color": "7fb8c8", "variants": V_CARRO, "cats": ["garagem", "externa"]},
	"moto": {"name": "Moto", "tag": "MOTO", "size_q": Vector2i(2, 4), "color": "c0392b", "variants": V_CARRO, "cats": ["garagem", "externa"]},
	"bicicleta": {"name": "Bicicleta", "tag": "BIKE", "size_q": Vector2i(1, 3), "color": "2e86c1", "variants": V_CARRO, "cats": ["garagem", "externa", "lazer"]},
	"escada": {"name": "Escada", "tag": "ESCA", "size": Vector2i(1, 3), "color": "a8794a", "stairs": true, "variants": V_MADEIRA, "cats": ["sala"]},
	"escada_l": {"name": "Escada em L", "tag": "ESCL", "size": Vector2i(2, 2), "color": "a8794a", "stairs": true, "variants": V_MADEIRA, "cats": ["sala"]},
	"escada_u": {"name": "Escada em U", "tag": "ESCU", "size": Vector2i(2, 3), "color": "a8794a", "stairs": true, "variants": V_MADEIRA, "cats": ["sala"]},
	"escada_larga": {"name": "Escada larga", "tag": "ESCG", "size": Vector2i(2, 3), "color": "e8dcc4", "stairs": true, "variants": V_MADEIRA, "cats": ["sala"]},
	"escada_moderna": {"name": "Escada moderna", "tag": "ESCM", "size": Vector2i(1, 3), "color": "c9a574", "stairs": true, "variants": V_MADEIRA, "cats": ["sala"]},
	"escada_caracol": {"name": "Escada caracol", "tag": "ESCC", "size": Vector2i(2, 2), "color": "8d939b", "stairs": true, "variants": V_METAL, "cats": ["sala"]},
	# colunas: encaixam nos cantos da grade ("snap": "vertex"; Alt solta) e esticam até a altura das paredes ("full_h")
	"coluna": {"name": "Coluna quadrada", "tag": "COL", "size_q": Vector2i(1, 1), "color": "f2efe8", "h": 1.6, "variants": V_COLUNA, "cats": ["sala", "externa", "restaurante"], "full_h": true, "snap": "vertex"},
	"coluna_redonda": {"name": "Coluna redonda", "tag": "COLR", "size_q": Vector2i(1, 1), "color": "f2efe8", "h": 1.6, "variants": V_COLUNA, "cats": ["sala", "externa", "restaurante"], "full_h": true, "snap": "vertex"},
	"coluna_classica": {"name": "Coluna clássica", "tag": "COLC", "size_q": Vector2i(2, 2), "color": "f4f1ea", "h": 1.6, "variants": V_COLUNA, "cats": ["sala", "externa", "restaurante"], "full_h": true, "snap": "vertex"},
	"coluna_madeira": {"name": "Pilar de madeira", "tag": "COLM", "size_q": Vector2i(1, 1), "color": "8a5a2b", "h": 1.6, "variants": V_MADEIRA, "cats": ["sala", "externa", "jardim"], "full_h": true, "snap": "vertex"},
	"lixeira": {"name": "Lixeira", "tag": "LIXO", "size_q": Vector2i(1, 1), "color": "aab2ba", "cats": ["banheiro", "cozinha", "restaurante", "escola", "escritorio"]},
	# --- móveis novos (inspirados no The Sims) ---
	"aquario": {"name": "Aquário", "tag": "AQUA", "size": Vector2i(2, 1), "color": "3a3d44", "top": 1.265, "variants": V_MADEIRA, "cats": ["sala"]},
	"mesa_xadrez": {"name": "Mesa de xadrez", "tag": "XADR", "size": Vector2i(1, 1), "color": "a8794a", "variants": V_MADEIRA, "cats": ["sala", "lazer"], "table": true},
	"relogio_pendulo": {"name": "Relógio de pêndulo", "tag": "PEND", "size_q": Vector2i(2, 2), "color": "6b3e26", "variants": V_MADEIRA, "cats": ["sala"]},
	"som": {"name": "Aparelho de som", "tag": "SOM2", "size_q": Vector2i(4, 2), "color": "2b2b2e", "cats": ["sala", "quarto", "lazer"]},
	"poltrona_reclinavel": {"name": "Poltrona reclinável", "tag": "RECL", "size": Vector2i(1, 1), "color": "7a5a3a", "variants": V_TECIDO, "cats": ["sala"]},
	"cabideiro": {"name": "Cabideiro", "tag": "CABI", "size_q": Vector2i(2, 2), "color": "6b4a2b", "variants": V_MADEIRA, "cats": ["sala", "quarto"]},
	"cavalete": {"name": "Cavalete de pintura", "tag": "CAVA", "size": Vector2i(1, 1), "color": "f4f1ea", "cats": ["lazer", "sala", "quarto"]},
	"telescopio": {"name": "Telescópio", "tag": "TELE", "size": Vector2i(1, 1), "color": "eef1f4", "cats": ["lazer", "externa"]},
	"lava_loucas": {"name": "Lava-louças", "tag": "LAVL", "size": Vector2i(1, 1), "color": "cfd6dd", "top": 0.845, "variants": V_ELETRO, "cats": ["cozinha"]},
	"cafeteira": {"name": "Cafeteira espresso", "tag": "CAFE", "size_q": Vector2i(2, 2), "color": "c0392b", "mount": "surface", "variants": V_ELETRO, "cats": ["cozinha", "restaurante", "escritorio"]},
	"torradeira": {"name": "Torradeira", "tag": "TORR", "size_q": Vector2i(2, 1), "color": "cfd6dd", "mount": "surface", "variants": V_ELETRO, "cats": ["cozinha"]},
	"liquidificador": {"name": "Liquidificador", "tag": "LIQU", "size_q": Vector2i(1, 1), "color": "f4f6f8", "mount": "surface", "variants": V_ELETRO, "cats": ["cozinha"]},
	"banqueta": {"name": "Banqueta alta", "tag": "BANQ", "size_q": Vector2i(2, 2), "color": "c98b3b", "variants": V_TECIDO, "cats": ["cozinha", "lazer", "bar"], "tuck": true},
	"beliche": {"name": "Beliche", "tag": "BELI", "size": Vector2i(1, 2), "color": "4f7ea8", "variants": V_CAMA, "cats": ["quarto"]},
	"berco": {"name": "Berço", "tag": "BERC", "size": Vector2i(1, 1), "color": "f4c2d0", "variants": V_CAMA, "cats": ["quarto"]},
	"penteadeira": {"name": "Penteadeira", "tag": "PENT", "size": Vector2i(2, 1), "color": "f2efe8", "top": 0.76, "variants": V_MADEIRA, "cats": ["quarto", "banheiro"], "table": true},
	"cama_dossel": {"name": "Cama com dossel", "tag": "DOSS", "size": Vector2i(2, 2), "color": "b39ad9", "variants": V_CAMA, "cats": ["quarto"]},
	"caixa_brinquedos": {"name": "Baú de brinquedos", "tag": "BRIN", "size_q": Vector2i(3, 2), "color": "4fa3d9", "cats": ["quarto", "lazer"]},
	"casa_bonecas": {"name": "Casa de bonecas", "tag": "BONE", "size": Vector2i(1, 1), "color": "e57373", "cats": ["quarto", "lazer"]},
	"banheira_vitoriana": {"name": "Banheira vitoriana", "tag": "VITO", "size": Vector2i(2, 1), "color": "2e3f63", "variants": V_ELETRO, "cats": ["banheiro"]},
	"sinuca": {"name": "Mesa de sinuca", "tag": "SINU", "size": Vector2i(3, 2), "color": "2e7d4f", "variants": V_FELTRO, "cats": ["lazer", "sala", "bar"]},
	"fliperama": {"name": "Fliperama", "tag": "FLIP", "size": Vector2i(1, 1), "color": "5e35b1", "cats": ["lazer", "sala", "bar"]},
	"esteira": {"name": "Esteira", "tag": "ESTE", "size": Vector2i(1, 2), "color": "9aa3ad", "cats": ["lazer", "quarto"]},
	"musculacao": {"name": "Banco de musculação", "tag": "MUSC", "size": Vector2i(1, 2), "color": "c0392b", "cats": ["lazer"]},
	"computador": {"name": "Computador", "tag": "PC", "size_q": Vector2i(4, 2), "color": "2b2b2e", "mount": "surface", "cats": ["quarto", "sala", "lazer", "escritorio", "escola"]},
	"flamingo_jardim": {"name": "Flamingo de jardim", "tag": "FLAJ", "size_q": Vector2i(2, 2), "color": "f06292", "cats": ["jardim", "externa"]},
	"gnomo": {"name": "Gnomo de jardim", "tag": "GNOM", "size_q": Vector2i(2, 2), "color": "3f6fb5", "cats": ["jardim", "externa"]},
	"fonte": {"name": "Chafariz", "tag": "FONT", "size": Vector2i(2, 2), "color": "c9c1b3", "cats": ["jardim", "externa"]},
	"banco_jardim": {"name": "Banco de praça", "tag": "BANC", "size": Vector2i(2, 1), "color": "b88a56", "variants": V_MADEIRA, "cats": ["jardim", "externa"]},
	"balanco": {"name": "Balanço", "tag": "BALA", "size": Vector2i(3, 1), "color": "4a90d9", "cats": ["lazer", "externa"]},
	"escorregador": {"name": "Escorregador", "tag": "ESCO", "size": Vector2i(1, 3), "color": "f39c12", "cats": ["lazer", "externa"]},
	# ---------- com modelo do Kenney (ver tools/make_models.py) ----------
	# sala
	"tv_antiga": {"name": "TV antiga", "tag": "TVA", "size_q": Vector2i(3, 2), "color": "a8794a", "mount": "surface", "variants": V_MADEIRA, "cats": ["sala", "quarto", "bar"]},
	"radio_antigo": {"name": "Rádio antigo", "tag": "RAD", "size_q": Vector2i(2, 1), "color": "a8794a", "mount": "surface", "variants": V_MADEIRA, "cats": ["sala", "quarto", "cozinha"]},
	"trofeu_urso": {"name": "Cabeça de urso", "tag": "URSO", "size_q": Vector2i(3, 2), "color": "9a6b45", "mount": "wall", "y": 0.8, "cats": ["sala", "bar"]},
	"estante_aberta": {"name": "Estante aberta", "tag": "ESTA", "size": Vector2i(1, 1), "color": "a8794a", "variants": V_MADEIRA, "cats": ["sala", "quarto", "escritorio"]},
	"estante_baixa": {"name": "Estante baixa", "tag": "ESTB", "size": Vector2i(1, 1), "color": "a8794a", "top": 0.62, "variants": V_MADEIRA, "cats": ["sala", "quarto", "escola"]},
	"mesa_vidro": {"name": "Mesa de vidro", "tag": "MVID", "size": Vector2i(2, 1), "color": "c7ccd2", "top": 0.76, "table": true, "variants": V_METAL, "cats": ["sala", "escritorio"]},
	"mesa_centro_vidro": {"name": "Mesa de centro de vidro", "tag": "MCV", "size": Vector2i(2, 1), "color": "c7ccd2", "top": 0.41, "table": true, "variants": V_METAL, "cats": ["sala"]},
	"mesa_rustica": {"name": "Mesa rústica", "tag": "MRUS", "size": Vector2i(2, 2), "color": "9a6238", "top": 0.76, "table": true, "variants": V_MADEIRA, "cats": ["sala", "cozinha", "externa"]},
	"mesa_hexagonal": {"name": "Mesa hexagonal", "tag": "MHEX", "size": Vector2i(2, 2), "color": "a8794a", "top": 0.76, "table": true, "variants": V_MADEIRA, "cats": ["sala", "cozinha"]},
	"banco_estofado": {"name": "Banco estofado", "tag": "BEST", "size": Vector2i(1, 1), "color": "d9574a", "tuck": true, "variants": V_TECIDO, "cats": ["sala", "cozinha"]},
	"cadeira_redonda": {"name": "Cadeira de encosto redondo", "tag": "CADR", "size": Vector2i(1, 1), "color": "a8794a", "tuck": true, "variants": V_MADEIRA, "cats": ["sala", "cozinha", "restaurante"]},
	"sofa_canto": {"name": "Sofá de canto", "tag": "SOFC", "size": Vector2i(2, 2), "color": "6f9a8a", "variants": V_TECIDO, "cats": ["sala"]},
	"sofa_moderno": {"name": "Sofá moderno", "tag": "SOFM", "size": Vector2i(2, 1), "color": "4f7fd0", "variants": V_TECIDO, "cats": ["sala", "escritorio"]},
	"luminaria_coluna": {"name": "Luminária de coluna", "tag": "LUMC", "size_q": Vector2i(2, 2), "color": "f4e3b1", "light": {"part": 0, "range": 5.0, "energy": 1.0}, "variants": V_CUPULA, "cats": ["sala", "quarto"]},
	"caixa_papelao": {"name": "Caixa de papelão", "tag": "CXP", "size_q": Vector2i(2, 2), "color": "d3a572", "cats": ["sala", "quarto", "garagem"]},
	"caixa_aberta": {"name": "Caixa de papelão aberta", "tag": "CXA", "size_q": Vector2i(3, 2), "color": "d3a572", "cats": ["sala", "quarto", "garagem"]},
	"tapete_retangular": {"name": "Tapete retangular", "tag": "TAPR", "size": Vector2i(3, 2), "color": "d9574a", "mount": "rug", "variants": V_TAPETE, "cats": ["sala", "quarto"]},
	"cabideiro_parede": {"name": "Cabideiro de parede", "tag": "CABP", "size_q": Vector2i(4, 1), "color": "a8794a", "mount": "wall", "y": 0.9, "variants": V_MADEIRA, "cats": ["sala", "quarto"]},
	"pendente_cubo": {"name": "Pendente cubo", "tag": "PCUB", "size_q": Vector2i(2, 2), "color": "f4e3b1", "mount": "ceiling", "hang": 0.28, "light": {"part": 0, "range": 5.0, "energy": 1.0}, "variants": V_CUPULA, "cats": ["teto"]},
	# quarto
	"criado_pes": {"name": "Criado-mudo com pés", "tag": "CRIP", "size": Vector2i(1, 1), "color": "a77b4d", "top": 0.5, "variants": V_MADEIRA, "cats": ["quarto"]},
	"banco_pe_cama": {"name": "Banco pé de cama", "tag": "BPC", "size": Vector2i(2, 1), "color": "d98ca3", "variants": V_TECIDO, "cats": ["quarto", "sala"]},
	"mala": {"name": "Mala de viagem", "tag": "MALA", "size_q": Vector2i(2, 1), "color": "c98b5a", "variants": V_TECIDO, "cats": ["quarto"]},
	# banheiro
	"pia_quadrada": {"name": "Pia quadrada", "tag": "PIAQ", "size": Vector2i(1, 1), "color": "f2f4f6", "cats": ["banheiro"]},
	"box_redondo": {"name": "Box redondo", "tag": "BOXR", "size": Vector2i(1, 1), "color": "cfe6ee", "cats": ["banheiro"]},
	"vaso_moderno": {"name": "Vaso quadrado", "tag": "WCQ", "size": Vector2i(1, 1), "color": "f2f4f6", "cats": ["banheiro"]},
	"secadora": {"name": "Secadora", "tag": "SEC", "size": Vector2i(1, 1), "color": "f2f4f6", "top": 0.9, "variants": V_ELETRO, "cats": ["banheiro"]},
	"lava_seca": {"name": "Lavadora e secadora", "tag": "LSEC", "size": Vector2i(1, 1), "color": "f2f4f6", "variants": V_ELETRO, "cats": ["banheiro"]},
	# cozinha
	"geladeira_duplex": {"name": "Geladeira de duas portas", "tag": "GELD", "size_q": Vector2i(6, 4), "color": "cfd6dd", "variants": V_ELETRO, "cats": ["cozinha"]},
	"geladeira_embutida": {"name": "Geladeira embutida", "tag": "GELE", "size": Vector2i(1, 1), "color": "c9b48a", "variants": V_MADEIRA, "cats": ["cozinha"]},
	"frigobar": {"name": "Frigobar", "tag": "FRIG", "size": Vector2i(1, 1), "color": "f2f4f6", "top": 0.96, "variants": V_ELETRO, "cats": ["cozinha", "quarto", "escritorio"]},
	"fogao_eletrico": {"name": "Fogão elétrico", "tag": "FOGE", "size": Vector2i(1, 1), "color": "cfd6dd", "variants": V_ELETRO, "cats": ["cozinha"]},
	"coifa_moderna": {"name": "Coifa", "tag": "COIF", "size_q": Vector2i(4, 2), "color": "9aa3ad", "mount": "wall", "y": 1.15, "variants": V_ELETRO, "cats": ["cozinha"]},
	"balcao_gaveta": {"name": "Balcão com gaveta", "tag": "BALG", "size": Vector2i(1, 1), "color": "d9d4c7", "top": 0.845, "table": true, "variants": V_BANCADA, "cats": ["cozinha"]},
	"balcao_canto": {"name": "Balcão de canto", "tag": "BALC", "size": Vector2i(1, 1), "color": "d9d4c7", "top": 0.845, "table": true, "variants": V_BANCADA, "cats": ["cozinha"]},
	"balcao_curvo": {"name": "Balcão de ponta curva", "tag": "BALR", "size": Vector2i(1, 1), "color": "d9d4c7", "top": 0.845, "table": true, "variants": V_BANCADA, "cats": ["cozinha"]},
	"armario_parede_baixo": {"name": "Armário de parede baixo", "tag": "ARPB", "size_q": Vector2i(4, 2), "color": "d9d4c7", "mount": "wall", "y": 1.15, "variants": V_MADEIRA, "cats": ["cozinha"]},
	"prateleira_canto": {"name": "Prateleira de ponta", "tag": "PRCT", "size_q": Vector2i(2, 2), "color": "d9d4c7", "mount": "wall", "y": 1.0, "variants": V_MADEIRA, "cats": ["cozinha"]},
	"panela": {"name": "Panela de ensopado", "tag": "PAN", "size_q": Vector2i(2, 2), "color": "6d728a", "mount": "surface", "cats": ["cozinha", "restaurante"]},
	"frigideira": {"name": "Frigideira", "tag": "FRI", "size_q": Vector2i(2, 2), "color": "6d728a", "mount": "surface", "cats": ["cozinha", "restaurante"]},
	"facas": {"name": "Bloco de facas", "tag": "FAC", "size_q": Vector2i(1, 1), "color": "a8794a", "mount": "surface", "cats": ["cozinha"]},
	"bolo_aniversario": {"name": "Bolo de aniversário", "tag": "BOLO", "size_q": Vector2i(2, 2), "color": "f0a9c4", "mount": "surface", "cats": ["cozinha", "restaurante"]},
	"torta": {"name": "Torta", "tag": "TORT", "size_q": Vector2i(2, 2), "color": "d98a4a", "mount": "surface", "cats": ["cozinha", "restaurante"]},
	"rosquinhas": {"name": "Prato de rosquinhas", "tag": "ROSQ", "size_q": Vector2i(2, 2), "color": "f0a9c4", "mount": "surface", "cats": ["cozinha", "restaurante"]},
	"tabua_queijos": {"name": "Tábua de queijos", "tag": "QUEI", "size_q": Vector2i(2, 1), "color": "f1c40f", "mount": "surface", "cats": ["cozinha", "restaurante", "bar"]},
	"hamburguer": {"name": "Hambúrguer", "tag": "HAMB", "size_q": Vector2i(1, 1), "color": "d98a4a", "mount": "surface", "cats": ["cozinha", "restaurante", "bar"]},
	"batata_frita": {"name": "Batata frita", "tag": "FRIT", "size_q": Vector2i(1, 1), "color": "e74c3c", "mount": "surface", "cats": ["cozinha", "restaurante", "bar"]},
	"salada": {"name": "Salada", "tag": "SAL", "size_q": Vector2i(2, 2), "color": "7cb342", "mount": "surface", "cats": ["cozinha", "restaurante"]},
	"peru": {"name": "Peru assado", "tag": "PERU", "size_q": Vector2i(2, 2), "color": "a0603a", "mount": "surface", "cats": ["cozinha", "restaurante", "natal"]},
	"sorvete": {"name": "Taça de sorvete", "tag": "SORV", "size_q": Vector2i(1, 1), "color": "f8bbd0", "mount": "surface", "cats": ["cozinha", "restaurante"]},
	"cafe": {"name": "Xícara de café", "tag": "CAFE", "size_q": Vector2i(1, 1), "color": "f4f1ea", "mount": "surface", "cats": ["cozinha", "escritorio", "restaurante"]},
	"melancia": {"name": "Melancia", "tag": "MELA", "size_q": Vector2i(2, 2), "color": "3f8f5a", "mount": "surface", "cats": ["cozinha"]},
	"abobora": {"name": "Abóbora", "tag": "ABOB", "size_q": Vector2i(2, 2), "color": "e67e22", "mount": "surface", "cats": ["cozinha", "jardim"]},
	# lazer
	"mesa_ar": {"name": "Air hockey", "tag": "AIRH", "size": Vector2i(1, 2), "color": "b04fd0", "cats": ["lazer"]},
	"pinball": {"name": "Pinball", "tag": "PINB", "size_q": Vector2i(4, 5), "color": "4f7fd0", "cats": ["lazer", "bar"]},
	"maquina_garra": {"name": "Máquina de garra", "tag": "GARR", "size": Vector2i(1, 1), "color": "e0604a", "cats": ["lazer"]},
	"maquina_danca": {"name": "Máquina de dança", "tag": "DANC", "size_q": Vector2i(4, 6), "color": "b04fd0", "cats": ["lazer"]},
	"basquete_arcade": {"name": "Basquete de fliperama", "tag": "BASQ", "size_q": Vector2i(4, 6), "color": "4f7fd0", "cats": ["lazer"]},
	"maquina_refri": {"name": "Máquina de refrigerante", "tag": "REFR", "size": Vector2i(1, 1), "color": "e0604a", "cats": ["lazer", "escola", "escritorio"]},
	"skate": {"name": "Skate", "tag": "SKAT", "size_q": Vector2i(1, 3), "color": "3b3b40", "cats": ["lazer", "garagem"]},
	"patinete": {"name": "Patinete", "tag": "PATI", "size_q": Vector2i(2, 4), "color": "5f75cb", "cats": ["lazer", "garagem"]},
	"barraca": {"name": "Barraca de acampamento", "tag": "BARR", "size": Vector2i(2, 2), "color": "4f7fd0", "variants": V_GUARDASOL, "cats": ["lazer", "externa"]},
	"alvo_arco": {"name": "Alvo de arco e flecha", "tag": "ARCO", "size": Vector2i(1, 1), "color": "e74c3c", "cats": ["lazer", "externa"]},
	# jardim
	"pinheiro": {"name": "Pinheiro", "tag": "PINH", "size": Vector2i(2, 2), "color": "3f8f6a", "cats": ["jardim", "externa"]},
	"capim": {"name": "Tufo de capim", "tag": "CAPI", "size_q": Vector2i(2, 2), "color": "7aa84f", "cats": ["jardim"]},
	"samambaia": {"name": "Samambaia do mato", "tag": "SAMB", "size": Vector2i(1, 1), "color": "4f8f3f", "cats": ["jardim"]},
	"flores_campo": {"name": "Flores do campo", "tag": "FLCA", "size_q": Vector2i(3, 3), "color": "6f9f45", "cats": ["jardim"]},
	"ponte_madeira": {"name": "Ponte de madeira", "tag": "PONT", "size": Vector2i(2, 4), "color": "9a6b3f", "cats": ["jardim", "externa"]},
	"cabana": {"name": "Cabana de toras", "tag": "CABA", "size": Vector2i(5, 4), "color": "8a5a32", "cats": ["externa"]},
	"lenha": {"name": "Pilha de lenha", "tag": "LENH", "size": Vector2i(2, 1), "color": "8a5a32", "cats": ["externa"]},
	"toco_machado": {"name": "Toco com machado", "tag": "TOCO", "size": Vector2i(1, 1), "color": "7a5434", "cats": ["externa", "jardim"]},
	"poco": {"name": "Poço de pedra", "tag": "POCO", "size": Vector2i(2, 2), "color": "9a968c", "cats": ["externa", "jardim"]},
	"placa_trilha": {"name": "Placa de trilha", "tag": "PLAC", "size": Vector2i(1, 1), "color": "a8794a", "cats": ["externa", "jardim"]},
	"fardos_feno": {"name": "Fardos de feno", "tag": "FENO", "size": Vector2i(2, 2), "color": "e2c06a", "cats": ["externa"]},
	"espantalho": {"name": "Espantalho", "tag": "ESPA", "size": Vector2i(1, 1), "color": "c0504d", "cats": ["jardim", "externa"]},
	"cesta_macas": {"name": "Cesta de maçãs", "tag": "CMAC", "size_q": Vector2i(3, 3), "color": "b08a5a", "cats": ["jardim", "cozinha"]},
	"cerca_rustica": {"name": "Cerca rústica", "tag": "CERU", "size": Vector2i(3, 1), "color": "8a6a46", "cats": ["jardim", "externa"]},
	"cerejeira": {"name": "Cerejeira", "tag": "CERE", "size": Vector2i(2, 2), "color": "f4a6c0", "cats": ["jardim", "externa"]},
	"salgueiro": {"name": "Salgueiro-chorão", "tag": "SALG", "size": Vector2i(2, 2), "color": "6f9a4a", "cats": ["jardim", "externa"]},
	"girassol": {"name": "Girassóis", "tag": "GIRA", "size_q": Vector2i(2, 2), "color": "f4c430", "cats": ["jardim"]},
	"lavanda": {"name": "Lavanda", "tag": "LAVA", "size": Vector2i(1, 1), "color": "9b7fd1", "cats": ["jardim"]},
	"juncos": {"name": "Juncos", "tag": "JUNC", "size": Vector2i(1, 1), "color": "6b8f3a", "cats": ["jardim", "piscina"]},
	"vitoria_regia": {"name": "Vitória-régia", "tag": "VITR", "size": Vector2i(1, 1), "color": "4f9a58", "cats": ["jardim", "piscina"]},
	"cogumelos": {"name": "Cogumelos", "tag": "COGU", "size_q": Vector2i(2, 2), "color": "d9483b", "cats": ["jardim"]},
	"folhas_secas": {"name": "Monte de folhas", "tag": "FOLS", "size": Vector2i(1, 1), "color": "c65a2e", "cats": ["jardim", "externa"]},
	"cacto": {"name": "Cacto florido", "tag": "CACT", "size": Vector2i(1, 1), "color": "5a9a5a", "cats": ["jardim", "externa"]},
	"pier": {"name": "Píer de madeira", "tag": "PIER", "size": Vector2i(2, 4), "color": "a8794a", "cats": ["externa", "piscina"]},
	"barquinho": {"name": "Barco a remo", "tag": "BARC", "size": Vector2i(1, 2), "color": "8a5a2b", "cats": ["externa", "piscina"]},
	"arco_ruina": {"name": "Arco em ruína", "tag": "ARCR", "size": Vector2i(3, 1), "color": "a39e93", "cats": ["jardim", "externa"]},
	"muro_ruina": {"name": "Muro em ruína", "tag": "MURR", "size": Vector2i(3, 1), "color": "a39e93", "cats": ["jardim", "externa"]},
	"lanterna_pedra": {"name": "Lanterna de pedra", "tag": "LANP", "size_q": Vector2i(3, 3), "color": "9a968c", "cats": ["jardim", "externa"]},
	"moinho": {"name": "Moinho de vento", "tag": "MOIN", "size": Vector2i(3, 3), "color": "f1e4c8", "cats": ["externa"]},
	"poste_antigo": {"name": "Poste antigo", "tag": "POSA", "size": Vector2i(1, 1), "color": "2b2d33", "cats": ["externa"]},
	"barraca_cafe": {"name": "Quiosque de café", "tag": "QCAF", "size": Vector2i(2, 2), "color": "c0504d", "cats": ["externa", "restaurante"]},
	"rocha": {"name": "Rocha com musgo", "tag": "ROCH", "size": Vector2i(2, 2), "color": "8e9399", "cats": ["jardim", "externa"]},
	"tronco": {"name": "Tronco caído", "tag": "TRON", "size": Vector2i(2, 1), "color": "6b5440", "cats": ["jardim", "externa"]},
	"canteiro_flores": {"name": "Canteiro de flores", "tag": "FLOR", "size": Vector2i(1, 1), "color": "5f75cb", "cats": ["jardim", "externa"]},
	"lixeira_praca": {"name": "Lixeira de praça", "tag": "LIXP", "size_q": Vector2i(2, 2), "color": "339c74", "cats": ["jardim", "externa"]},
	"barril": {"name": "Barril de madeira", "tag": "BRL", "size_q": Vector2i(3, 3), "color": "b3653a", "cats": ["jardim", "externa", "bar"]},
	# --- kit de lojas e rua (cenário entre prédios) ---
	"mesa_cafe": {"name": "Mesinha de café", "tag": "MCAF", "size_q": Vector2i(3, 3), "color": "eeeae2", "top": 0.74, "table": true, "variants": V_TAMPO, "cats": ["comercio", "restaurante", "externa"]},
	"cadeira_cafe": {"name": "Cadeira de café trançada", "tag": "CCAF", "size_q": Vector2i(3, 3), "color": "2e5a8a", "tuck": true, "variants": V_PALHINHA, "cats": ["comercio", "restaurante", "externa"]},
	"ombrelone": {"name": "Ombrelone de café", "tag": "OMBR", "size_q": Vector2i(2, 2), "color": "2f6b4a", "tuck": true, "variants": V_TOLDO, "cats": ["comercio", "externa", "restaurante"]},
	"banca_flores": {"name": "Banca de flores", "tag": "BFLO", "size": Vector2i(2, 1), "color": "9a7048", "variants": V_MADEIRA, "cats": ["comercio", "jardim"]},
	"banca_frutas": {"name": "Banca de frutas", "tag": "BFRU", "size": Vector2i(2, 1), "color": "8a6a46", "variants": V_MADEIRA, "cats": ["comercio"]},
	"caixotes_feira": {"name": "Caixotes de feira", "tag": "CXFE", "size": Vector2i(1, 1), "color": "b08a5a", "cats": ["comercio", "externa", "cozinha"]},
	"carrinho_livros": {"name": "Carrinho de livros", "tag": "CLIV", "size_q": Vector2i(4, 2), "color": "6b4a2b", "variants": V_MADEIRA, "cats": ["comercio", "sala"]},
	"hidrante": {"name": "Hidrante", "tag": "HIDR", "size_q": Vector2i(2, 2), "color": "c0392b", "variants": V_HIDRANTE, "cats": ["comercio", "externa"]},
	"balizador": {"name": "Balizador de calçada", "tag": "BALI", "size_q": Vector2i(1, 1), "color": "2b2d33", "variants": V_METAL, "cats": ["comercio", "externa"]},
	"bicicletario": {"name": "Bicicletário", "tag": "BICI", "size": Vector2i(2, 1), "color": "8d939b", "variants": V_METAL, "cats": ["comercio", "externa", "garagem"]},
	"floreira_calcada": {"name": "Floreira de calçada", "tag": "FLCA2", "size": Vector2i(2, 1), "color": "c9c2b4", "variants": V_FLOREIRA, "cats": ["comercio", "externa", "jardim"]},
	"oliveira_vaso": {"name": "Oliveira em vaso", "tag": "OLIV", "size": Vector2i(1, 1), "color": "b5654a", "variants": V_FLOREIRA, "cats": ["comercio", "jardim", "externa", "sala"]},
	"topiaria": {"name": "Topiária em vaso", "tag": "TOPI", "size_q": Vector2i(2, 2), "color": "e8e4da", "variants": V_FLOREIRA, "cats": ["comercio", "jardim", "externa"]},
	"banca_jornal": {"name": "Banca de jornal", "tag": "BJOR", "size": Vector2i(2, 2), "color": "2f6b4a", "variants": V_TOLDO, "cats": ["comercio", "externa"]},
	"relogio_rua": {"name": "Relógio de rua", "tag": "RRUA", "size": Vector2i(1, 1), "color": "2b2d33", "variants": V_METAL, "cats": ["comercio", "externa", "jardim"]},
	"caixa_postal": {"name": "Caixa de correio de rua", "tag": "CPOS", "size_q": Vector2i(2, 2), "color": "e0b23a", "variants": V_HIDRANTE, "cats": ["comercio", "externa"]},
	"aquecedor_externo": {"name": "Aquecedor de varanda", "tag": "AQUE", "size_q": Vector2i(2, 2), "color": "5a6068", "light": {"part": 0, "range": 4.0, "energy": 0.9, "color": "ff9a4a"}, "variants": V_METAL, "cats": ["comercio", "restaurante", "externa"]},
	"divisoria_cafe": {"name": "Cerquinha de varanda", "tag": "DCAF", "size": Vector2i(2, 1), "color": "2f6b4a", "variants": V_TOLDO, "cats": ["comercio", "restaurante", "externa"]},
	"cardapio_pedestal": {"name": "Cardápio de pé", "tag": "CPED", "size_q": Vector2i(2, 2), "color": "6b2a2e", "light": {"part": 0, "range": 2.5, "energy": 0.6}, "variants": V_FACHADA, "cats": ["comercio", "restaurante", "bar"]},
	"expositor_paes": {"name": "Expositor de pães", "tag": "EPAO", "size": Vector2i(2, 1), "color": "a8794a", "variants": V_MADEIRA, "cats": ["comercio", "restaurante", "cozinha"]},
	"balcao_loja": {"name": "Balcão de loja", "tag": "BLOJ", "size": Vector2i(2, 1), "color": "6b4a2b", "top": 0.86, "table": true, "variants": V_MADEIRA, "cats": ["comercio", "restaurante", "bar"]},
	"estante_mercearia": {"name": "Estante de mercearia", "tag": "EMER", "size": Vector2i(2, 1), "color": "a8794a", "variants": V_MADEIRA, "cats": ["comercio", "cozinha"]},
	"arara_roupas": {"name": "Arara de roupas", "tag": "ARAR", "size": Vector2i(2, 1), "color": "c7ccd2", "cats": ["comercio", "quarto"]},
	"manequim": {"name": "Manequim", "tag": "MANE", "size_q": Vector2i(2, 2), "color": "c0504d", "variants": V_TECIDO, "cats": ["comercio", "quarto"]},
	"carrinho_sorvete": {"name": "Carrinho de sorvete", "tag": "CSOR", "size": Vector2i(2, 1), "color": "d9708a", "variants": V_TOLDO, "cats": ["comercio", "externa", "lazer"]},
	# na parede
	"toldo": {"name": "Toldo listrado", "tag": "TOLD", "size_q": Vector2i(4, 2), "color": "2f6b4a", "mount": "wall", "walls": ["wall", "high_wall", "janela", "porta"], "y": 1.28, "variants": V_TOLDO, "cats": ["comercio", "externa"]},
	"toldo_largo": {"name": "Toldo listrado largo", "tag": "TOL2", "size_q": Vector2i(8, 2), "color": "b23a3a", "mount": "wall", "walls": ["wall", "high_wall", "janela", "porta"], "y": 1.28, "variants": V_TOLDO, "cats": ["comercio", "externa"]},
	"letreiro_toldo": {"name": "Fachada com letreiro e toldo", "tag": "FACH", "size_q": Vector2i(8, 2), "color": "2f6b4a", "mount": "wall", "walls": ["wall", "high_wall", "janela", "porta"], "y": 1.0, "variants": V_TOLDO, "cats": ["comercio"]},
	"letreiro_loja": {"name": "Letreiro de loja", "tag": "LETR", "size_q": Vector2i(8, 1), "color": "2f5a44", "mount": "wall", "walls": ["wall", "high_wall", "janela", "porta"], "y": 1.2, "light": {"part": 0, "range": 3.5, "energy": 0.8}, "variants": V_FACHADA, "cats": ["comercio", "bar", "restaurante"]},
	"placa_cafe": {"name": "Placa de café", "tag": "PCAF", "size_q": Vector2i(2, 1), "color": "6b2a2e", "mount": "wall", "y": 1.05, "variants": V_FACHADA, "cats": ["comercio", "restaurante"]},
	"placa_padaria": {"name": "Placa de padaria", "tag": "PPAD", "size_q": Vector2i(2, 1), "color": "8a5a2b", "mount": "wall", "y": 1.05, "variants": V_FACHADA, "cats": ["comercio", "restaurante"]},
	"placa_flores": {"name": "Placa de floricultura", "tag": "PFLO", "size_q": Vector2i(2, 1), "color": "2f5a44", "mount": "wall", "y": 1.05, "variants": V_FACHADA, "cats": ["comercio", "jardim"]},
	"floreira_janela": {"name": "Floreira de janela", "tag": "FJAN", "size_q": Vector2i(4, 1), "color": "e04a4a", "mount": "wall", "walls": ["wall", "high_wall", "janela"], "y": 0.38, "variants": V_FLOR, "cats": ["comercio", "jardim", "externa"]},
	"lampiao_parede": {"name": "Lampião de parede", "tag": "LAMP", "size_q": Vector2i(2, 1), "color": "2b2d33", "mount": "wall", "y": 1.0, "light": {"part": 0, "range": 4.5, "energy": 1.0, "color": "ffd9a0"}, "variants": V_METAL, "cats": ["comercio", "externa"]},
	"condensadora": {"name": "Ar-condicionado externo", "tag": "COND", "size_q": Vector2i(3, 2), "color": "eeeae2", "mount": "wall", "y": 0.85, "cats": ["comercio", "externa"]},
	"sacada_ferro": {"name": "Sacada de ferro", "tag": "SACA", "size_q": Vector2i(4, 2), "color": "2b2d33", "mount": "wall", "walls": ["wall", "high_wall", "janela"], "y": 0.0, "variants": V_METAL, "cats": ["comercio", "externa"]},
	"cardapio_parede": {"name": "Cardápio de parede", "tag": "CPAR", "size_q": Vector2i(3, 1), "color": "6b4a2b", "mount": "wall", "y": 0.5, "variants": V_MADEIRA, "cats": ["comercio", "restaurante", "bar", "cozinha"]},
	"relogio_bandeira": {"name": "Relógio de fachada", "tag": "RFAC", "size_q": Vector2i(2, 1), "color": "2b2d33", "mount": "wall", "y": 1.15, "variants": V_METAL, "cats": ["comercio"]},
	"vaso_pendurado": {"name": "Vaso pendurado", "tag": "VPEN", "size_q": Vector2i(2, 1), "color": "b5654a", "mount": "wall", "y": 0.85, "variants": V_FLOREIRA, "cats": ["comercio", "jardim", "externa"]},
	"poste_barbearia": {"name": "Poste de barbearia", "tag": "PBAR2", "size_q": Vector2i(1, 1), "color": "c0392b", "mount": "wall", "y": 0.7, "cats": ["comercio"]},
	# Natal (presentes e enfeites)
	"arvore_natal": {"name": "Árvore de Natal", "tag": "ARVN", "size": Vector2i(1, 1), "color": "339c74", "cats": ["natal", "sala"]},
	"presentes": {"name": "Pilha de presentes", "tag": "PRES", "size": Vector2i(1, 1), "color": "d9574a", "cats": ["natal", "sala"]},
	"boneco_neve": {"name": "Boneco de neve", "tag": "NEVE", "size": Vector2i(1, 1), "color": "f4f6f8", "cats": ["natal", "externa"]},
	"rena": {"name": "Rena", "tag": "RENA", "size_q": Vector2i(2, 4), "color": "c3704d", "cats": ["natal", "externa"]},
	"treno": {"name": "Trenó", "tag": "TREN", "size_q": Vector2i(3, 6), "color": "c3704d", "cats": ["natal", "externa"]},
	"guirlanda": {"name": "Guirlanda", "tag": "GUIR", "size_q": Vector2i(2, 1), "color": "339c74", "mount": "wall", "y": 0.75, "cats": ["natal", "sala"]},
	"meias_natal": {"name": "Meias de Natal", "tag": "MEIA", "size_q": Vector2i(4, 1), "color": "d9574a", "mount": "wall", "y": 0.7, "cats": ["natal", "sala"]},
	"pisca_pisca": {"name": "Pisca-pisca", "tag": "PISC", "size_q": Vector2i(8, 1), "color": "ffd24a", "mount": "wall", "y": 1.2, "light": {"part": 0, "range": 4.0, "energy": 0.8, "color": "ffd9a0"}, "cats": ["natal", "sala", "quarto"]},
	"quebra_nozes": {"name": "Quebra-nozes", "tag": "QNOZ", "size_q": Vector2i(1, 1), "color": "d9574a", "mount": "surface", "cats": ["natal", "sala"]},
	# cortinas (Quaternius): do varão no alto da parede até o chão; ficam na frente da janela
	"cortina": {"name": "Cortina", "tag": "CORT", "size_q": Vector2i(4, 1), "color": "c9b79a", "mount": "wall", "y": 0.0, "walls": ["wall", "high_wall", "janela"], "variants": V_TECIDO, "cats": ["sala", "quarto"]},
	"cortina_dupla": {"name": "Cortina dupla", "tag": "COR2", "size_q": Vector2i(8, 1), "color": "c9b79a", "mount": "wall", "y": 0.0, "walls": ["wall", "high_wall", "janela"], "variants": V_TECIDO, "cats": ["sala", "quarto"]},
}


## Estilos (filtro da busca). Um item pode ter mais de um estilo; quem não está aqui
## não aparece em nenhum filtro de estilo. Para adicionar: inclua o id na lista do item.
## O id é o do móvel, porta/janela, telhado, família de piso/chão ou pintura.
const STYLES := [["moderno", "Moderno"], ["classico", "Clássico"], ["rustico", "Rústico"], ["industrial", "Industrial"], ["tropical", "Tropical"], ["infantil", "Infantil"], ["retro", "Retrô"]]
const ITEM_STYLES := {
	"tv_antiga": ["retro"],
	"radio_antigo": ["retro"],
	"trofeu_urso": ["rustico"],
	"estante_aberta": ["rustico"],
	"estante_baixa": ["rustico"],
	"mesa_vidro": ["moderno"],
	"mesa_centro_vidro": ["moderno"],
	"mesa_rustica": ["rustico"],
	"mesa_hexagonal": ["moderno"],
	"banco_estofado": ["classico"],
	"cadeira_redonda": ["classico"],
	"sofa_canto": ["moderno"],
	"sofa_moderno": ["moderno"],
	"luminaria_coluna": ["moderno"],
	"tapete_retangular": ["classico"],
	"cabideiro_parede": ["rustico"],
	"pendente_cubo": ["moderno"],
	"criado_pes": ["classico"],
	"banco_pe_cama": ["classico"],
	"mala": ["retro"],
	"pia_quadrada": ["moderno"],
	"box_redondo": ["moderno"],
	"vaso_moderno": ["moderno"],
	"lava_seca": ["moderno"],
	"geladeira_duplex": ["moderno"],
	"geladeira_embutida": ["classico"],
	"frigobar": ["retro"],
	"fogao_eletrico": ["moderno"],
	"coifa_moderna": ["moderno"],
	"bolo_aniversario": ["infantil"],
	"tabua_queijos": ["rustico"],
	"sorvete": ["infantil"],
	"melancia": ["tropical"],
	"abobora": ["rustico"],
	"mesa_ar": ["retro"],
	"pinball": ["retro"],
	"maquina_garra": ["infantil"],
	"maquina_danca": ["retro"],
	"basquete_arcade": ["infantil"],
	"maquina_refri": ["retro"],
	"skate": ["infantil"],
	"patinete": ["infantil"],
	"barraca": ["rustico"],
	"alvo_arco": ["rustico"],
	"pinheiro": ["rustico"],
	"capim": ["rustico"], "samambaia": ["rustico"], "flores_campo": ["rustico"], "ponte_madeira": ["rustico"], "cabana": ["rustico"],
	"lenha": ["rustico"], "toco_machado": ["rustico"], "poco": ["rustico"], "placa_trilha": ["rustico"], "fardos_feno": ["rustico"],
	"espantalho": ["rustico"], "cesta_macas": ["rustico"], "cerca_rustica": ["rustico"],
	"cerejeira": ["classico"], "salgueiro": ["rustico"], "girassol": ["rustico"], "lavanda": ["rustico"], "juncos": ["rustico"],
	"vitoria_regia": ["tropical"], "cogumelos": ["rustico"], "folhas_secas": ["rustico"], "cacto": ["tropical"], "pier": ["rustico"], "barquinho": ["rustico"],
	"arco_ruina": ["classico"], "muro_ruina": ["classico"], "lanterna_pedra": ["classico"], "moinho": ["rustico"], "poste_antigo": ["classico"],
	"barraca_cafe": ["retro"], "rocha": ["rustico"], "tronco": ["rustico"],
	"barril": ["rustico"],
	"mesa_cafe": ["classico", "retro"], "cadeira_cafe": ["classico", "retro"], "ombrelone": ["classico"], "banca_flores": ["rustico"],
	"banca_frutas": ["rustico"], "caixotes_feira": ["rustico"], "carrinho_livros": ["retro"], "hidrante": ["industrial"], "balizador": ["classico"],
	"bicicletario": ["industrial", "moderno"], "floreira_calcada": ["moderno"], "oliveira_vaso": ["classico", "rustico"], "topiaria": ["classico"],
	"banca_jornal": ["retro"], "relogio_rua": ["classico"], "caixa_postal": ["retro"], "aquecedor_externo": ["industrial"], "divisoria_cafe": ["classico"],
	"cardapio_pedestal": ["classico"], "expositor_paes": ["rustico"], "balcao_loja": ["classico", "retro"], "estante_mercearia": ["rustico", "retro"],
	"arara_roupas": ["industrial"], "manequim": ["retro"], "carrinho_sorvete": ["retro", "infantil"], "toldo": ["classico", "retro"], "toldo_largo": ["classico", "retro"],
	"letreiro_toldo": ["classico", "retro"], "letreiro_loja": ["classico"], "placa_cafe": ["classico"], "placa_padaria": ["classico"], "placa_flores": ["classico"],
	"floreira_janela": ["classico", "rustico"], "lampiao_parede": ["classico"], "condensadora": ["moderno"], "sacada_ferro": ["classico"],
	"cardapio_parede": ["rustico", "retro"], "relogio_bandeira": ["classico"], "vaso_pendurado": ["rustico"], "poste_barbearia": ["retro"],
	"door_shop": ["classico", "retro"], "window_shop": ["classico", "retro"], "window_small": ["classico", "rustico"], "window_arched": ["classico"],
	"arvore_natal": ["infantil"],
	"presentes": ["infantil"],
	"boneco_neve": ["infantil"],
	"rena": ["infantil"],
	"treno": ["rustico"],
	"guirlanda": ["classico"],
	"meias_natal": ["classico"],
	"pisca_pisca": ["infantil"],
	"quebra_nozes": ["classico"],
	"plafon": ["moderno"],
	"spot_teto": ["moderno"],
	"trilho_spots": ["moderno", "industrial"],
	"painel_led": ["moderno"],
	"lampada_fio": ["industrial"],
	"pendente": ["moderno", "retro"],
	"pendente_trio": ["moderno", "industrial"],
	"pendente_palha": ["rustico", "tropical"],
	"lanterna_papel": ["infantil"],
	"lustre": ["classico"],
	"lustre_moderno": ["moderno"],
	"lustre_roda": ["rustico"],
	"ventilador_teto": ["tropical", "classico"],
	"globo_discoteca": ["retro"],
	"escada_l": ["classico"],
	"escada_u": ["classico"],
	"escada_larga": ["classico"],
	"escada_moderna": ["moderno"],
	"escada_caracol": ["industrial", "moderno"],
	"door_opening": ["moderno", "industrial"],
	"door_archway": ["classico", "rustico"],
	"rodape": ["classico", "moderno"],
	"friso": ["classico", "retro"],
	"moldura": ["classico"],
	"coluna": ["moderno"],
	"coluna_redonda": ["moderno", "classico"],
	"coluna_classica": ["classico"],
	"coluna_madeira": ["rustico"],
	"sofa_l": ["moderno"],
	"poltrona_moderna": ["moderno"],
	"mesa_lateral": ["moderno"],
	"aparador": ["moderno"],
	"tv_parede": ["moderno"],
	"tv_parede_grande": ["moderno"],
	"rack": ["moderno"],
	"sofa3": ["moderno"],
	"cama_casal": ["moderno"],
	"ilha": ["moderno"],
	"cooktop": ["moderno"],
	"airfryer": ["moderno"],
	"micro_ondas": ["moderno"],
	"lava_loucas": ["moderno"],
	"cafeteira": ["moderno"],
	"gabinete_banheiro": ["moderno"],
	"armario_espelho": ["moderno"],
	"box": ["moderno"],
	"chuveiro": ["moderno"],
	"hidromassagem": ["moderno", "tropical"],
	"espelho_grande": ["moderno"],
	"notebook": ["moderno"],
	"computador": ["moderno"],
	"videogame": ["moderno"],
	"som_torre": ["moderno"],
	"esteira": ["moderno"],
	"musculacao": ["moderno"],
	"luminaria": ["moderno"],
	"tv_mesa": ["moderno"],
	"poltrona_reclinavel": ["moderno"],
	"mesa_escritorio_l": ["moderno"],
	"cadeira_escritorio": ["moderno"],
	"estacao_trabalho": ["moderno"],
	"mesa_reuniao": ["moderno"],
	"esportivo": ["moderno"],
	"suv": ["moderno"],
	"geladeira": ["moderno"],
	"cama_redonda": ["moderno", "infantil"],
	"puff": ["moderno", "infantil"],
	"ventilador": ["moderno"],
	"frigobar_gourmet": ["moderno"],
	"bancada_gourmet": ["moderno"],
	"bancada_gourmet_dupla": ["moderno"],
	"pia_gourmet": ["moderno"],
	"guarda_sol": ["moderno", "tropical"],
	"porcelanato": ["moderno"],
	"pastilha": ["moderno", "tropical"],
	"carpete": ["moderno", "infantil"],
	"cimento_q": ["moderno", "industrial"],
	"metro": ["moderno", "industrial", "retro"],
	"tinta": ["moderno"],
	"door_modern": ["moderno", "industrial"],
	"door_glass": ["moderno"],
	"window_slim": ["moderno", "industrial"],
	"window_tall": ["moderno"],
	"roof_flat": ["moderno", "industrial"],
	"piano": ["classico"],
	"lareira": ["classico", "rustico"],
	"relogio_pendulo": ["classico"],
	"cama_dossel": ["classico"],
	"banheira_vitoriana": ["classico", "retro"],
	"penteadeira": ["classico"],
	"comoda": ["classico"],
	"criado": ["classico"],
	"guarda_roupa": ["classico"],
	"poltrona": ["classico", "retro"],
	"mesa_redonda": ["classico"],
	"mesa_jantar": ["classico"],
	"quadro": ["classico"],
	"espelho": ["classico"],
	"estante": ["classico"],
	"carro_antigo": ["classico", "retro"],
	"mesa_xadrez": ["classico"],
	"cabideiro": ["classico"],
	"arandela": ["classico"],
	"canto_alemao": ["classico", "rustico"],
	"adega_vinho": ["classico"],
	"aquario": ["classico"],
	"globo": ["classico"],
	"fonte": ["classico"],
	"marmore": ["classico"],
	"taco": ["classico"],
	"ladrilho": ["classico", "retro"],
	"portuguesa": ["classico", "tropical"],
	"listras": ["classico", "infantil", "retro"],
	"poa": ["classico", "infantil", "retro"],
	"door_panel": ["classico"],
	"door_arch": ["classico"],
	"window_colonial": ["classico"],
	"window_shutters": ["classico", "rustico"],
	"window_round": ["classico", "retro"],
	"roof_hip": ["classico"],
	"roof_mansard": ["classico"],
	"roof_shed": ["moderno", "rustico"],
	"roof_curved": ["moderno", "industrial"],
	"mesa": ["rustico"],
	"mesa_piquenique": ["rustico"],
	"churrasqueira": ["rustico"],
	"churrasqueira_grande": ["rustico"],
	"forno_pizza": ["rustico"],
	"varal": ["rustico"],
	"banco_jardim": ["rustico"],
	"casinha_cachorro": ["rustico"],
	"estufa": ["rustico"],
	"barril_chope": ["rustico", "industrial"],
	"balcao": ["rustico"],
	"armario": ["rustico"],
	"cadeira": ["rustico"],
	"escrivaninha": ["rustico"],
	"ofuro": ["rustico", "tropical"],
	"cavalete": ["rustico"],
	"bicicleta": ["rustico"],
	"picape": ["rustico"],
	"madeira": ["rustico"],
	"ceramica": ["rustico"],
	"deck": ["rustico", "tropical"],
	"pedra": ["rustico", "tropical"],
	"cascalho": ["rustico"],
	"terra": ["rustico"],
	"brita": ["rustico"],
	"tijolo": ["rustico", "industrial"],
	"pedra_p": ["rustico"],
	"ripado": ["rustico"],
	"door_barn": ["rustico"],
	"door_rustic": ["rustico"],
	"fence": ["rustico"],
	"gate": ["rustico"],
	"hedge": ["rustico", "tropical"],
	"roof_gable": ["rustico"],
	"roof_gable_side": ["rustico"],
	"fogao_industrial": ["industrial"],
	"bancada_inox": ["industrial"],
	"coifa_inox": ["industrial"],
	"arquivo": ["industrial"],
	"armario_pastas": ["industrial"],
	"chopeira": ["industrial"],
	"prateleira_bar": ["industrial"],
	"balcao_bar": ["industrial"],
	"banqueta_bar": ["industrial"],
	"banqueta": ["industrial"],
	"mesa_bistro": ["industrial", "retro"],
	"cadeira_bistro": ["industrial", "retro"],
	"letreiro_neon": ["industrial", "retro"],
	"impressora": ["industrial"],
	"fragmentadora": ["industrial"],
	"bebedouro": ["industrial"],
	"bebedouro_galao": ["industrial"],
	"armario_escolar": ["industrial"],
	"caixa_registradora": ["industrial"],
	"van": ["industrial"],
	"moto": ["industrial"],
	"cimento": ["industrial"],
	"calcada": ["industrial"],
	"high_wall": ["industrial"],
	"planta": ["tropical"],
	"arvore": ["tropical"],
	"arbusto": ["tropical"],
	"coqueiro": ["tropical"],
	"bananeira": ["tropical"],
	"mangueira": ["tropical"],
	"laranjeira": ["tropical"],
	"limoeiro": ["tropical"],
	"jabuticabeira": ["tropical"],
	"macieira": ["tropical"],
	"abacaxizeiro": ["tropical"],
	"morangueiro": ["tropical"],
	"tomateiro": ["tropical"],
	"pimenteira": ["tropical"],
	"hera": ["tropical"],
	"buganvilia": ["tropical"],
	"trepadeira_vaso": ["tropical"],
	"vaso_pequeno": ["tropical"],
	"espreguicadeira": ["tropical"],
	"pedras": ["tropical"],
	"cachoeira_piscina": ["tropical"],
	"boia_colchao": ["tropical"],
	"boia_anel": ["tropical"],
	"rede_volei": ["tropical"],
	"calopsita": ["tropical"],
	"gaiola_calopsita": ["tropical"],
	"poleiro_calopsita": ["tropical"],
	"fruteira": ["tropical"],
	"grama": ["tropical"],
	"areia": ["tropical"],
	"atermica": ["tropical"],
	"piscina": ["tropical"],
	"mesa_infantil": ["infantil"],
	"casa_bonecas": ["infantil"],
	"berco": ["infantil"],
	"beliche": ["infantil"],
	"caixa_brinquedos": ["infantil"],
	"estante_infantil": ["infantil"],
	"cartaz_alfabeto": ["infantil"],
	"escorregador": ["infantil"],
	"balanco": ["infantil"],
	"boia_flamingo": ["infantil"],
	"flamingo_jardim": ["infantil"],
	"gnomo": ["infantil"],
	"carteira_escolar": ["infantil"],
	"lousa": ["infantil"],
	"mochila": ["infantil"],
	"brinquedo_cachorro": ["infantil"],
	"bola_futebol": ["infantil"],
	"gol": ["infantil"],
	"cesta_basquete": ["infantil"],
	"mapa_mundi": ["infantil"],
	"jukebox": ["retro"],
	"fliperama": ["retro"],
	"telefone": ["retro"],
	"som": ["retro"],
	"relogio": ["retro"],
	"tv": ["retro"],
	"vitrine_doces": ["retro"],
	"sinuca": ["retro"],
	"alvo_dardos": ["retro"],
	"azulejo": ["retro"],
	"azulejo_p": ["retro"],
	"cortina": ["classico", "moderno"],
	"cortina_dupla": ["classico", "moderno"],
}


## Tamanho do móvel em tiles (pode ser fracionado nos itens pequenos).
static func size_tiles(type: String) -> Vector2:
	var d: Dictionary = OBJECTS[type]
	if d.has("size_q"):
		return Vector2(d["size_q"]) / 4.0 # size_q é sempre em 1/4 de tile
	return Vector2(d["size"])


## Camada do móvel: "floor", "rug", "wall", "surface" ou "ceiling".
static func mount(type: String) -> String:
	return OBJECTS[type].get("mount", "floor")


## Cores da ferramenta Pintar móvel (além de qualquer outra, no seletor).
const V_TINT := [["Branco", "f4f1ea", ""], ["Cinza", "8d939b", ""], ["Preto", "2b2b2e", ""], ["Madeira clara", "c9a574", ""], ["Madeira escura", "6b4a2b", ""],
	["Vermelho", "b5382f", ""], ["Laranja", "dd7f35", ""], ["Amarelo", "e8c14a", ""], ["Verde", "4f8f5b", ""], ["Azul", "3f74ad", ""], ["Roxo", "7d5aa6", ""], ["Rosa", "e39ab4", ""]]
## Cores das luzes; a primeira devolve a cor de fábrica do objeto.
const V_LIGHT := [["Original", "ffd29a", ""], ["Quente", "ffb765", ""], ["Neutra", "fff0d8", ""], ["Fria", "cfe4ff", ""], ["Vermelha", "ff4a3d", ""],
	["Laranja", "ff8a2a", ""], ["Verde", "58e07a", ""], ["Azul", "4a8cff", ""], ["Roxa", "a86bff", ""], ["Rosa", "ff6fbf", ""]]
const LIGHT_POWERS := [["Apagada", 0.0], ["Fraca", 0.5], ["Normal", 1.0], ["Forte", 1.7]]
const SEASONS := [["verao", "Verão"], ["outono", "Outono"], ["inverno", "Inverno"], ["primavera", "Primavera"]]
const WEATHERS := [["limpo", "Céu limpo"], ["nublado", "Nublado"], ["chuva", "Chuva"], ["neve", "Neve"], ["neblina", "Neblina"]]
## Plantas que mudam com a estação (as tropicais só ganham neve, não ficam amarelas).
const SEASON_PLANTS := ["arvore", "arbusto", "salgueiro", "laranjeira", "macieira", "mangueira", "limoeiro", "jabuticabeira", "hera", "buganvilia",
	"morangueiro", "tomateiro", "pimenteira", "abacaxizeiro", "bananeira", "coqueiro"]
const TROPICAL := ["abacaxizeiro", "bananeira", "coqueiro"]


static func is_light(type: String) -> bool:
	return OBJECTS[type].has("light")


## Telhados (ferramenta de arrastar um retângulo). Cor escolhida nas amostras.
const V_TELHA := [["Cinza", "4f5560", ""], ["Marrom", "6b5545", ""], ["Verde", "3d6b4a", ""], ["Azul", "3d5a6b", ""],
	["Preto", "2b2b2e", ""], ["Terracota", "c06a45", ""]]
## pitch/eave = inclinação (graus) e beiral (tiles) com que o estilo começa; turn = pode girar (R).
const ROOF_STYLES := {
	"roof_gable": {"name": "Telhado duas águas", "color": "a8473a", "pitch": 30.0, "eave": 0.5, "turn": true, "variants": V_TELHA},
	"roof_gable_side": {"name": "Duas águas (de lado)", "color": "a8473a", "pitch": 30.0, "eave": 0.5, "turn": true, "variants": V_TELHA},
	"roof_hip": {"name": "Telhado quatro águas", "color": "6b5545", "pitch": 28.0, "eave": 0.3, "variants": V_TELHA},
	"roof_shed": {"name": "Meia água", "color": "c06a45", "pitch": 15.0, "eave": 0.4, "turn": true, "variants": V_TELHA},
	"roof_mansard": {"name": "Mansarda", "color": "4f5560", "pitch": 20.0, "eave": 0.3, "variants": V_TELHA},
	"roof_curved": {"name": "Telhado curvo", "color": "3d5a6b", "pitch": 25.0, "eave": 0.3, "turn": true, "variants": V_TELHA},
	"roof_flat": {"name": "Laje", "color": "d6d6d2", "pitch": 0.0, "eave": 0.2, "variants": [["Grafite", "4f5560", ""], ["Areia", "e8dcc4", ""], ["Branca", "f2efe8", ""]]},
}


## Desenho da telha (SurfaceTex) e cor do acabamento da borda ("" = a da telha, mais escura).
const ROOF_TEX := [["t_colonial", "Colonial"], ["t_plana", "Plana"], ["t_metal", "Metálica"], ["t_palha", "Palha"], ["t_lisa", "Lisa"]]
const ROOF_TRIMS := [["f4f1ea", "Branca"], ["8a5a2b", "Madeira"], ["4f5560", "Cinza"], ["2b2b2e", "Preta"], ["", "Cor da telha"]]
const ROOF_PITCH_MIN := 5.0
const ROOF_PITCH_MAX := 60.0
const ROOF_EAVE_MAX := 1.0


static func roof_variants(style: String) -> Array:
	var d: Dictionary = ROOF_STYLES.get(style, {})
	if d.is_empty():
		return []
	var out: Array = [["Padrão", d["color"], ""]]
	out.append_array(d["variants"])
	return out


## Tipo da aresta sem a cor: "door_glass:2" -> "door_glass".
static func wall_base(id: String) -> String:
	return id.get_slice(":", 0)


## Portas/janelas que se juntam com a vizinha igual (mesmo estilo e cor) numa abertura só:
## janelas viram uma janela comprida e duas portas viram porta dupla. A redonda e a de
## celeiro ficam sempre separadas.
static func wall_links(base: String) -> bool:
	return (base.begins_with("door") or base.begins_with("window")) and not base in ["window_round", "door_barn", "window_small", "window_arched"]


## Cores de um estilo de porta/janela: [[nome, cor, ""], ...]; a 0 é a padrão.
static func wall_variants(base: String) -> Array:
	var d: Dictionary = WALLS.get(base, {})
	if not d.has("variants"):
		return []
	var out: Array = [["Padrão", d["color"], ""]]
	out.append_array(d["variants"])
	return out


## Cor de uma aresta (com a variação escolhida).
static func wall_color(id: String) -> Color:
	var vs := wall_variants(wall_base(id))
	if vs.is_empty():
		return Color.WHITE
	var v := int(id.get_slice(":", 1)) if ":" in id else 0
	return Color(vs[clampi(v, 0, vs.size() - 1)][1])


## O piso é água de piscina? (qualquer variação da família "piscina")
static func is_pool(id: String) -> bool:
	return id == "piscina" or id.begins_with("piscina:")


## Variações de cor de um móvel: [[nome, cor principal, cor de detalhe], ...]; a 0 é a original.
static func variants(type: String) -> Array:
	var d: Dictionary = OBJECTS[type]
	var out: Array = [["Padrão", d["color"], ""]]
	out.append_array(d.get("variants", []))
	return out
