# Construtor de Casas (Godot 4)

## Como abrir
1. Instale a Godot 4.2 ou mais nova (versão padrão, não a .NET): https://godotengine.org/download
2. Abra a Godot, clique em **Importar**, escolha o arquivo `project.godot` desta pasta.
3. Espere o editor terminar de carregar e aperte **F5**.

## Controles
- Clique esquerdo (arrastando): pinta com a ferramenta escolhida
- Clique direito: apaga (móvel, depois parede, depois piso)
- R: gira o móvel
- Ctrl+Z / Ctrl+Y: desfazer / refazer

## Organização
- `scripts/catalog.gd`   lista de pisos, paredes e móveis (adicione itens aqui)
- `scripts/build_data.gd` dados da construção, regras e salvar/carregar (sem desenho)
- `scripts/grid_view.gd`  desenho na tela (troque aqui por sprites ou isométrico)
- `scripts/palette.gd`    painel de ferramentas
- `scripts/history.gd`    desfazer/refazer
- `scripts/main.gd`       liga tudo e trata o mouse/teclado

A separação dados / visual / interface é de propósito: dá pra trocar o visual sem mexer nas regras.
