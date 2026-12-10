# O que falta para sair do beta

Auditoria de 09/12/2026. Comparada com o que Etsy e Mercado Libre dão ao
vendedor, que são as duas referências mais próximas do AKEA: Etsy porque é
peça feita à mão vendida por quem fez, Mercado Libre porque é o padrão que
o público da América Latina já tem na cabeça.

A ordem aqui não é por tamanho. É por **o que impede lançar**.

---

## Primeiro, o que já está de pé

Isso não é consolo — é o que não precisa ser refeito.

O painel da marca já tem **faturamento, pedidos, ticket médio, peças
vendidas, taxa de conclusão, seguidores e recorte de 7/30/90 dias**
(`EstatisticasScreen`, 410 linhas). Isso é, grosso modo, o que o Etsy
chama de Stats e o Mercado Libre mostra por publicação. Não é um protótipo.

O fluxo de pedido tem estados de verdade — aguardando pagamento, pago,
pronto para retirada, entregue (`PedidosScreen`).

E tem uma coisa que **nem Etsy nem Mercado Libre têm**: `GerenciarProducaoScreen`,
onde a marca publica fotos das etapas da produção e o comprador acompanha a
peça sendo feita. Nos dois grandes, o comprador some entre "paguei" e
"chegou". Aqui ele vê. Para moda circular feita à mão, isso não é enfeite:
é a prova de que a peça é o que diz ser. Guarda isso para a apresentação.

---

## P0 — sem isto não dá para lançar

### 1. Nenhum dinheiro se move

`i18n/index.ts:390` diz, com todas as letras: *"todos os pedidos são
finalizados via Pix simulado"*. O `finalizar_compra` cria o pedido e para
aí. Quem confirma o pagamento é a própria marca, no dedo
(`PedidosScreen`, `confirmPayment`).

Então hoje o app é um **catálogo com registro de pedido**, não uma loja. A
marca combina o pagamento por fora e marca como pago na mão.

Para alpha, há dois caminhos honestos:

- **Assumir que é assim.** Trocar "Pix simulado" por um Pix real de
  verdade — chave Pix da marca, QR estático, comprovante enviado no app.
  Continua manual, mas deixa de ser mentira na tela. Dá para fazer sem
  gateway e sem CNPJ de intermediação.
- **Integrar um gateway** (Mercado Pago é o caminho natural na Colômbia e
  no Brasil). Resolve de vez, mas traz repasse, taxa, estorno e
  conciliação — e isso é semanas, não dias.

O que **não** dá é lançar com "simulado" escrito na tela.

### 2. A marca não consegue corrigir o que publicou

No `CatalogoScreen` só existe um `update`, e é de `photo_url`
(`CatalogoScreen.tsx:138`). **Não há editar nome, preço ou descrição. Não
há apagar produto.**

Isso é grave por um motivo prático: você mesmo esbarrou nisso. O produto
"Bolso grinchi" está com nome e descrição errados e não tem como arrumar
pelo app. Uma marca que digita 2.900 em vez de 290 fica com o erro para
sempre, à vista de todo mundo.

Etsy e Mercado Libre têm editar e pausar publicação desde sempre. É o
segundo botão que todo vendedor procura, depois de "publicar".

Esse é o item de melhor relação esforço/impacto da lista inteira.

### 3. A marca não fica sabendo que vendeu

Não existe `expo-notifications` no projeto. Nenhuma notificação, nem push
nem e-mail. A marca só descobre um pedido se abrir o app e olhar.

Na app de vendedor do Mercado Libre, notificação de nova venda e de
pergunta sem responder é a função central — é o que faz o vendedor voltar.
Sem isso, um pedido feito à noite pode ficar parado até alguém lembrar de
conferir, e o comprador fica no vácuo.

---

## P1 — o que falta para a marca realmente gerenciar

### 4. Uma foto por produto

`products.photo_url` é uma coluna só. Uma peça, uma imagem.

O Etsy deixa até dez, e não é capricho: roupa de retalho se vende no
detalhe — a costura, o avesso, o caimento, a peça vestida. Com uma foto só,
a marca precisa escolher entre mostrar a peça inteira ou mostrar o que ela
tem de bom.

