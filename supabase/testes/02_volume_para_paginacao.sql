-- ---------------------------------------------------------------------
-- PRÉ-REQUISITO: volume para a SEGUNDA página existir
--
-- Sem isto não dá para testar paginação: nenhuma lista do projeto real
-- passa de 20 linhas, então a primeira página é sempre a última e o
-- botão "Carregar mais" nunca aparece.
--
-- Rode DEPOIS de `01_dados_minimos.sql`, num projeto DESCARTÁVEL.
--
-- O QUE ELE SEMEIA, E POR QUÊ ASSIM
--
-- 25 peças: 20 é o tamanho da página, então 25 dá uma página cheia mais
-- um resto — que é onde os defeitos de limite aparecem. Com 40 (duas
-- páginas exatas) um erro de borda passa despercebido.
--
-- E, de propósito, com EMPATE de created_at: cinco peças por instante.
-- Empate é o caso que o desempate por `id` existe para resolver, e sem
-- empate no banco o teste não testa nada. Foi exatamente o que me
-- aconteceu ao tentar provar isso em produção: lá as nove peças têm
-- datas distintas, e a ordem saiu igual com e sem desempate.
--
-- Nada de pedidos aqui. `order_items` tem o gatilho
-- `guard_order_item_disponivel`, que trava a linha do produto e recusa
-- peça fora de 'active'; semear pedidos a mão passaria por cima de uma
-- regra de negócio em vez de exercitá-la. Pedido de teste se cria pelo
-- app, pelo checkout, que é o caminho que se quer testar.
-- ---------------------------------------------------------------------

do $$
declare
  v_marca  uuid;
  v_marcas integer;
  v_base   timestamptz := now() - interval '30 days';
begin
  -- TRAVA 1: só roda onde `01_dados_minimos.sql` rodou. Produção não tem
  -- marca com este nome.
  select id into v_marca from public.brands where name = 'Marca de teste';
  if v_marca is null then
    raise exception
      'ABORTADO: nao achei a marca "Marca de teste". Rode 01_dados_minimos.sql '
      'antes. Se voce esta num projeto que NAO e o descartavel, pare aqui.';
  end if;

  -- TRAVA 2: projeto descartável tem pouca marca. Produção tinha 15 na
  -- última conferência. Muita marca = este não é um banco de teste.
  select count(*) into v_marcas from public.brands;
  if v_marcas > 5 then
    raise exception
      'ABORTADO: % marcas neste banco. Um projeto descartavel tem poucas. '
      'Isto parece producao — nada foi gravado.', v_marcas;
  end if;

  -- Já semeado? Não duplica.
  if exists (select 1 from public.products
              where brand_id = v_marca and name like 'Peca de volume %') then
    raise notice 'Ja semeado: nada a fazer.';
    return;
  end if;

  insert into public.products (brand_id, name, description, price_cents, status, is_unique_piece, created_at)
  select v_marca,
         'Peca de volume ' || lpad(n::text, 2, '0'),
         'Semeada por 02_volume_para_paginacao.sql',
         1000 + n * 100,
         'active',
         true,
         -- div(n-1,5): cinco peças compartilham o MESMO created_at. É o
         -- empate que o desempate por id tem de resolver.
         v_base + (div(n - 1, 5) || ' hours')::interval
    from generate_series(1, 25) as n;

  raise notice 'Semeadas 25 pecas em 5 instantes (5 por instante).';
end $$;


-- CONFERÊNCIA 1 — esperado: 25 peças, 5 instantes, 5 por instante.
select count(*)                   as pecas_semeadas,
       count(distinct created_at) as instantes
  from public.products
 where name like 'Peca de volume %';


-- CONFERÊNCIA 2 — o teste que importa.
--
-- Rode VÁRIAS vezes e compare as saídas: com o desempate a ordem tem de
-- ser idêntica em todas. Depois troque `order by created_at desc, id
-- desc` por `created_at desc` sozinho e rode várias vezes de novo —
-- sem o desempate a ordem PODE variar, e é essa variação que faz a
-- mesma peça cair em duas páginas e outra em nenhuma.
--
-- Se não variar, NÃO conclua que o desempate é dispensável: o
-- PostgreSQL não promete ordem nenhuma entre linhas empatadas, e o
-- plano muda quando a tabela cresce. Defeito não observado não é
-- defeito ausente.
select row_number() over () as posicao, left(id::text, 6) as id, name
  from (
    select id, name
      from public.products
     where name like 'Peca de volume %'
     order by created_at desc, id desc
     limit 20 offset 0        -- página 1; use offset 20 para a página 2
  ) p;
