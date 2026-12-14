-- ---------------------------------------------------------------------
-- 0016 — CONCLUSÃO: remove cnpj_cpf da tabela pública
--
-- ONDE RODAR: painel do Supabase > SQL Editor, editor vazio.
-- Roda inteira numa transação.
--
-- SÓ RODE DEPOIS DE:
--   1. a 0015 ter rodado;
--   2. o app atualizado estar NO AR;
--   3. você ter cadastrado uma marca de teste com documento e visto o
--      valor aparecer em brand_private.
--
-- Rodar isto com o app ANTIGO no ar quebra o cadastro de marca inteiro:
-- aquele código grava cnpj_cpf em brands, e a inserção falha por
-- completo — a marca nem chega a ser criada.
--
-- ESTA MIGRATION RODA UMA VEZ SÓ. Depois dela a coluna não existe mais,
-- e o passo 1 abaixo lê exatamente essa coluna: uma segunda execução
-- falha com "column does not exist". A falha é segura (acontece dentro
-- da transação, nada muda), mas é erro, não "sem efeito".
--
--
-- POR QUE O PASSO 1 EXISTE
--
-- Entre a 0015 e a publicação do app novo, quem está no ar ainda é o
-- código ANTIGO — e ele grava em brands.cnpj_cpf, não em brand_private.
-- Toda marca cadastrada nessa janela tem o documento SÓ na coluna velha.
--
-- Se esta migration apenas validasse e apagasse, esses documentos
-- sumiriam em silêncio. Por isso ela recopia antes de conferir.
-- ---------------------------------------------------------------------

begin;

-- 1. Recolher o que entrou pela coluna antiga na janela ----------------
-- `coalesce` para não sobrescrever com null: se a marca já tem o valor
-- em brand_private e a coluna velha está vazia, o que vale é o de lá.
insert into public.brand_private (brand_id, cnpj_cpf)
select id, cnpj_cpf from public.brands where cnpj_cpf is not null
on conflict (brand_id) do update
   set cnpj_cpf   = coalesce(excluded.cnpj_cpf, public.brand_private.cnpj_cpf),
       updated_at = now();


-- 2. Conferir ANTES de apagar, valor a valor ---------------------------
-- Aqui ABORTA. Se um só valor não tiver chegado com o mesmo conteúdo, a
-- transação inteira é desfeita e a coluna continua intacta. Apagar sem
-- conferir seria perder dado de verdade por um erro meu.
do $$
declare
  na_origem  integer;
  no_destino integer;
  orfaos     integer;
begin
  select count(*) into na_origem
    from public.brands where cnpj_cpf is not null;

  select count(*) into no_destino
    from public.brand_private bp
    join public.brands b on b.id = bp.brand_id
   where bp.cnpj_cpf is not null
     and bp.cnpj_cpf is not distinct from b.cnpj_cpf;

  if na_origem <> no_destino then
    raise exception
      'ABORTADO: % valor(es) na coluna antiga, % com conteudo igual em '
      'brand_private. Nada foi apagado.', na_origem, no_destino;
  end if;

  -- Linha em brand_private cuja marca sumiu não deveria existir: o
  -- cascade da chave estrangeira cuida disso. Se existir, há algo
  -- errado que eu quero ver antes de apagar qualquer coisa.
  select count(*) into orfaos
    from public.brand_private bp
   where not exists (select 1 from public.brands b where b.id = bp.brand_id);

  if orfaos > 0 then
    raise exception
      'ABORTADO: % linha(s) em brand_private sem marca correspondente. '
      'Nada foi apagado.', orfaos;
  end if;

  raise notice 'Conferido: % valor(es) preservado(s). Pode apagar.', no_destino;
end $$;


-- 3. Agora sim, a coluna sai da tabela pública -------------------------
alter table public.brands drop column cnpj_cpf;

commit;


-- ---------------------------------------------------------------------
-- CONFERÊNCIA — rode depois
-- ---------------------------------------------------------------------
select case when exists (
         select 1 from information_schema.columns
          where table_schema = 'public'
            and table_name   = 'brands'
            and column_name  = 'cnpj_cpf')
       then 'AINDA EXISTE em brands — algo falhou'
       else 'OK: cnpj_cpf saiu da tabela publica'
       end as coluna_antiga;

select count(*) as documentos_preservados
  from public.brand_private where cnpj_cpf is not null;
