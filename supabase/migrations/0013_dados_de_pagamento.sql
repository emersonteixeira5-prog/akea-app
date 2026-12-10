-- ---------------------------------------------------------------------
-- 0013 — Onde a marca recebe o dinheiro
--
-- ONDE RODAR: painel do Supabase > SQL Editor. Editor vazio antes de
-- colar, nada selecionado. Pode rodar de novo sem efeito duplicado.
--
--
-- O PROBLEMA
--
-- Até agora o checkout mostrava um QR Code falso — literalmente um ícone
-- de grade — e o texto dizia "Pix simulado". O pedido era criado, e quem
-- marcava como pago era a própria marca, no dedo, depois de combinar o
-- pagamento por fora do app.
--
-- Ou seja: o comprador terminava a compra sem nenhuma informação de para
-- onde mandar o dinheiro.
--
--
-- POR QUE TRÊS CAMPOS GENÉRICOS, E NÃO UM "pix_key"
--
-- Pix só existe no Brasil. Metade das marcas daqui tem nome em espanhol
-- e os banners falam da Colômbia, onde o que se usa é Nequi, Daviplata
-- ou transferência Bancolombia. Um campo chamado pix_key obrigaria a
-- gambiarra de escrever "Nequi 300..." dentro de um campo de Pix.
--
--   payment_method  como recebe:  'Pix', 'Nequi', 'Bancolombia'...
--   payment_key     a chave:      o CPF, o telefone, a conta
--   payment_holder  em nome de:   quem aparece na conta de destino
--
-- O terceiro não é enfeite: quem paga precisa conferir o nome do
-- destinatário antes de confirmar a transferência. Sem ele, a pessoa
-- manda dinheiro para um nome que não bate com a marca e trava.
--
--
-- O QUE ISTO NÃO FAZ
--
-- Não cobra, não repassa, não retém e não conciliando nada. O dinheiro
-- continua indo direto do comprador para a marca, e a marca continua
-- confirmando o recebimento à mão na aba de Pedidos.
--
-- Isto só faz o app parar de mentir e passar a dizer para onde pagar.
-- Gateway de verdade (Mercado Pago e afins) é outro trabalho: traz
-- repasse, taxa, estorno e conciliação, e precisa de servidor.
-- ---------------------------------------------------------------------

alter table brands add column if not exists payment_method text;
alter table brands add column if not exists payment_key    text;
alter table brands add column if not exists payment_holder text;

comment on column brands.payment_method is 'Como a marca recebe: Pix, Nequi, Bancolombia...';
comment on column brands.payment_key    is 'A chave/numero/conta de destino';
comment on column brands.payment_holder is 'Nome que aparece na conta, para quem paga conferir';


-- ---------------------------------------------------------------------
-- CONFERÊNCIA — esperado: as três colunas listadas, todas text e
-- nullable (YES). Marca sem esses dados continua funcionando; o app
-- avisa o comprador de que a marca vai combinar o pagamento.
-- ---------------------------------------------------------------------
select column_name as coluna, data_type as tipo, is_nullable as aceita_vazio
  from information_schema.columns
 where table_name = 'brands'
   and column_name in ('payment_method', 'payment_key', 'payment_holder')
 order by column_name;
