# Koklo: guia visual

Navegador nativo para Mac. Do grego *kokhlos*, concha em espiral. Lê-se "có-clo".

## Marca

- Letra limpa, em Hanken Grotesk, com o "K" maiúsculo. O último "o" é o caracol.
- O "l" tem pé, para não ser lido como "I".
- Respiro em volta: metade da altura do "o".
- Altura mínima do nome: 20 px. Abaixo disso, só o caracol. Até 40 px, use a versão `pequeno`.
- Caracol: `mini` até 20 px, `medio` até 48 px, `grande` acima.
- Ícone do Mac: claro, escuro e tingido, sempre com fundo liso.

## Cores

| Papel | Uso | Claro | Escuro |
|---|---|---|---|
| Faixa | Abas e barra lateral | `#E0E1DD` | `#0D1B2A` |
| Superfície | Barra de endereço, painéis, nova aba | `#F6F6F4` | `#1B263B` |
| Página | Fundo do site | `#FFFFFF` | `#111A27` |
| Cartão | Resultado aberto, busca da nova aba | `#FFFFFF` | `#25334B` |
| Campo | Endereço e busca do painel | `#E8E9E6` | `#121F31` |
| Seleção | Item atual, círculo dos sites | `#DEE4EA` | `#2C3B54` |
| Marca-texto | Frase encontrada | `#CBD6E2` | `#3F5778` |
| Círculo do site | Ícone de site sem imagem | `#CCD4DD` | `#3A4C68` |
| Divisória | Entre abas paradas | `#C3C8CC` | `#33435C` |
| Texto | Títulos, texto, ícones | `#0D1B2A` | `#E0E1DD` |
| Apoio | Detalhes e legendas | `#415A77` | `#AEBAC8` |
| Ao passar | Botão e linha com o mouse em cima | `#EAEDEF` | `#243148` |
| Apertado | Botão e linha no clique | `#CCD4DD` | `#3A4C68` |
| Ativo | Botão ligado | `#1B263B` | `#778DA9` |
| Sobre o ativo | Ícone do botão ligado | `#E0E1DD` | `#0D1B2A` |

Regras: a maior parte da tela é clara; só um elemento com a cor Ativo por tela; azul médio só diluído. O menor contraste medido é 5,1 (o AA pede 4,5).

## Texto

Hanken Grotesk, licença OFL, pesos de 400 a 650. Menus do Mac: fonte do sistema.

| Uso | Tamanho | Peso |
|---|---|---|
| Título de painel | 21 | 650 |
| Busca da nova aba | 20 | 400 |
| Endereço | 15,5 | 550 |
| Item atual / de lista | 15 | 600 / 500 |
| Aba ativa / parada | 14 | 600 / 450 |
| Detalhe (o menor) | 14 | 400 |

## Medidas (px)

- Barra lateral: 248 de largura, com os botões da janela no alto. Linha de aba: 34, canto 10.
- Fixado no topo: azulejo de 46, até quatro por linha.
- Página: cartão com canto 12, a 8 da borda. Em tela dividida, dois cartões, o ativo com traço.
- Item escolhido na barra lateral: Seleção no escuro, Cartão no claro.
- O que está acontecendo (som de outra aba, arquivo baixando): cartões em Superfície acima do rodapé, canto 12.
- Rodapé: o botão do que foi guardado, os espaços no meio e a engrenagem dos ajustes.
- Ajustes: uma central só, no lugar da página, com a barra lateral à vista.
- Contador de não lidos: selo de 16, na cor do Texto, no canto do ícone fixado ou no fim da linha.
- Painel: 324 (Caminho, Perguntar) ou 420 (Memória).
- Linha de lista: 60 de altura, canto 16, recuo de 14.
- Cartão da memória: canto 20, recuo de 18.
- Busca da nova aba: 680 × 64, canto 32.
- Círculo de site: 58.

## Movimento: abrir um link

1. 0 ms: a espiral cresce no lugar do ícone da aba. 620 ms, curva (.4, 0, .2, 1).
2. 140 ms: a seleção do Caminho desce uma linha. 420 ms, curva (.3, 1.25, .4, 1).
3. 540 ms: a página nova sobe 12 px e aparece. 420 ms para subir, 280 ms para aparecer.
4. No fim, as antenas abrem e a aba mostra o ícone do site.

Em carga lenta, a espiral acompanha o progresso real da página. Com "Reduzir movimento" ligado, tudo só troca, sem andar.

### Outros movimentos

- Painel: 240 ms, entra pela esquerda e empurra a página.
- Barra de comando: 180 ms, cresce no meio da janela, de cima para baixo.
- Aba nova: 200 ms, a linha entra pela esquerda e as outras cedem.
- Troca de espaço: 300 ms, as listas deslizam de lado.
- Barra lateral: 260 ms para esconder e mostrar.
- Cartão do que está acontecendo: 260 ms, sobe de baixo. Enquanto toca, as ondas do ícone andam.
- "Por que aqui?": 220 ms, o cartão abre no lugar.

## Espaçamento e divisórias

- Uma margem só na barra lateral: 12 de cada lado. Endereço, azulejos, linhas, cartões, divisórias e rodapé começam e terminam nela, em linha com os botões da janela.
- Duas colunas: o ícone a 8 da margem, numa caixa de 18, e o texto 8 depois. O que está numa pasta entra até o nome dela.
- Divisória: 1 px na cor Divisória, da largura do que vem antes e depois. Na barra: abaixo dos azulejos, entre os fixados e as abas de hoje (com o "Limpar") e acima do que fica no pé.
- Respiro: 12 entre azulejos ou cartões e a linha; 4 depois dela quando vem texto, que já tem o próprio ar. Dentro de um bloco, 8 (endereço, azulejos, cartões) ou 2 (linhas).
- Os cartões da janela (página, nova aba, painel, ajustes) têm o mesmo traço de 1 px.
- Painel: divisória abaixo do título. Ajustes: abaixo do título da página e acima de cada seção; o texto de tudo começa na mesma vertical.