Mexe no banco (tabela de fotos, ou um array) e na tela do produto.

### 5. Comprador e marca não têm como se falar

Não existe tabela de mensagens nem tela de contato. Nenhuma.

No Etsy é "Messages"; no Mercado Libre são as "preguntas", e lá o tempo de
resposta entra na reputação do vendedor. Em peça única feita sob medida,
pergunta antes de comprar não é opcional — é "serve em mim?", "tem em
outra cor?", "quanto tempo leva?".

Hoje a resposta a isso é o Instagram da marca, que o app até mostra. Para
alpha talvez dê para viver com isso — mas é uma decisão a tomar de olho
aberto, não um esquecimento.

### 6. Não existe avaliação nem reputação

Não há tabela de avaliações. O comprador não avalia, a marca não tem nota,
e quem chega na vitrine não tem como distinguir uma marca que entrega bem
de uma que nunca vendeu.

É a espinha dorsal dos dois: estrelas no Etsy, termômetro no Mercado Libre.
Num app onde marcas pequenas e desconhecidas vendem para gente que não as
conhece, é isso que substitui a confiança que a loja física dá.

### 7. Entrega é só retirada

O pedido se apoia em `pickup_address` da marca. Não há frete, nem cálculo,
nem rastreio. O que limita a venda ao raio de quem pode ir buscar.

Pode ser decisão consciente para começar — mas então a vitrine deveria
dizer de onde a peça sai, antes de a pessoa se interessar.

---

## O que NÃO é buraco, e eu confirmei

**Estoque.** O schema diz que toda peça é única (`is_unique_piece`), de
propósito. Etsy e Mercado Libre têm controle de estoque porque vendem
vários iguais. Aqui não existe "vários iguais". Está certo como está.

**Anúncios e marketing pago.** Os dois têm. O AKEA não tem e não precisa
ter agora — isso é ferramenta de marketplace maduro, não de lançamento.

---

## A ordem que eu faria

1. **Editar e apagar produto.** Dias, não semanas. Tira o app do estado em
   que um erro de digitação é permanente.
2. **Resolver o pagamento**, nem que seja assumindo o Pix manual com
   honestidade na tela.
3. **Notificação de venda nova.** Sem isso, o tempo de resposta da marca é
   sorte.
4. Depois: fotos múltiplas, avaliação, mensagens.

Os três primeiros são o que separa "demonstração que funciona" de "duas
pessoas usando de verdade sem combinar nada por fora".

---

## Ainda em aberto, fora do lado marca

Levantado mas não aprofundado nesta passada:

- **Prazo e conteúdo parado.** Os Termos dizem "Versão 1.0 · Vigente desde
  janeiro de 2025" — quase dois anos atrás.
- **Loja de aplicativos.** O plugin injeta `RECORD_AUDIO` sem o app gravar
  áudio; precisa de `android.blockedPermissions` no próximo build nativo.
  Falta também URL de política de privacidade e o formulário de segurança
  de dados.
- **Idiomas.** Só português e espanhol. Não é bloqueio se o alvo é
  Colômbia e Brasil.
- **Imagem não é redimensionada no envio**, só comprimida — daí o teto de
  2 MB ter ficado em cima da distribuição real. `expo-image-manipulator`
  resolve, mas exige build nativo.

---

## Fontes

- [Etsy Shop Manager: The Complete Guide](https://www.gelato.com/blog/etsy-shop-manager)
- [Etsy Dashboard: How to Access and Use Shop Manager](https://www.putler.com/blog/etsy-dashboard/)
- [Cómo usar la app de MercadoLibre para vendedores](https://www.fotoml.com/blog/mercadolibre-mobile-app-vendedor-como-usar)
- [Reputación en Mercado Libre](https://www.woosync.io/blog/que-es-y-como-funciona-el-termometro-de-reputacion-de-mercado-libre/)
- [Qué es Mercado Libre para vendedores](https://comercioelectronico.lat/plataformas/que-es-mercado-libre-para-vendedores-como-funciona/)

São blogs e guias de terceiros, não documentação oficial das duas empresas
— funções e regras mudam. Serviram para saber **o que existe**, que é o que
eu precisava; os números e prazos citados por eles eu não usei como
verdade.
