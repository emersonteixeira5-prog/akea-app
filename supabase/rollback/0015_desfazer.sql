-- ---------------------------------------------------------------------
-- ROLLBACK da 0015 (preparação)
--
-- QUANDO USAR: se a 0015 tiver criado algum problema e você quiser
-- voltar ao estado anterior.
--
-- ELE APAGA brand_private. Por isso, antes de apagar, DEVOLVE para
-- brands.cnpj_cpf qualquer documento que só exista no lado privado —
-- senão perderia o que o app novo gravou.
--
-- ATENÇÃO: devolver valor para brands.cnpj_cpf REABRE A LEITURA PÚBLICA
-- daqueles documentos, porque aquela coluna é lida sem login. É o preço
-- de voltar ao estado anterior, e é intencional: um rollback restaura o
-- que havia, inclusive o defeito.
--
-- Roda em transação: ou tudo passa, ou nada muda.
-- ---------------------------------------------------------------------

begin;

-- 1. Recusar se a 0016 já tiver passado --------------------------------
-- Sem a coluna antiga, brand_private é o ÚNICO lugar com os documentos,
-- e apagá-la seria perder todos.
do $$
begin
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public'
       and table_name   = 'brands'
       and column_name  = 'cnpj_cpf')
  then
    raise exception
      'RECUSADO: brands.cnpj_cpf nao existe, entao a 0016 ja rodou e '
      'brand_private e o unico lugar com os documentos. Rode '
      '0016_desfazer.sql antes deste arquivo.';
  end if;
end $$;


-- 2. Conflito: valor diferente dos dois lados --------------------------
-- Não existe regra automática que saiba qual é o certo. Abortar é a
-- única resposta honesta.
do $$
declare
  v_conflitos integer;
  v_lista     text;
begin
  select count(*), string_agg(b.name, ', ' order by b.name)
    into v_conflitos, v_lista
    from public.brand_private bp
    join public.brands b on b.id = bp.brand_id
   where bp.cnpj_cpf is not null
     and b.cnpj_cpf  is not null
     and bp.cnpj_cpf is distinct from b.cnpj_cpf;

  if v_conflitos > 0 then
    raise exception
      'ABORTADO: % marca(s) com documento DIFERENTE nos dois lugares: %. '
      'Decida qual vale antes de desfazer. Nada foi alterado.',
      v_conflitos, v_lista;
  end if;
end $$;


-- 3. Devolver o que só existe no lado privado --------------------------
-- É o caso das marcas cadastradas pelo app NOVO: o documento nunca
-- passou pela coluna antiga.
update public.brands b
   set cnpj_cpf = bp.cnpj_cpf
  from public.brand_private bp
 where bp.brand_id = b.id
   and bp.cnpj_cpf is not null
   and b.cnpj_cpf  is null;


-- 4. Conferir ANTES de apagar ------------------------------------------
do $$
declare
  nao_preservados integer;
  total           integer;
begin
  select count(*) into nao_preservados
    from public.brand_private bp
    join public.brands b on b.id = bp.brand_id
   where bp.cnpj_cpf is not null
     and b.cnpj_cpf is distinct from bp.cnpj_cpf;

  if nao_preservados > 0 then
    raise exception
      'ABORTADO: % documento(s) de brand_private nao chegaram a '
      'brands.cnpj_cpf. Nada foi apagado.', nao_preservados;
  end if;

  -- Linha privada sem marca correspondente não deveria existir pelo
  -- cascade. Se existir, o documento dela não tem para onde voltar.
  select count(*) into nao_preservados
    from public.brand_private bp
   where bp.cnpj_cpf is not null
     and not exists (select 1 from public.brands b where b.id = bp.brand_id);

  if nao_preservados > 0 then
    raise exception
      'ABORTADO: % documento(s) em brand_private sem marca '
      'correspondente, sem para onde voltar. Nada foi apagado.',
      nao_preservados;
  end if;

  select count(*) into total
    from public.brands where cnpj_cpf is not null;

  raise notice 'Conferido: % documento(s) em brands.cnpj_cpf. Pode apagar a tabela privada.', total;
end $$;


-- 5. Agora sim ---------------------------------------------------------
drop table public.brand_private;

commit;

select count(*) filter (where cnpj_cpf is not null) as documentos_em_brands,
       'brand_private removida. Leitura publica REABERTA de proposito.' as aviso
  from public.brands;
