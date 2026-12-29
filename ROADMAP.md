# Roadmap: rumo ao modo construção do The Sims

Comparação com o modo construção do The Sims 4. Ordem = impacto para quem gosta de
construir e decorar ÷ esforço. Marque `[x]` conforme for ficando pronto.

## 📍 Onde paramos (28/12/2026)
Catálogo com **391/391 itens (100%)** com modelo `.json` próprio em `models/` — **0 itens em caixas** e **0 pendentes** em `scripts/models.gd`!

### Feito em 28/12
- **Todos os 30 itens antigos em caixas + todos os 40 itens do kit *Lojas e rua* (70 no total)** foram convertidos para modelos `.json` V2 low-poly em `tools/make_models.py` e `models/*.json`. Agora 100% dos 391 itens do `Catalog.OBJECTS` usam malha própria em `models/`.

### Feito antes (17–20/12)
- **Bairro renovado** (`f090886`): mata e dois anéis de morros no horizonte (brancos no inverno), névoa que acompanha o zoom, câmera limitada ao bairro, vizinhos encostados no terreno com cerca e quintais vivos, padaria e café na rua da frente.
- **Cenários prontos — base + Clareira de outono** (`e6e04f0`): menu com 15 cartões (foto nos prontos; "em breve" nos demais), tamanho/chão/estação/tempo/hora fixos por cenário, save guarda o cenário (antigos abrem no bairro), partículas vivas, **31 modelos novos** de natureza e campo (`cerejeira`, `salgueiro`, `girassol`, `lavanda`, `pier`, `moinho`, `cabana`, `poco`, `ponte_madeira`, `espantalho`...), pintura **Toras de madeira** (`w_toras`), **Porta rústica**, empena acompanhando a pintura externa e correção de foco ao clicar fora da busca.
- **Clareira polida** (`4f5acaa`): luz própria por cenário, relevo em volta do lote (shader), rio e trilhas curvos, serras em três camadas, sombras de contato falsas, folhas caindo girando, borboletas no pomar, vento nas plantas, revoada circulando, janelas da cabana que acendem, zoom máximo curto e modelo `folhas_secas`.
- **Terreno entre prédios (`estreito`) e kit Lojas e rua** (`9a99bef`): rua com calçadas, faixas e bueiros, carros estacionados com faróis à noite, prédios laterais que somem aos poucos, lojas com vitrine e interior iluminado, quintais com varais, chaminés com fumaça, varais de luz, vilas na serra; **40 itens novos** no catálogo (`toldo`, `letreiro_loja`, `mesa_cafe`, `banca_flores`, `hidrante`, `balcao_loja`...), **porta de loja**, **vitrine**, **janela pequena** e **janela em arco**; toldos/letreiros sobre portas e janelas; miniaturas ajustadas e nuvens redondas.

### Próximos passos, nesta ordem
1. **Cenários prontos restantes (13)**: já existem o `bairro` (livre), `clareira` e `estreito`. Faltam construir os entornos de: `prado`, `cerejeiras`, `termas`, `lavanda`, `lago`, `ilhota`, `praia`, `pantano`, `oasis`, `vila`, `ruinas`, `montanha` e `ilha_ceu` (ver seção *Prioridade 7*).
2. **Música de fundo**: o slider *"Som de fundo"* já existe nas Configurações, mas hoje só toca chuva.
3. **Parte do presente** (no fim desta lista): tela inicial com mensagem, réplica da nossa casa, objetos especiais e easter egg.

