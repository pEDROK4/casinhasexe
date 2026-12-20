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

## A tela
- **Esquerda**: ferramentas (mover, copiar, pintar móvel, luzes, demolir).
- **Direita**: andar em edição, telhado e paredes.
- **Em cima**: menu e desfazer de um lado; hora, estação, tempo, foto, som e ajuda (?) do outro.
- **Embaixo**: catálogo, com busca e filtros. Tab esconde e mostra.
- Ao escolher um item, um cartão mostra as cores, as opções e como usar. Ele sai da frente enquanto você arrasta.

## Andares e telhado
- A coluna da direita (ou PgUp / PgDn) vai do térreo ao 3º andar.
- **Escada** (aba Construir) liga um andar ao de cima; o piso de cima fica com o vão.
- **Telhados** (aba Construir): duas águas, quatro águas, meia água, mansarda, curvo e laje. Botão "Telhado" (ou T) mostra/esconde.
  - Arraste um retângulo em cima das paredes, ou use **Cobrir a casa** para cobrir sozinho o que está fechado no andar.
  - Puxe a borda de um telhado pronto para mudar o tamanho. Telhados que se cruzam se encaixam.
  - Clique num telhado pronto aplica nele o estilo, a cor e os ajustes do painel. Botão direito tira.
  - Painel: telha (5 desenhos), inclinação (9/0), beiral, borda e giro (R). Com o cursor em cima de um telhado, 9/0 e R mudam só ele.
  - Shift começa um telhado novo em cima da borda de outro.

## Mover (H)
O cartão da ferramenta tem três modos; apertar H de novo passa para o próximo.
- **Móveis**: arraste um móvel. Arrastar no vazio ou Shift+clique seleciona vários, que andam, giram (R), sobem (9/0),
  são copiados (Ctrl) e apagados (Delete) juntos.
- **Cômodo**: leva o cômodo inteiro, com paredes, piso, pintura, teto, móveis e o telhado só dele. Ctrl copia. Cômodo com escada não sai do lugar.
- **Parede**: empurra ou puxa uma parede reta. Portas, quadros, pintura, piso e teto acompanham. Ela para ao encostar em móvel ou em outra parede.

## Teto e luzes de teto
- Todo cômodo fechado tem teto branco. **Teto** (aba Pintura) muda a cor, põe forro de madeira ou deixa aberto. Botão direito volta ao branco.
- O teto aparece de dentro: câmera baixa com as paredes altas, ou modo foto. De cima ele só aparece com a ferramenta Teto na mão.
- **Luzes de teto** (aba Móveis): precisam de teto, telhado ou andar em cima (Alt ignora). 9 desce as de fio. Cor e força na ferramenta Luzes.
- **Guarnição** (aba Pintura): moldura em volta de portas e janelas.

## Cômodos prontos, cores e luzes
- **Cômodos** (aba própria): quarto, banheiro, cozinha e sala prontos. Clique constrói, R gira. Encostar numa parede pronta aproveita a parede.
- **Guardar um cômodo meu** (aba Cômodos): clique num cômodo fechado para guardar paredes, pisos, pinturas e móveis (escadas não vão).
  Os seus ficam em `Documentos/Construtor de Casas/Cômodos` e servem em qualquer casa.
- **Pintar móvel** (K): pinta só a parte clicada. Botão direito volta à cor original. O conta-gotas (I) copia as cores.
- **Luzes** (L): cor e força de cada luz (9/0 muda a força). Shift+clique aplica em todas do andar; botão direito volta ao original.

## Estação, tempo e fotos
- No botão da hora, em cima à direita: primavera, verão, outono ou inverno, e céu limpo, nublado, chuva, neve ou neblina. Não muda a casa salva.
- **Modo foto** (F): formatos, filtros, lente e grade. Espaço tira a foto, Esc sai. As fotos vão para `Documentos/Construtor de Casas/Fotos`.

## Configurações
No menu inicial (ou em Menu, durante o jogo): **Configurações**. Ficam salvas para as próximas vezes.
- **Tela**: janela ou tela cheia, resolução da janela (inclusive ultrawide 21:9 e 32:9), tamanho da
  interface, VSync e limite de quadros. Em tela ultrawide a cena se abre para os lados, sem faixas pretas.
- **Desempenho**: resolução da cena 3D, bordas suaves, sombras, luz de preenchimento, quantas lâmpadas
  acendem ao mesmo tempo, carros e pedestres, pássaros.
- **Som**: volume geral, efeitos e som de fundo. **Câmera**: velocidade no teclado.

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
- `scripts/palette.gd`    interface: catálogo, ferramentas e painéis
- `scripts/ui_theme.gd`   cores, letras e formas da interface (mude o visual aqui)
- `scripts/ui_icons.gd`   ícones da interface
- `scripts/surface_tex.gd` materiais de pisos, paredes e telhas (cor do catálogo + imagem)
- `textures/`             imagens das texturas, com relevo (créditos em `textures/CREDITOS.txt`)
- `models/`               modelos dos móveis que não são mais de caixas (créditos em `models/CREDITOS.txt`)
- `tools/make_models.py`  refaz os modelos a partir dos kits do Kenney (não é preciso para jogar)
- `tools/make_textures.py` refaz as texturas a partir dos materiais originais (não é preciso para jogar)
- `fonts/`                Nunito e Fredoka (licença livre OFL)
- `scripts/history.gd`    desfazer/refazer
- `scripts/main.gd`       liga tudo e trata o mouse/teclado
- `scripts/scenery.gd`    vizinhança em volta (lotes, estilos de casa, cercas, quintais)
- `scripts/traffic.gd`    carros e pedestres passando na rua (desenhados no 3D)
- `scripts/start_menu.gd` menu inicial
- `scripts/settings_menu.gd` tela de Configurações; `scripts/game_settings.gd` guarda e aplica cada uma
- `scripts/save_menu.gd`  janela de salvar/carregar (pasta padrão e miniaturas)
- `scripts/house_files.gd` gravação segura, cópia anterior e salvamento automático
- `scripts/room_kit.gd`   cômodos prontos (guardar, girar, colocar e os que vêm com o jogo)
- `scripts/room_edit.gd`  mover um cômodo inteiro e empurrar paredes (só dados)
- `scripts/photo_mode.gd` modo foto
- `scripts/confirm_box.gd` janelinha de pergunta ("Salvar antes de continuar?")

A separação dados / visual / interface é de propósito: dá pra trocar o visual sem mexer nas regras.
