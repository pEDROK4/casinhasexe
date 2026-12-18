class_name UiIcons
extends RefCounted
## Ícones da interface: traços arredondados em SVG (tela de 24 x 24), desenhados em branco.
## Quem usa dá a cor (o tema nos botões, `modulate` nas imagens).

const PATHS := {
	"menu": "M4 7h16M4 12h16M4 17h16",
	"gear": "M12 18.500a6.500 6.500 0 1 0 0-13 6.500 6.500 0 0 0 0 13zM12 14.500a2.500 2.500 0 1 0 0-5 2.500 2.500 0 0 0 0 5zM12 2.500v3M12 18.500v3M2.500 12h3M18.500 12h3M5.300 5.300l2.100 2.100M16.600 16.600l2.100 2.100M5.300 18.700l2.100-2.100M16.600 7.400l2.100-2.100",
	"undo": "M9 14L4 9l5-5M4 9h10a6 6 0 0 1 0 12h-3",
	"redo": "M15 14l5-5-5-5M20 9H10a6 6 0 0 0 0 12h3",
	"camera": "M4 8h3l2-3h6l2 3h3a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V9a1 1 0 0 1 1-1zM12 17.5a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7z",
	"sound": "M4 9.5v5h3.5L12 19V5L7.500 9.500zM15.500 9a4.500 4.500 0 0 1 0 6M18 6.500a8 8 0 0 1 0 11",
	"mute": "M4 9.5v5h3.5L12 19V5L7.500 9.500zM16 9.500l5 5M21 9.500l-5 5",
	"help": "M8.500 9a3.500 3.500 0 1 1 5 3.200c-1 .5-1.500 1.200-1.500 2.300M12 18.500v.1",
	"sun": "M12 16.500a4.500 4.500 0 1 0 0-9 4.500 4.500 0 0 0 0 9zM12 2v2M12 20v2M2 12h2M20 12h2M5 5l1.400 1.400M17.600 17.600L19 19M5 19l1.400-1.400M17.600 6.400L19 5",
	"moon": "M20 14.500A8.500 8.500 0 0 1 9.500 4 8.500 8.500 0 1 0 20 14.500z",
	"flower": "M12 14.200a2.200 2.200 0 1 0 0-4.400 2.200 2.200 0 0 0 0 4.400zM9.300 8.300a3.300 3.300 0 1 1 5.400 0M15.700 9.300a3.300 3.300 0 1 1 0 5.400M14.700 15.700a3.300 3.300 0 1 1-5.400 0M8.300 14.700a3.300 3.300 0 1 1 0-5.400",
	"leaf": "M5 19C4 10 9 4 20 4c0 11-6 16-15 15zM5 19l8-8",
	"snow": "M12 3v18M4.200 7.500l15.600 9M19.800 7.500l-15.600 9M9.500 4.500L12 7l2.500-2.500M9.500 19.500L12 17l2.500 2.500",
	"cloud": "M7 18a4 4 0 0 1-.5-8 5.500 5.500 0 0 1 10.700-1A4.500 4.500 0 0 1 17 18z",
	"rain": "M7 14a4 4 0 0 1-.5-8A5.500 5.500 0 0 1 17 5.500 4.300 4.300 0 0 1 17 14zM8 17.500l-1 3M12.500 17.500l-1 3M17 17.500l-1 3",
	"fog": "M5 8h11M19 8h1M4 12h2M9 12h11M5 16h9M17 16h2",
	"roof": "M3 12l9-8 9 8M6 10v10h12V10",
	"walls_0": "M4 5h16v14H4zM4 10h16M4 14.500h16M10 5v5M14 10v4.500M10 14.500V19",
	"walls_1": "M4 5h6v5h4v5h6v4H4zM4 14.500h10",
	"walls_2": "M4 15h16v4H4zM10 15v4M15 15v4",
	"search": "M11 18a7 7 0 1 0 0-14 7 7 0 0 0 0 14zM16 16l5 5",
	"filter": "M4 7h9M17 7h3M4 17h3M11 17h9M15 9a2 2 0 1 0 0-4 2 2 0 0 0 0 4zM9 19a2 2 0 1 0 0-4 2 2 0 0 0 0 4z",
	"down": "M6 9.500l6 6 6-6",
	"up": "M6 14.500l6-6 6 6",
	"right": "M9.500 6l6 6-6 6",
	"close": "M6.500 6.500l11 11M17.500 6.500l-11 11",
	"plus": "M12 5v14M5 12h14",
	"minus": "M5 12h14",
	"check": "M5 12.500l4.500 4.500L19 7.500",
	"save": "M5 4h11l3 3v13H5zM8 4v5h7V4M8 20v-6h8v6",
	"folder": "M3 6a1 1 0 0 1 1-1h5l2 3h9a1 1 0 0 1 1 1v9a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1z",
	"trash": "M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13M10 11v5M14 11v5",
	"exit": "M14 4H6v16h8M11 12h10M17.500 8.500L21 12l-3.500 3.500",
	"home": "M3.500 11.500L12 4l8.500 7.500M6 9.500V20h12V9.500M10 20v-5.500h4V20",
	"life": "M4 12a8 8 0 1 0 2.500-5.800L4 8.500M4 4v4.500h4.500M12 8v4.500l3 2",
	"play": "M8 5.500v13l10.500-6.500z",
	"pause": "M8.500 6v12M15.500 6v12",
	"rotate": "M19.500 13a7.500 7.500 0 1 1-2-6l2.500 2.500M20 4.500v5h-5",
	"move": "M12 3v18M3 12h18M9 6l3-3 3 3M9 18l3 3 3-3M6 9l-3 3 3 3M18 9l3 3-3 3",
	"copy": "M9 9h11v11H9zM5 15H4V4h11v1",
	"pick": "M13 8l3 3M4 20l1-4 9-9 3 3-9 9zM14.500 5.500l1.700-1.700a2.700 2.700 0 0 1 4 4L18.500 9.500z",
	"tint": "M20 4c-5 2-9 6-10.500 9l1.500 1.500C14 13 18 9 20 4zM8.500 14.500c-2 0-3 1.500-3 3 0 1-1 2-2 2 3 1.500 7 .5 7-3z",
	"lamp": "M8.500 4h7l3 9h-13zM12 13v7M8 20h8",
	"erase": "M13 6l5 5M4 20l8.500-8.500M10.500 8.500l5-5 5.500 5.500-5 5z",
	"build": "M4 20V9l8-5 8 5v11zM10 20v-6h4v6",
	"paint": "M5 4h13v5H5zM18 6.500h2.500V12H12v3M10.500 15h3v6h-3z",
	"ground": "M12 21v-7M12 14c-5 0-7-3-6-6 1 0 1-4 6-5 5 1 5 5 6 5 1 3-1 6-6 6zM5 21h14",
	"floor": "M4 4h7v7H4zM13 4h7v7h-7zM4 13h7v7H4zM13 13h7v7h-7z",
	"sofa": "M6 11V8a2 2 0 0 1 2-2h8a2 2 0 0 1 2 2v3M4 11a2 2 0 0 1 2 2v1h12v-1a2 2 0 1 1 3 1.700V18H3v-3.300A2 2 0 0 1 4 11zM5.500 18v2M18.500 18v2",
	"rooms": "M4 4h16v16H4zM4 12h6M14 12h6M12 4v5M12 15v5",
}
## Desenhos cheios, sem traço.
const SOLID := {
	"dot": "<circle cx='12' cy='12' r='8'/>",
	"knob": "<circle cx='12' cy='12' r='9' fill='#fffaf0'/><circle cx='12' cy='12' r='6.500' fill='#d4754f'/>",
	"blank": "",
}

static var _cache := {}


static func tex(name: String, size := 20) -> Texture2D:
	var key := "%s@%d" % [name, size]
	if not _cache.has(key):
		var body: String = SOLID[name] if SOLID.has(name) else "<path d='%s'/>" % PATHS[name]
		var style := "fill='white'" if SOLID.has(name) else "fill='none' stroke='white' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'"
		var img := Image.new()
		# desenhado no dobro do tamanho: continua nítido com a janela ampliada
		img.load_svg_from_string("<svg xmlns='http://www.w3.org/2000/svg' width='24' height='24' viewBox='0 0 24 24'><g %s>%s</g></svg>" % [style, body], size * 2 / 24.0)
		img.generate_mipmaps()
		var t := ImageTexture.create_from_image(img)
		t.set_size_override(Vector2i(size, size))
		_cache[key] = t
	return _cache[key]


## Imagem solta, já na cor.
static func rect(name: String, size: int, color: Color) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex(name, size)
	r.custom_minimum_size = Vector2(size, size)
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.modulate = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