### Concluído antes (17/12)
- **Bichos e veículos**: carro, hatch, SUV, picape, van e esportivo (Car Kit; também na rua e nas garagens dos vizinhos, com farol que acende à noite); cachorro, gato, calopsita, bicicleta e moto feitos por código em `make_models.py` (o Cube Pets foi testado e recusado: estilo "cubo com carinha"). Pelagem de duas cores: partes `acc_light`/`acc_dark` (ver `Models._build`). Faltam só os cachorros que passeiam na rua (de caixas, porque as pernas balançam). Quaternius (Ultimate House Interior, CC0, OBJ, lido por `obj()` em `make_models.py`): já usados colunas, lustre clássico e cortinas; ainda aproveitáveis: pendentes geométricos, plantas de vaso, chuveiro com cortina, lareira de mármore. KayKit descartado por repetir itens com estilo de brinquedo grosso.
- **Redondos que estavam quadrados**: spot embutido, trilho com spots, pendente triplo, lustre em anéis, lustre de roda, ventilador de teto, globo, chafariz, gnomo, flamingo de jardim, boia de flamingo e colchão inflável.
- **Escadas com corrimão e área gourmet**: escada reta, em L, em U e caracol; churrasqueiras, forno de pizza, bancadas, pia gourmet e frigobar; tijolo à vista (`brickwork`) e gabinete do banheiro refeito.
- **Sala, banheiro, lazer, bichos, área externa e jardim**: piano, aquário, relógio de pêndulo, xadrez, canto alemão, banheira vitoriana, chuveiro, sinuca, hidromassagem, ofurô, academia, playground, gaiolas e poleiro com calopsita, casinha de cachorro, gol, basquete, vôlei, varal, carro antigo, trepadeiras, estufa etc.
- **Tela de Configurações** (menu inicial e durante o jogo): tela cheia/janela, resoluções ultrawide (`aspect=expand`), tamanho da interface, VSync, limite de fps, resolução 3D, antisserrilhado, sombras, luz de preenchimento, lâmpadas, trânsito, pássaros, volumes e velocidade da câmera.

Para decidir: quinas mais retas (como as do kit) ou mais arredondadas.

Como trocar um item: escrever a função dele em `tools/make_models.py` (o nome da função é o id no
catálogo), rodar `python3 tools/make_models.py PASTA_DOS_KITS id_do_item` e abrir o jogo. Para voltar um
item antigo às caixas, basta apagar `models/id_do_item.json` (os itens que só existem como modelo `.json` ou em `scripts/models.gd` dependem dele).

## ✅ Já tem
- Parede reta e ferramenta de cômodo retangular
- Meia parede, muro alto, cerca, cerca viva e portão
- Portas e janelas variadas, que se juntam com a vizinha (porta dupla, janela comprida)
- Pintura de parede por face, área ou cômodo inteiro
- Pisos em famílias com variações (individual, área, cômodo); chão base
- 2 andares e escada reta
- Telhados de vários estilos, com inclinação, beiral e telha ajustáveis
- Catálogo grande por cômodo, com variações de cor
- Móveis em 1/4 de tile, empilháveis, itens de parede
- Mover, copiar (Ctrl), conta-gotas, desfazer/refazer
- Salvar com miniatura, visão 3D, hora do dia e luzes

## Prioridade 1: o essencial para "parecer Sims"
- [x] Paredes baixas / recorte no 3D (modos alto, recortado, baixo): tecla P ou End
- [x] Modelos 3D no lugar das caixas (**391/391** itens do catálogo com modelo `.json` próprio em `models/`, sendo os 70 finais em V2 low-poly)
- [x] Texturas de verdade para pisos, paredes e telhados (fotos CC0, com relevo e brilho)
- [x] Rotação: R = 45° (já existia), Alt+R = 15°, Shift inverte o sentido
- [x] Colocação livre com Alt (móveis podem se sobrepor)
- [x] Posição mais fina: Alt anda de 1/16 em 1/16 de tile (saves antigos continuam abrindo)
- [x] Busca e filtros no catálogo (nome, cor, cômodo)
- [x] Filtro por estilo (7 estilos, etiquetas em `Catalog.ITEM_STYLES`)
- [x] Sons de construção (gerados por código; M ou botão "Som" liga/desliga)
- [ ] Música de fundo

## Prioridade 2: ferramentas de construção
- [x] Paredes diagonais (parede, meia parede, muro, cerca e cerca viva; arraste a ~45°)
- [x] Portas e janelas na diagonal
- [x] Quadros e itens de parede na diagonal
- [x] Pisos em triângulo (meia célula na diagonal; Alt = só um triângulo; cômodo preenche certinho)
- [x] Altura de cada parede (baixa, média, alta): botão "Altura" ou U escolhe a das paredes novas; traçar por cima muda uma pronta
- [x] Empurrar/puxar paredes para redimensionar o cômodo (Mover > Parede)
- [x] Mover o cômodo inteiro com tudo dentro (Mover > Cômodo; Ctrl copia)
- [x] Destaque do que a ferramenta vai pegar (móvel, parede, lado da parede) e escolha precisa entre móveis encostados
- [x] Selecionar vários móveis (caixa de seleção, Shift+clique)
- [x] Ajustar altura de móveis, quadros e janelas (9 desce, 0 sobe, Shift = passo maior)
- [x] Colunas (quadrada, redonda, clássica, pilar de madeira; encaixam nos cantos da grade)
- [x] Rodapé, friso e moldura de teto (aba Pintura) e pintura em meia parede (cima/baixo)
- [x] Guarnição em volta de portas e janelas (aba Pintura)

