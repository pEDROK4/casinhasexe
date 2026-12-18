# Roadmap: rumo ao modo construção do The Sims

Comparação com o modo construção do The Sims 4. Ordem = impacto para quem gosta de
construir e decorar ÷ esforço. Marque `[x]` conforme for ficando pronto.

## 📍 Onde paramos (17/12/2026)
Trocando os móveis de caixas por modelos: 289 itens prontos, 30 ainda em caixas (com quinas arredondadas).

Próximos passos, nesta ordem:
1. **Bichos e veículos** (feito): carro, hatch, SUV, picape, van e esportivo (Car Kit; também na rua e nas
   garagens dos vizinhos, com farol que acende à noite); cachorro, gato, calopsita, bicicleta e moto feitos
   por código em `make_models.py` (o Cube Pets foi testado e recusado: estilo "cubo com carinha"). Pelagem de
   duas cores: partes `acc_light`/`acc_dark` (ver `Models._build`). Faltam: carro antigo, gaiolas, poleiro e
   os cachorros que passeiam na rua (de caixas, porque as pernas balançam).
   Quaternius (Ultimate House Interior, CC0, OBJ, lido por `obj()` em `make_models.py`): já usados colunas
   (quadrada, redonda, clássica), lustre clássico e as cortinas novas (simples e dupla, que aceitam janela atrás:
   `"walls": [..., "janela"]`). Ainda aproveitáveis de lá: pendentes geométricos, plantas de vaso, chuveiro
   com cortina, lareira de mármore. KayKit (Furniture, Restaurant, Halloween): estilo de brinquedo grosso e
   quase tudo repete o que já temos; não usado.
2. **Redondos que estão quadrados** (feito): spot embutido, trilho com spots, pendente triplo, lustre em anéis,
   lustre de roda, ventilador de teto, globo, chafariz, gnomo, flamingo de jardim, boia de flamingo e colchão
   inflável. O painel de LED é reto de propósito e ficou como está.
3. **Escadas com corrimão e área gourmet** (feito): escada reta, em L, em U (com guarda-corpo no patamar) e
   caracol; churrasqueira, churrasqueira grande, forno de pizza, bancadas, pia gourmet (torneira com mola) e
   frigobar (num vão da bancada, com latas e garrafas). Tijolo à vista de verdade (`brickwork` em
   `make_models.py`). O gabinete do banheiro foi refeito com uma cuba só e torneira fina.
4. **Sala, banheiro, lazer, bichos, área externa e jardim** (feito): piano, aquário, relógio de pêndulo,
   xadrez, canto alemão, banheira vitoriana, chuveiro, sinuca, hidromassagem, ofurô, academia, playground,
   gaiolas e poleiro com a calopsita, casinha de cachorro, gol, basquete, vôlei, varal, carro antigo,
   trepadeiras, estufa etc. Feitos em código (`make_models.py`, "passo 4").
5. **O resto** (30): bar e restaurante (chopeira, jukebox, adega, vitrine...), escola e escritório,
   airfryer, bong, baseado. O que é naturalmente reto (lousa, mural, quadro, painel de LED) pode ficar
   por último ou como está.
6. Depois dos modelos: música de fundo e a parte do presente (no fim desta lista).

Para decidir: quinas mais retas (como as do kit) ou mais arredondadas.

Feito em 17/12: tela de **Configurações** (menu inicial): tela cheia/janela, resoluções ultrawide, tamanho da
interface, VSync, limite de fps, resolução 3D, antisserrilhado, sombras, luz de preenchimento (ligada por
padrão, pode desligar), lâmpadas, trânsito, pássaros, volumes e velocidade da câmera. O projeto passou a
usar `aspect=expand`: em ultrawide a cena se abre para os lados.

Como trocar um item: escrever a função dele em `tools/make_models.py` (o nome da função é o id no
catálogo), rodar `python3 tools/make_models.py PASTA_DOS_KITS id_do_item` e abrir o jogo. Para voltar um
item antigo às caixas, basta apagar `models/id_do_item.json` (os 75 itens novos só existem como modelo).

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
- [ ] Modelos 3D no lugar das caixas, com as caixas como reserva (132 itens trocados e 75 novos, com os kits CC0 do Kenney; 110 ainda em caixas, agora com quinas arredondadas: carros, bichos, escadas com corrimão, colunas...)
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

## 💕 Extra: presente
- [ ] Tela inicial com mensagem
- [ ] Réplica da nossa casa como save inicial
- [ ] Objetos especiais (quadro com foto, nossos pets)
- [ ] Easter egg escondido
