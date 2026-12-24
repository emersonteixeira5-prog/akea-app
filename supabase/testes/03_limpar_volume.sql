-- ---------------------------------------------------------------------
-- Desfaz o `02_volume_para_paginacao.sql`.
--
-- Apaga SÓ o que aquele arquivo semeou, reconhecido pelo nome. Não toca
-- em nenhuma outra peça, nem em marca, pedido ou usuário.
--
-- As mesmas duas travas: sem a marca de teste, ou com marcas demais,
-- recusa-se a rodar.
-- ---------------------------------------------------------------------

do $$
declare
  v_marcas   integer;
  v_apagadas integer;
begin
  if not exists (select 1 from public.brands where name = 'Marca de teste') then
    raise exception 'ABORTADO: nao achei a marca "Marca de teste". Isto nao parece o projeto descartavel.';
  end if;

  select count(*) into v_marcas from public.brands;
  if v_marcas > 5 then
    raise exception 'ABORTADO: % marcas. Isto parece producao — nada foi apagado.', v_marcas;
  end if;

  -- Peça que já entrou em pedido tem `order_items` apontando para ela
  -- SEM cascade, e o apagamento falha — corretamente. Se acontecer, é
  -- porque a peça foi comprada durante o teste: deixe-a.
  delete from public.products where name like 'Peca de volume %';
  get diagnostics v_apagadas = row_count;
  raise notice 'Apagadas % pecas semeadas.', v_apagadas;
end $$;

-- CONFERÊNCIA — esperado: 0
select count(*) as sobraram from public.products where name like 'Peca de volume %';