## Só do Koklo

- O que mudou: aviso em cápsula no pé da página, com o caracol, quantos trechos são novos e há quanto tempo você leu. Só aparece quando menos da metade da página é nova.
- Espiar: cartão sobre a página escurecida, com título, site, "você já leu" e "Abrir em aba".
- Já li: ponto de 7 px em `#5B7BA8`, com borda branca, no canto de cima do link.
- Onde parei: a mesma cápsula do "O que mudou", com "Continuar". Só uma cápsula por vez.
- Já procurei: na barra de comando, seção "Da última vez que busquei isso", antes de "Já li".
- Grifo: fundo `#F6E27A` com texto `#0D1B2A`. Bilhete: a mesma cápsula, com o ícone `note.text`.
- Anotações: barra em `foco` para trecho grifado, ícone para bilhete.
- Borracha: contorno de 3 px em `#5B7BA8` no que está sob o mouse; cápsula com "Trazer tudo de volta" e "Pronto".
- Tempo: total em número grande, sete barras na semana (hoje em `ativo`) e uma linha por site.
- Casco: só o caracol e a hora, sobre a cor da Página.
- Peso: painel com o total em número grande, o limite e uma barra por aba. Aba dormindo aparece com o caracol e "no casco".

## Ícones

SF Symbols, peso regular, 20 px na barra lateral e 17 px na barra de endereço.

Caminho `text.alignleft`, Memória `bookmark`, Perguntar `bubble.left`, Favoritos `star`, Baixados `arrow.down.to.line`, Arquivadas `archivebox`, Peso `scalemass`, Anotações `highlighter`, Tempo `clock`, Borracha `eraser`, Guardados `square.grid.2x2`, Ajustes `gearshape`, Voltar `chevron.left`, Avançar `chevron.right`, Recarregar `arrow.clockwise`, Buscar `magnifyingglass`, Site seguro `lock`, Nova aba `plus`, Fechar `xmark`, Arquivo `doc`.

## Estados

| Estado | Regra |
|---|---|
| Ao passar | Cor `aoPassar`. Nada cresce nem se move |
| Apertado | Cor `apertado`. Botão cheio usa a cor de Texto |
| Foco do teclado | Anel de 3 px em `#778DA9`, com 2 px de folga |
| Desligado | A mesma peça, com 40% de opacidade |

## Janela

- Mínima de 900 × 600.
- Com menos de 1000 de largura ao lado da barra lateral, o painel fica por cima da página, com sombra.
- Com a barra lateral escondida, o mouse na borda esquerda traz ela de volta.

## Textos

- Frase curta: diz o que houve e o que dá para fazer.
- Fala com "você". Nada de "o usuário" ou "o sistema".
- Sem emoji, sem exclamação, sem palavra em inglês que tenha par em português.
- Exemplos: "Sem internet agora", "Você já leu esta página", "Nada com essa frase", "Buscar, abrir ou lembrar", "Por que aqui?".

## Teclado

| Atalho | Ação | Atalho | Ação |
|---|---|---|---|
| ⌘T | Nova aba | ⌥⌘1 | Caminho |
| ⌘W | Fechar aba | ⌥⌘2 | Memória |
| ⇧⌘T | Reabrir a última aba | ⌥⌘3 | Perguntar |
| ⌘L | Ir para o campo | ⌥⌘F | Buscar no que já li |
| ⌘[ e ⌘] | Voltar e avançar | ⌘D | Favoritar |
| ⌘R | Recarregar | ⌥⌘L | Baixados |
| ⌘S | Barra lateral | ⌥⌘T | Nova aba ao lado |
| ⇧⌘P | Fixar a aba | ⇧⌘K | Limpar as abas de hoje |
| ⌃1 a ⌃9 | Ir para um espaço | ⌥⌘← e ⌥⌘→ | Espaço anterior e próximo |
| ⌘, | Ajustes | ⇧⌘, | Temas |

Na barra de comando: setas andam, Retorno abre, ⌘Retorno abre em outra aba, ⌘1 busca no searchbr, ⌘2 busca fora, Esc fecha.

## Acesso

- Todo ícone tem nome para o VoiceOver e dica ao passar o mouse.
- Tudo se alcança pelo teclado, com o foco à vista.
- Com "Aumentar contraste", Apoio usa a cor de Texto.
- A interface cresce até 130% sem cortar títulos de painel.

## Personalização

- O que este guia descreve é o tema Koklo, o de fábrica. Temas, formas, letra e fundo da nova aba são escolha de quem usa.
- Em qualquer tema o texto continua legível: a claridade de cada papel é fixa, só o matiz muda.
- Granulado, vidro e foto nascem desligados.

## No Mac

- Base lisa, sem vidro (o vidro só se a pessoa ligar). Material do sistema só na barra de comando.
- Abas, painéis e listas em AppKit ou SwiftUI. Caracol em CAShapeLayer, com `strokeEnd`.
- Ícone do app: use `logo/icone-claro-sem-mascara.svg` e `icone-escuro-sem-mascara.svg`, ou a camada `icone-camada-caracol.svg` no Icon Composer. O sistema aplica o recorte.
- A fonte em `fonte/` tem só letras latinas. Cobre o português.
