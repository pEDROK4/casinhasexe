# Construtor de Casas (Godot 4)

## Como abrir
1. Instale a Godot 4.2 ou mais nova (versão padrão, não a .NET): https://godotengine.org/download
2. Abra a Godot, clique em **Importar**, escolha o arquivo `project.godot` desta pasta.
3. Espere o editor terminar de carregar e aperte **F5**.

## Salvar e carregar
As casas ficam todas em **Documentos/Construtor de Casas** (cada uma é um `.json` com uma
miniatura `.png` do lado). Salvar (Ctrl+S) e Carregar (Ctrl+O) abrem a janela do próprio jogo,
que lista só as casas dessa pasta.

## Andares e telhado
- Botões **Térreo / 1º andar** no topo (ou PgUp / PgDn) trocam o andar em edição.
- **Escada** (aba Estrutura) liga o térreo ao 1º andar; o piso de cima fica com o vão.
- **Telhados** (aba Estrutura): arraste um retângulo em cima das paredes. Botão "Telhado" (ou T) mostra/esconde.

## Controles
- Clique esquerdo (arrastando): pinta com a ferramenta escolhida
- Clique direito: apaga (móvel, depois parede, depois piso)
- R: gira o móvel
- Ctrl+Z / Ctrl+Y: desfazer / refazer

## Organização
- `scripts/catalog.gd`   lista de pisos, paredes e móveis (adicione itens aqui)
- `scripts/build_data.gd` dados da construção, regras e salvar/carregar (sem desenho)
- `scripts/view3d.gd`     visão 3D (o jogo todo é em 3D)
- `scripts/tool_preview.gd` estado do cursor e das prévias da ferramenta (o 3D desenha)
- `scripts/palette.gd`    painel de ferramentas
- `scripts/history.gd`    desfazer/refazer
- `scripts/main.gd`       liga tudo e trata o mouse/teclado
- `scripts/scenery.gd`    vizinhança em volta (lotes, estilos de casa, cercas, quintais)
- `scripts/traffic.gd`    carros e pedestres passando na rua (desenhados no 3D)
- `scripts/start_menu.gd` menu inicial
- `scripts/save_menu.gd`  janela de salvar/carregar (pasta padrão e miniaturas)

A separação dados / visual / interface é de propósito: dá pra trocar o visual sem mexer nas regras.
