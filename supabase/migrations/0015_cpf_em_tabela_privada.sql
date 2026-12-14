-- ---------------------------------------------------------------------
-- 0015 — Tira o CPF de dentro da tabela pública
--
-- ONDE RODAR: painel do Supabase > SQL Editor, editor vazio.
-- Roda inteira numa transação: ou tudo passa, ou nada muda.
-- Pode rodar de novo sem efeito duplicado.
--
--
-- O PROBLEMA, COMPROVADO EM 14/12/2026
--
-- A política de leitura de brands é `using (true)` (schema.sql:227) —
-- liberada para todo mundo. A coluna cnpj_cpf vai junto. Uma requisição
-- HTTP SEM NENHUM LOGIN devolvia o campo preenchido.
--
-- Das 15 marcas, 2 tinham valor, e uma delas com 11 dígitos: formato de
-- CPF, documento de pessoa física. O app PEDE esse dado no cadastro
-- (CadastroScreen.tsx:66) e NUNCA o exibe em lugar nenhum — dado pessoal
-- coletado, publicado e jamais usado.
--
--
-- POR QUE TABELA SEPARADA, E NÃO PRIVILÉGIO POR COLUNA
--
-- Esconder UMA coluna de uma tabela cuja leitura é pública exige
-- privilégio de SELECT por coluna. Mas foi exatamente isso que quebrou o
-- app em 09/12 (ver 0014): com privilégio por coluna, TODA coluna criada
-- depois nasce de fora da lista, e o PostgREST recusa `select=*` inteiro.
-- Trocaríamos um vazamento por uma armadilha permanente.
--
-- RLS também não resolve sozinha: ela filtra LINHAS, não colunas. Não há
-- política capaz de dizer "esta linha sim, mas sem esta coluna".
--
-- Movendo o dado para uma tabela própria, a coluna some de brands e o
-- problema deixa de existir: `select=*` em brands continua funcionando
-- para sempre, e a linha nova é protegida por RLS comum, que é a
-- ferramenta certa para "só o dono vê".
--
-- Sem view e sem SECURITY DEFINER de propósito: os dois contornam a RLS
-- de quem consulta, e aqui não há nada que justifique esse risco.
-- ---------------------------------------------------------------------

begin;

-- 1. A tabela privada ------------------------------------------------
create table if not exists public.brand_private (
  brand_id   uuid primary key references public.brands(id) on delete cascade,
  cnpj_cpf   text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

comment on table public.brand_private is
  'Dados de cadastro da marca que NUNCA podem ser públicos. Separada de '
  'brands porque brands tem leitura liberada para todos. Só o dono lê e '
  'escreve. Ver migration 0015.';

alter table public.brand_private enable row level security;


-- 2. Quem pode o quê ---------------------------------------------------
-- Só o dono da marca. Nem outro usuário logado, nem visitante.
-- Comprador NÃO entra aqui: nenhuma compra precisa do CPF da marca.
drop policy if exists "brand_private_select_dono" on public.brand_private;
create policy "brand_private_select_dono" on public.brand_private
  for select using (
    exists (select 1 from public.brands b
             where b.id = brand_private.brand_id
               and b.owner_id = auth.uid())
  );

drop policy if exists "brand_private_insert_dono" on public.brand_private;
create policy "brand_private_insert_dono" on public.brand_private
  for insert with check (
    exists (select 1 from public.brands b
             where b.id = brand_private.brand_id
               and b.owner_id = auth.uid())
  );

drop policy if exists "brand_private_update_dono" on public.brand_private;
create policy "brand_private_update_dono" on public.brand_private
  for update using (
    exists (select 1 from public.brands b
             where b.id = brand_private.brand_id
               and b.owner_id = auth.uid())
  ) with check (
    exists (select 1 from public.brands b
             where b.id = brand_private.brand_id
               and b.owner_id = auth.uid())
  );

-- Sem política de DELETE de propósito: apagar marca não é operação do
-- app, e privilégio sem política é porta destrancada à toa. A linha
-- some sozinha junto com a marca, pelo cascade da chave estrangeira.

-- Privilégio NA TABELA, não coluna a coluna — a lição da 0014.
-- Quem limita as LINHAS são as políticas acima.
grant select, insert, update on public.brand_private to authenticated;
-- anon não recebe nada: nem o privilégio, quanto mais a linha.


-- 3. Levar o dado para lá, sem perder nada ----------------------------
insert into public.brand_private (brand_id, cnpj_cpf)
select id, cnpj_cpf from public.brands where cnpj_cpf is not null
on conflict (brand_id) do update set cnpj_cpf   = excluded.cnpj_cpf,
                                     updated_at = now();


-- 4. Conferir ANTES de apagar ------------------------------------------
-- Se um só valor não tiver chegado, a transação inteira é desfeita e a
-- coluna original continua intacta. Apagar sem conferir seria perder
-- dado de verdade por causa de um erro de digitação meu.
do $$
declare
  na_origem  integer;
  no_destino integer;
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
      'ABORTADO: % valor(es) na origem, % copiado(s). Nada foi apagado.',
      na_origem, no_destino;
  end if;

  raise notice 'Conferido: % valor(es) copiado(s) com o mesmo conteudo.', no_destino;
end $$;


-- 5. Agora sim, a coluna sai da tabela pública -------------------------
alter table public.brands drop column if exists cnpj_cpf;

commit;


-- ---------------------------------------------------------------------
-- CONFERÊNCIA — rode depois, o resultado é o que eu preciso ver
--
-- Esperado: uma linha por marca que tinha o dado, com tem_valor = true,
-- e a coluna sumida de brands.
-- ---------------------------------------------------------------------
select bp.brand_id,
       b.name                                   as marca,
       (bp.cnpj_cpf is not null)                as tem_valor,
       length(regexp_replace(bp.cnpj_cpf, '\D', '', 'g')) as digitos
  from public.brand_private bp
  join public.brands b on b.id = bp.brand_id
 order by b.name;

select case when exists (
         select 1 from information_schema.columns
          where table_schema = 'public'
            and table_name   = 'brands'
            and column_name  = 'cnpj_cpf')
       then 'AINDA EXISTE em brands — algo falhou'
       else 'OK: cnpj_cpf saiu da tabela publica'
       end as resultado;
