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
-- sumiriam em silêncio. Por isso ela recolhe antes de conferir.
--
-- Mas recolher NÃO pode sobrescrever: se a marca já tem documento em
-- brand_private, aquele é o mais recente — veio do app novo ou do
-- perfil da marca. A cópia só preenche onde o lado privado está nulo.
--
-- E quando os dois lados têm valor DIFERENTE, não existe regra
-- automática que saiba qual é o certo. Nesse caso ela aborta e diz
-- quais marcas precisam de resolução manual, sem copiar nem apagar.
-- ---------------------------------------------------------------------

begin;

-- 1. DIVERGÊNCIAS primeiro: antes de copiar qualquer coisa -------------
-- Marca que tem valor nos DOIS lugares, e diferentes, é conflito real:
-- não existe regra automática que saiba qual dos dois é o certo. O
-- antigo pode ser o correto (digitação recente no app velho) ou o
-- privado pode ser (correção feita no perfil). Adivinhar aqui seria
-- apagar o documento certo de alguém.
do $$
declare
  v_conflitos integer;
  v_lista     text;
begin
  select count(*), string_agg(b.name, ', ' order by b.name)
    into v_conflitos, v_lista
    from public.brands b
    join public.brand_private bp on bp.brand_id = b.id
   where b.cnpj_cpf  is not null
     and bp.cnpj_cpf is not null
     and bp.cnpj_cpf is distinct from b.cnpj_cpf;

  if v_conflitos > 0 then
    raise exception
      'ABORTADO: % marca(s) com documento DIFERENTE nos dois lugares, '
      'precisam de resolucao manual: %. Nada foi copiado nem apagado. '
      'Decida qual valor vale, acerte brand_private, e rode de novo.',
      v_conflitos, v_lista;
  end if;
end $$;


-- 2. Recolher SÓ o que falta ------------------------------------------
-- Entre a 0015 e a publicação do app novo, quem está no ar é o código
-- ANTIGO, que grava na coluna velha. Essas marcas têm o documento só lá.
--
-- O `where` do `do update` é o ponto todo: copia apenas quando o lado
-- privado está NULO. Valor privado já preenchido NUNCA é sobrescrito —
-- ele é o mais recente, veio do app novo ou do perfil da marca.
insert into public.brand_private (brand_id, cnpj_cpf)
select id, cnpj_cpf from public.brands where cnpj_cpf is not null
on conflict (brand_id) do update
   set cnpj_cpf   = excluded.cnpj_cpf,
       updated_at = now()
 where public.brand_private.cnpj_cpf is null;


-- 3. Conferir ANTES de apagar, valor a valor ---------------------------
-- Aqui ABORTA. Se um só documento não estiver preservado, a transação
-- inteira é desfeita e a coluna continua intacta.
do $$
declare
  nao_preservados integer;
  orfaos          integer;
  total           integer;
begin
  -- Todo valor da coluna antiga tem que existir em brand_private com o
  -- mesmo conteúdo. Depois do passo 1 não há divergência possível, então
  -- o que sobrar aqui é falha de cópia.
  select count(*) into nao_preservados
    from public.brands b
   where b.cnpj_cpf is not null
     and not exists (
       select 1 from public.brand_private bp
        where bp.brand_id = b.id
          and bp.cnpj_cpf is not distinct from b.cnpj_cpf);

  if nao_preservados > 0 then
    raise exception
      'ABORTADO: % documento(s) da coluna antiga nao preservado(s) em '
      'brand_private. Nada foi apagado.', nao_preservados;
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

  select count(*) into total
    from public.brand_private where cnpj_cpf is not null;

  raise notice 'Conferido: % documento(s) em brand_private. Pode apagar.', total;
end $$;


-- 4. Agora sim, a coluna sai da tabela pública -------------------------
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