## Prioridade 3: estrutura
- [x] Fundação (casa elevada 0,5; degraus automáticos nas portas da borda)
- [x] Mais andares (térreo + 3)
- [x] Escadas em L, U, caracol, larga e moderna (sem corrimão)
- [x] Plataformas (0,15 a 0,9; altura com 9/0)
- [x] Arcos e passagens sem porta
- [x] Teto no 3D com cor própria (aparece de dentro; de cima, só com a ferramenta Teto)
- [x] Luzes de teto (15 modelos; as de fio descem com 9)

## Prioridade 4: telhados
- [x] Inclinação ajustável
- [x] Curvo, mansarda, meia água
- [x] Telhado automático (botão "Cobrir a casa", por andar)
- [x] Beiral e acabamento
- [x] Texturas de telha
- [x] Puxar bordas para combinar telhados

## Prioridade 5: terreno e área externa
- [x] Piscinas em andar alto (tanque elevado); formato livre por célula
- [x] Lagos (o fundo é cavado sozinho; boias podem ir no lago)
- [x] Lotes de tamanhos diferentes (20×15, 30×20, 40×28, 50×40; o save abre no tamanho dele)
- [x] Lagos com nível próprio (9/0 em cima do lago)

### Guardado para depois
Saíram da tela porque ainda não estavam boas. Casas antigas que usam continuam abrindo.
- [ ] Relevo do terreno (elevar, cavar, nivelar, altura da casa)
- [ ] Porão

## Prioridade 6: conforto e acabamento
- [x] Cômodos prontos (salvar e reutilizar)
- [x] Ferramenta de design (cores por parte do móvel)
- [x] Cor e intensidade das luzes
- [x] Animação ao colocar objetos
- [x] Modo foto
- [x] Clima e estações
- [x] Tela de Configurações (tela cheia/ultrawide, gráficos, desempenho, volumes, câmera)

## Prioridade 7: cenários prontos e entorno
- [x] Bairro renovado (mata, morros no horizonte, vizinhos colados, lojas na rua da frente)
- [x] Base dos cenários prontos (menu com 15 cartões, clima/hora fixos, partículas vivas, relevo em volta e luz própria)
- [x] Kit *Lojas e rua* (40 itens), porta de loja, vitrine, janela pequena, janela em arco, pintura de toras e porta rústica
- [x] **Clareira de outono** (`clareira`) — polida com relevo, rio curvo, serras em camadas, vento e vida
- [x] **Terreno entre prédios** (`estreito`) — rua, fachadas, lojas iluminadas, varais, chaminés e horizonte
- [ ] **Prado de flores** (`prado`)
- [ ] **Jardim de cerejeiras** (`cerejeiras`)
- [ ] **Vale nevado com termas** (`termas`)
- [ ] **Campo de lavanda** (`lavanda`)
- [ ] **Margem do lago** (`lago`)
- [ ] **Ilhota no lago** (`ilhota`)
- [ ] **Praia com falésia** (`praia`)
- [ ] **Pântano dos vagalumes** (`pantano`)
- [ ] **Oásis no deserto** (`oasis`)
- [ ] **Rua de vila antiga** (`vila`)
- [ ] **Ruínas com árvore gigante** (`ruinas`)
- [ ] **Terraço na montanha** (`montanha`)
- [ ] **Ilha flutuante** (`ilha_ceu`)

## 💕 Extra: presente
- [ ] Tela inicial com mensagem
- [ ] Réplica da nossa casa como save inicial
- [ ] Objetos especiais (quadro com foto, nossos pets)
- [ ] Easter egg escondido
