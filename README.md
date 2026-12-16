# Construtor de Casas (Godot 4)

## Como abrir
1. Instale a Godot 4.2 ou mais nova (versão padrão, não a .NET): https://godotengine.org/download
2. Abra a Godot, clique em **Importar**, escolha o arquivo `project.godot` desta pasta.
3. Espere o editor terminar de carregar e aperte **F5**.

## Salvar e carregar
As casas ficam todas em **Documentos/Construtor de Casas** (cada uma é um `.json` com uma
miniatura `.png` do lado). Salvar (Ctrl+S) e Carregar (Ctrl+O) abrem a janela do próprio jogo,
que lista só as casas dessa pasta.

- Sair, abrir outra casa ou começar um terreno novo pergunta antes se há mudanças não salvas.
- Salvar por cima guarda a versão anterior em `<nome>.bak`. Se o `.json` estragar, o jogo abre essa cópia.
- A casa não salva é guardada à parte a cada 30 segundos e ao trocar de janela. Se o jogo fechar do nada, o menu inicial
  mostra **Recuperar casa não salva**.

## Andares e telhado
- O seletor de andar no topo (ou PgUp / PgDn) vai do porão ao 3º andar.
- **Escada** (aba Estrutura) liga um andar ao de cima; o piso de cima fica com o vão.
- **Telhados** (aba Estrutura): duas águas, quatro águas, meia água, mansarda, curvo e laje. Botão "Telhado" (ou T) mostra/esconde.
  - Arraste um retângulo em cima das paredes, ou use **Cobrir a casa** para cobrir sozinho o que está fechado no andar.
  - Puxe a borda de um telhado pronto para mudar o tamanho. Telhados que se cruzam se encaixam.
  - Clique num telhado pronto aplica nele o estilo, a cor e os ajustes do painel. Botão direito tira.
  - Painel: telha (5 desenhos), inclinação (9/0), beiral, borda e giro (R). Com o cursor em cima de um telhado, 9/0 e R mudam só ele.
  - Shift começa um telhado novo em cima da borda de outro.

## Controles
- Clique esquerdo (arrastando): pinta com a ferramenta escolhida
- Clique direito: apaga (móvel, depois parede, depois piso)
- R: gira o móvel
- Alt com um móvel: colocação livre (sobrepõe e atravessa parede). Traçando parede: segure Alt ao
  soltar para ela passar pelos móveis
- Ctrl+Z / Ctrl+Y: desfazer / refazer

## Organização
- `scripts/catalog.gd`   lista de pisos, paredes e móveis (adicione itens aqui)
- `scripts/roof_mesh.gd` formas dos telhados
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
- `scripts/house_files.gd` gravação segura, cópia anterior e salvamento automático
- `scripts/confirm_box.gd` janelinha de pergunta ("Salvar antes de continuar?")

A separação dados / visual / interface é de propósito: dá pra trocar o visual sem mexer nas regras.
