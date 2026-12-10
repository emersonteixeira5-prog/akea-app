-- ---------------------------------------------------------------------
-- 0026 — Apaga os produtos de demonstração
--
-- ONDE RODAR: painel do Supabase > SQL Editor > New query > cole tudo >
-- Run. Editor vazio antes de colar e NADA selecionado na hora do Run:
-- com uma seleção ativa o editor manda só o trecho selecionado. Pode
-- rodar mais de uma vez — o que já saiu não sai de novo.
--
--
-- ⚠️ LEIA ANTES: A VITRINE FICA VAZIA
--
-- A home e a página da marca só mostram produto com status 'active'
-- (HomeScreen.tsx:103 e PerfilMarcaScreen.tsx:49). Os 11 de
-- demonstração são os ÚNICOS 'active' do banco — o seu "Bolso grinchi"
-- está 'sold', porque você comprou.
--
-- Então, no instante em que isto rodar, o app abre com a vitrine vazia e
-- fica assim até você cadastrar o primeiro produto real.
--
-- Se a apresentação for antes de você ter produto para cadastrar, NÃO
-- RODE AINDA. Produto de demonstração numa vitrine é menos ruim que
-- vitrine vazia.
--
--
-- O QUE SAI, E COMO O SCRIPT SABE
--
-- Os 11 vieram dos seeds 0004 e 0023 e todos têm foto do Unsplash. Os
-- produtos reais têm foto no Storage deste projeto, porque é para lá que
-- o app envia. Então o critério é a origem da foto:
--
--     photo_url like 'https://images.unsplash.com/%'
--
-- Isso é melhor que listar os 11 ids à mão e melhor que apagar tudo da
-- marca: o script é auto-limitante. Se você rodar daqui a um mês, depois
-- de cadastrar vinte produtos reais na Sena, ele continua apagando só os
-- de demonstração.
--
-- Confira o resultado do passo 1 antes de aceitar o resto.
--
--
-- O QUE NÃO SAI, E POR QUE ISSO É BOM
--
-- Dois dos 11 estão 'sold' porque existem pedidos de teste em cima
-- deles. `order_items.product_id` referencia `products(id)` SEM cascade
-- (schema.sql:148), então o banco se recusa a apagar — e ainda bem: o
-- contrário apagaria produto de dentro de pedido já feito, deixando
-- histórico de compra apontando para o nada.
--
-- O script pula esses em vez de estourar erro no meio, e diz quais
-- foram. Eles não atrapalham: produto 'sold' não aparece para quem
-- compra, só na aba "vendidos" do catálogo da própria marca.
--
-- Para tirar também esses dois é preciso antes apagar os pedidos de
-- teste, que é outra decisão — ela apaga histórico de venda e mexe em
-- pontos já creditados. Não está aqui de propósito.
-- ---------------------------------------------------------------------


-- 1. PRIMEIRO OLHE. Esta consulta não muda nada.
--
--    "vai sair" = será apagado logo abaixo.
--    "fica (em pedido)" = protegido pela chave estrangeira.
select p.name                                      as produto,
       b.name                                      as marca,
       p.status,
       (p.price_cents / 100.0)                     as preco,
       case
         when exists (select 1 from order_items oi where oi.product_id = p.id)
           then 'fica (em pedido)'
         else 'vai sair'
       end                                         as destino
  from products p
  join brands b on b.id = p.brand_id
 where p.photo_url like 'https://images.unsplash.com/%'
 order by destino, p.name;


-- 2. O apagamento.
--
--    Em bloco, para conseguir contar e avisar. Um `delete` solto
--    devolveria só "DELETE 9" sem dizer de quê.
do $$
declare
  p        record;
  v_saiu   integer := 0;
  v_ficou  integer := 0;
begin
  for p in
    select id, name
      from products
     where photo_url like 'https://images.unsplash.com/%'
     order by name
  loop
    -- A checagem repete o que a chave estrangeira já faria, mas aqui ela
    -- vira aviso em vez de erro que interrompe o resto.
    if exists (select 1 from order_items oi where oi.product_id = p.id)
       or exists (select 1 from donations d where d.result_product_id = p.id) then
      v_ficou := v_ficou + 1;
      raise notice 'FICA  % (está em pedido ou doação)', p.name;
    else
      delete from products where id = p.id;
      v_saiu := v_saiu + 1;
      raise notice 'sai   %', p.name;
    end if;
  end loop;

  raise notice '--- % apagados, % mantidos ---', v_saiu, v_ficou;
end $$;


-- ---------------------------------------------------------------------
-- 3. CONFERÊNCIA — é esta saída que eu preciso ver.
--
-- 1º resultado: produtos que sobraram, por marca e status. O esperado é
--    "Amadeobussiness / sold / 1" e, se os pedidos de teste existirem,
--    "Sena / sold / 2". Nenhuma linha com status 'active' — é isso que
--    significa a vitrine vazia avisada lá em cima.
--
-- 2º resultado: quantos produtos de demonstração ainda têm foto do
--    Unsplash. Rodando uma segunda vez, tem de bater com o número de
--    "mantidos" do aviso acima.
-- ---------------------------------------------------------------------
select b.name as marca, p.status, count(*) as quantos
  from products p
  join brands b on b.id = p.brand_id
 group by b.name, p.status
 order by b.name, p.status;

select count(*) as demo_restante
  from products
 where photo_url like 'https://images.unsplash.com/%';
