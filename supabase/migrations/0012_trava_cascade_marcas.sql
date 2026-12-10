-- ---------------------------------------------------------------------
-- 0012 — Impede que apagar uma conta destrua marcas e vendas
--
-- ONDE RODAR: painel do Supabase > SQL Editor > New query > cole tudo >
-- Run. Editor vazio antes de colar e NADA selecionado. Pode rodar de
-- novo sem efeito duplicado.
--
--
-- O QUE JÁ ACONTECEU DUAS VEZES
--
-- Hoje a cadeia de chaves estrangeiras é esta:
--
--   auth.users --cascade--> profiles --cascade--> brands --cascade--> products
--                                             \--cascade--> orders
--
-- Apagar UM usuário no painel de Authentication leva junto o perfil
-- dele, todas as marcas que ele possui, todos os produtos dessas marcas
-- e todo o histórico de pedidos delas. Sem aviso, sem confirmação e sem
-- volta.
--
-- 14/09/2026: os usuários e6db5281 e 93bc44b2 foram removidos do
-- Authentication. Foram-se 8 das 9 marcas e ~33 produtos. Está escrito
-- no cabeçalho de seeds/0001_recria_marcas.sql, que foi a tentativa de
-- recuperar o que dava — e o próprio arquivo avisa que bio, endereço e
-- os produtos não voltaram, porque não havia cópia de nada disso.
--
-- Depois disso: aquele seed recriou 12 marcas sob o dono ab39900d. Elas
-- também não existem mais. Nenhuma tela do app apaga marca, e o seed é
-- idempotente — sobrou o mesmo caminho, de novo.
--
-- Com uma pessoa só mexendo, já disparou duas vezes. Numa operação com
-- várias marcas de verdade, isso é apagar o trabalho de outra pessoa por
-- engano de suporte.
--
--
-- O QUE MUDA
--
--   brands.owner_id -> profiles    cascade  ->  restrict
--   orders.brand_id -> brands      cascade  ->  restrict
--
-- `restrict` faz o banco RECUSAR o apagamento enquanto houver linha
-- dependente. Apagar uma conta que possui marca passa a dar erro, em vez
-- de silenciosamente levar a marca junto. Para apagar de verdade, é
-- preciso resolver a marca primeiro — o que é exatamente o ponto: vira
-- uma decisão, não um efeito colateral.
--
-- A segunda trava protege o histórico de vendas: apagar uma marca
-- deixaria de apagar os pedidos feitos nela.
--
--
-- O QUE ESTA MIGRAÇÃO NÃO MUDA, E É DECISÃO SUA
--
-- Estes continuam em cascade, de propósito:
--
--   orders.user_id -> profiles            addresses.user_id -> profiles
--   points_transactions.user_id           brand_followers.user_id
--
-- São dados de uma pessoa, e apagar a conta de um COMPRADOR levar junto
-- os endereços e os pontos dela é o comportamento que se espera — é o
-- que uma solicitação de exclusão de conta pede.
--
-- Mas repare no `orders.user_id`: apagar um comprador apaga os pedidos
-- dele, que também são o registro de venda da marca. Travar isso
-- impediria apagar conta de quem já comprou, o que esbarra em direito de
-- exclusão de dados. Não dá para resolver só com chave estrangeira: o
-- caminho certo é anonimizar o pedido em vez de apagar. Fica anotado
-- aqui como dívida consciente, não como esquecimento.
--
--
-- SE ALGUMA COISA JÁ ESTIVER QUEBRADA
--
-- Trocar para `restrict` exige que não haja linha órfã. Como as chaves
-- atuais são cascade, órfã não existe — mas se o banco recusar a troca,
-- é sinal de inconsistência anterior e vale me mostrar o erro inteiro em
-- vez de forçar.
-- ---------------------------------------------------------------------


-- Busca o nome real de cada constraint em vez de assumir o padrão
-- (`brands_owner_id_fkey`): se alguma foi recriada à mão com outro nome,
-- um `drop constraint` fixo falharia e a migração não aplicaria nada.
do $$
declare
  v_nome text;
begin
  -- 1. brands.owner_id -> profiles
  select con.conname into v_nome
    from pg_constraint con
    join pg_class      rel on rel.oid = con.conrelid
    join pg_attribute  att on att.attrelid = rel.oid and att.attnum = con.conkey[1]
   where con.contype = 'f'
     and rel.relname = 'brands'
     and att.attname = 'owner_id';

  if v_nome is null then
    raise exception 'Não achei a chave estrangeira de brands.owner_id';
  end if;

  execute format('alter table brands drop constraint %I', v_nome);
  alter table brands
    add constraint brands_owner_id_fkey
    foreign key (owner_id) references profiles(id) on delete restrict;
  raise notice 'brands.owner_id: % -> restrict', v_nome;

  -- 2. orders.brand_id -> brands
  select con.conname into v_nome
    from pg_constraint con
    join pg_class      rel on rel.oid = con.conrelid
    join pg_attribute  att on att.attrelid = rel.oid and att.attnum = con.conkey[1]
   where con.contype = 'f'
     and rel.relname = 'orders'
     and att.attname = 'brand_id';

  if v_nome is null then
    raise exception 'Não achei a chave estrangeira de orders.brand_id';
  end if;

  execute format('alter table orders drop constraint %I', v_nome);
  alter table orders
    add constraint orders_brand_id_fkey
    foreign key (brand_id) references brands(id) on delete restrict;
  raise notice 'orders.brand_id: % -> restrict', v_nome;
end $$;


-- ---------------------------------------------------------------------
-- CONFERÊNCIA — é esta saída que eu preciso ver.
--
-- Esperado: duas linhas, as duas com acao = 'RESTRICT'.
--
--   brands  owner_id  -> profiles  RESTRICT
--   orders  brand_id  -> brands    RESTRICT
--
-- Se vier 'CASCADE' em alguma, a migração não aplicou — provavelmente
-- havia texto selecionado no editor na hora do Run.
-- ---------------------------------------------------------------------
select rel.relname                          as tabela,
       att.attname                          as coluna,
       alvo.relname                         as aponta_para,
       case con.confdeltype
         when 'c' then 'CASCADE'
         when 'r' then 'RESTRICT'
         when 'a' then 'NO ACTION'
         when 'n' then 'SET NULL'
         else con.confdeltype::text
       end                                  as acao
  from pg_constraint con
  join pg_class     rel  on rel.oid  = con.conrelid
  join pg_class     alvo on alvo.oid = con.confrelid
  join pg_attribute att  on att.attrelid = rel.oid and att.attnum = con.conkey[1]
 where con.contype = 'f'
   and ((rel.relname = 'brands' and att.attname = 'owner_id')
     or (rel.relname = 'orders' and att.attname = 'brand_id'))
 order by rel.relname;
