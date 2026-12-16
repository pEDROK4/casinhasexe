class_name ToolPreview
extends RefCounted
## Estado do cursor e das prévias da ferramenta atual. O main.gd preenche, e o
## View3D lê em update_cursor() para desenhar os fantasmas e destaques no 3D.

var hover := Vector2i(-1, -1)
var show_grid := true                    # a grade só aparece com piso, chão ou parede selecionado
var hover_edge := Vector3i(-1, -1, -1)
var preview_edges: Array = []            # trecho de parede em traçado (Vector3i)
var preview_blocked := {}                # os trechos dele que não podem ser construídos (em vermelho)
var preview_rect := Rect2i()             # retângulo de piso em traçado (em células); tamanho 0 = nenhum
var selected: Array = []                 # móveis selecionados (Mover)
var preview_group: Array = []            # vários móveis na mão: [tipo, variação, posição no 3D, cabe?]
var preview_strip: Array = []            # faixa que o cômodo ganha ou perde ao puxar a parede
var preview_kit := {}                    # cômodo pronto em prévia (RoomKit), já girado
var preview_kit_at := Vector2i.ZERO
var preview_kit_ok := true
var preview_lift := 0.0                  # altura da grade e do retângulo (telhado: no topo das paredes)
var preview_roof := {}                   # telhado em traçado (fantasma)
var roof_handles: Array = []             # bordas do telhado sob o cursor: [ponta a, ponta b, vai puxar?]
var hover_vertex := Vector2i(-1, -1)     # canto da grade sob o cursor (ferramenta de parede)
var preview_type := ""
var preview_pos := Vector2i.ZERO         # em 1/SUB de tile
var preview_rot := 0
var preview_var := 0                     # variação de cor do móvel em prévia
var preview_dy := 0.0                    # altura ajustada do móvel em prévia (9/0)
var preview_cells: Array = []            # células destacadas (piso: preencher cômodo)
var preview_tris: Array = []             # triângulos destacados (Vector3i(x, y, triângulo)), nas células cortadas
var hover_object := -1                   # móvel destacado (o que Demolir/Mover/Conta-gotas vai pegar)
var hover_parts: Array = []              # só estas peças dele (Pintar móvel); vazio = o móvel inteiro
var hover_face: Array = []               # [parede, lado] destacado; lado -1 = a parede inteira
var hover_color := Color(0.25, 0.55, 1.0)
var preview_bad := false                 # prévia em vermelho (vai apagar/demolir)
