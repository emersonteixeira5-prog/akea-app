-- ---------------------------------------------------------------------
-- 0010 — Pontos de impacto por compra
--
-- ONDE RODAR: painel do Supabase > SQL Editor > New query > cole tudo >
-- Run. Com o editor vazio antes de colar e NADA selecionado na hora de
-- clicar em Run: com uma seleção ativa o editor manda só o trecho
-- selecionado, e foi isso que fez o 0004 parecer ter rodado sem ter
-- rodado. Pode rodar mais de uma vez sem creditar em dobro — o índice
-- único da seção 1 garante isso, não a boa vontade de quem roda.
--
--
-- O PROBLEMA
--
-- Depois de a doação sair do app, não sobrou nenhum caminho que SOME
-- pontos. O único lugar do schema que aumentava `profiles.impact_points`
-- era o gatilho `on_donation_completed` (schema.sql:120), que agora nunca
-- dispara porque ninguém mais registra doação. Todo o resto subtrai:
-- `redeem_impact_points()` gasta e é só isso.
--
-- Enquanto isso o app promete ponto por compra em quatro lugares — o
-- slide de onboarding ("A cada compra concluída você acumula pontos que
-- viram desconto"), a aba de Pontos de Impacto, a pergunta "Como ganho
-- pontos de impacto?" na Ajuda e a seção 4 dos Termos. O saldo que existe
-- hoje nas contas de teste veio do seed 0015, lançado à mão.
--
-- Este arquivo cumpre a promessa: 1 ponto por R$ 10, creditado quando a
-- marca finaliza o pedido.
--
--
-- DE QUE VALOR SAEM OS PONTOS, E POR QUE DESSE
--
-- A base é `total_cents - shipping_cents`, e não `total_cents`.
--
-- `finalizar_compra()` grava, por marca (migração 0004):
--
--     total_cents = subtotal_da_marca - desconto_em_pontos + frete
--
-- Então `total_cents - shipping_cents` devolve exatamente
-- `subtotal - desconto`: o valor em mercadoria que a pessoa pagou em
-- dinheiro. Isso exclui as duas coisas que não deveriam render ponto:
--
--   - o FRETE, porque ponto por frete premia quem mora longe, não quem
--     comprou mais;
--   - a parte paga COM PONTO, porque senão o ponto se reproduz: gasta 100
--     pontos de desconto e ganha ponto sobre esse mesmo desconto.
--
-- O desconto não está gravado em coluna nenhuma de `orders`, mas sai
-- dessa subtração sem precisar de coluna nova — motivo de a base ser esta
-- e não a soma de `order_items.price_cents`, que é bruta.
--
-- A conta é inteira dos dois lados e combina com o resgate que já existe
-- (10 pontos = R$ 1, em `redeem_impact_points`): ganha-se 1 ponto por R$
-- 10 e cada ponto vale R$ 0,10, ou seja 1% de volta. Divisão inteira, sem
-- arredondar para cima: R$ 99 em mercadoria dão 9 pontos.
--
--
-- QUANDO CREDITA
--
-- Na transição para `completed`, que é o último passo do fluxo que a
-- marca toca na tela de Pedidos (`pending_payment → paid → ready →
-- completed`, NEXT_STATUS em PedidosScreen.tsx). É o que a Ajuda promete:
-- "ficam disponíveis assim que a marca finaliza o pedido".
--
-- `old.status is distinct from 'completed'` para não recreditar quando a
-- marca salvar o pedido de novo já finalizado.
-- ---------------------------------------------------------------------


-- 1. A trava, antes da lógica.
--
--    Um índice único parcial: no máximo um crédito por pedido, decidido
--    pelo banco. Sem ele, a garantia de não creditar duas vezes seria o
--    `if exists` da função abaixo — que protege do gatilho disparando
--    duas vezes, mas não de um insert manual nem de duas transações
--    simultâneas passando pelo teste antes de qualquer uma gravar.
--
--    Parcial em `amount > 0` de propósito: um futuro estorno do mesmo
--    pedido (amount negativo) continua possível.
--
--    Os créditos de doação antigos têm `order_id` nulo e vários nulos
--    convivem num índice único no Postgres, então nada do que já está
--    gravado conflita.
create unique index if not exists points_transactions_um_credito_por_pedido
  on points_transactions (order_id)
  where amount > 0;


-- 2. O crédito em si, numa função separada do gatilho.
--
--    Separada porque o retroativo da seção 4 chama a mesma coisa: a conta
--    do valor e a regra de idempotência ficam escritas uma única vez.
--
--    SECURITY DEFINER por necessidade, não por conveniência:
--    `points_transactions` não tem policy de insert nenhuma (ver a nota em
--    schema.sql:248 — todo crédito vem de gatilho e todo débito de
--    `redeem_impact_points`), e `profiles` só deixa cada um alterar a
--    própria linha, enquanto quem finaliza o pedido é a MARCA, alterando
--    o saldo do COMPRADOR. Como definer, a função enxerga as duas tabelas
--    por conta própria.
--
--    Devolve quantos pontos creditou — 0 quando não havia o que creditar.
create or replace function public.creditar_pontos_da_compra(p_order uuid)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_pedido orders;
  v_base   integer;
  v_pontos integer;
begin
  select * into v_pedido from orders where id = p_order;
  if not found then
    return 0;
  end if;

  -- Só pedido finalizado rende ponto.
  if v_pedido.status <> 'completed' then
    return 0;
  end if;

  if exists (
    select 1 from points_transactions
     where order_id = p_order and amount > 0
  ) then
    return 0;
  end if;

  -- Mercadoria paga em dinheiro: sem frete, sem a parte paga com ponto.
  -- O greatest() cobre o pedido coberto inteiro por desconto, onde a
  -- subtração pode dar zero ou negativo.
  v_base   := greatest(v_pedido.total_cents - coalesce(v_pedido.shipping_cents, 0), 0);
  v_pontos := v_base / 1000;

  if v_pontos <= 0 then
    return 0;
  end if;

  insert into points_transactions (user_id, amount, reason, order_id)
  values (
    v_pedido.user_id,
    v_pontos,
    'Compra — ' || coalesce((select name from brands where id = v_pedido.brand_id), 'marca parceira'),
    p_order
  );

  update profiles
     set impact_points = impact_points + v_pontos
   where id = v_pedido.user_id;

  return v_pontos;
end;
$$;

-- Ninguém chama esta função pelo app: ela existe para o gatilho e para o
-- retroativo. Sem o revoke, qualquer pessoa logada poderia pedir o
-- crédito de um pedido pelo PostgREST — a função é definer e não
-- conferiria de quem é o pedido.
revoke all on function public.creditar_pontos_da_compra(uuid) from public, anon, authenticated;


-- 3. O gatilho.
create or replace function public.handle_order_completed()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.status = 'completed'
     and (old.status is distinct from 'completed') then
    perform public.creditar_pontos_da_compra(new.id);
  end if;
  return new;
end;
$$;

drop trigger if exists on_order_completed on orders;
create trigger on_order_completed
  after update on orders
  for each row execute procedure public.handle_order_completed();


-- 4. Retroativo dos pedidos que já estão finalizados.
--
--    Sem isto, pedido que chegou a `completed` antes desta migração nunca
--    receberia ponto, e a tela de Pontos abriria com histórico vazio
--    mesmo tendo compra concluída no banco.
--
--    ATENÇÃO: isto ALTERA SALDO de quem já tem pedido finalizado. É
--    idempotente (o índice da seção 1 e o `if exists` da seção 2 barram o
--    segundo crédito), mas não é reversível pelo app — para desfazer é
--    preciso apagar as linhas de `points_transactions` com `order_id` não
--    nulo e descontar o mesmo valor de `profiles.impact_points`.
--
--    O que foi creditado sai nos avisos (aba "Messages" do SQL Editor).
do $$
declare
  p        record;
  v_pontos integer;
  v_n      integer := 0;
  v_total  integer := 0;
begin
  for p in
    select o.id, o.total_cents, o.shipping_cents
      from orders o
     where o.status = 'completed'
       and not exists (
         select 1 from points_transactions t
          where t.order_id = o.id and t.amount > 0
       )
     order by o.created_at
  loop
    v_pontos := public.creditar_pontos_da_compra(p.id);
    if v_pontos > 0 then
      v_n     := v_n + 1;
      v_total := v_total + v_pontos;
      raise notice 'pedido % (mercadoria % centavos): % pontos',
        p.id, greatest(p.total_cents - coalesce(p.shipping_cents, 0), 0), v_pontos;
    end if;
  end loop;

  raise notice '--- retroativo: % pedidos creditados, % pontos no total ---', v_n, v_total;
end $$;


-- ---------------------------------------------------------------------
-- CONFERÊNCIA — é esta saída que eu preciso ver para confirmar.
--
-- 1º resultado, esperado: duas linhas, creditar_pontos_da_compra e
--    handle_order_completed, as duas com security_definer = true.
-- 2º resultado, esperado: uma linha, on_order_completed em orders.
-- 3º resultado, esperado: uma linha, o índice único parcial.
-- 4º resultado: o estado dos pontos. "creditos_por_compra" deve bater com
--    o número que o aviso do retroativo informou. Se vier 0 e você tem
--    pedido finalizado no banco, me diga — aí o retroativo não achou os
--    pedidos e vale olhar os status antes de seguir.
-- ---------------------------------------------------------------------
select proname as funcao, prosecdef as security_definer
  from pg_proc
 where proname in ('creditar_pontos_da_compra', 'handle_order_completed')
   and pronamespace = 'public'::regnamespace
 order by proname;

select tgname as gatilho, tgrelid::regclass as tabela, tgenabled as habilitado
  from pg_trigger
 where tgname = 'on_order_completed';

select indexname as indice, indexdef as definicao
  from pg_indexes
 where tablename = 'points_transactions'
   and indexname = 'points_transactions_um_credito_por_pedido';

select
  count(*) filter (where amount > 0 and order_id is not null) as creditos_por_compra,
  count(*) filter (where amount > 0 and order_id is null)     as creditos_antigos_de_doacao,
  count(*) filter (where amount < 0)                          as debitos,
  coalesce(sum(amount), 0)                                    as soma_dos_lancamentos,
  (select coalesce(sum(impact_points), 0) from profiles)      as soma_dos_saldos
  from points_transactions;
