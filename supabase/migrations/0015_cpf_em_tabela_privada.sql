-- ---------------------------------------------------------------------
-- 0015 — PREPARAÇÃO: cria a tabela privada e copia o CPF para lá
--
-- ONDE RODAR: painel do Supabase > SQL Editor, editor vazio.
-- Roda inteira numa transação. Pode rodar de novo sem efeito duplicado:
-- ela NÃO apaga nada.
--
-- ESTA É A PRIMEIRA DE DUAS. A 0016 é que remove a coluna antiga, e só
-- depois que o app novo estiver no ar. A sequência inteira está em
-- supabase/migrations/NOTAS_0015_cpf.md — leia antes de rodar.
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
-- Sem view e sem SECURITY DEFINER de propósito: os dois contornam a RLS
-- de quem consulta, e aqui não há nada que justifique esse risco.
--
--
-- O QUE ESTA MIGRATION *NÃO* RESOLVE AINDA
--
-- `brands.cnpj_cpf` continua existindo e continua PÚBLICA até a 0016.
-- Isso é o preço de implantar em duas etapas sem quebrar o cadastro: o
-- app que está no ar hoje ainda grava nessa coluna, e tirá-la agora
-- quebraria o cadastro de marca inteiro.
--
-- Ou seja: a exposição continua aberta durante a janela entre esta
-- migration e a 0016. Quanto menor essa janela, melhor.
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

-- Primeiro tirar, depois dar. O Supabase define privilégios padrão
-- para o schema public, então uma tabela recém-criada já NASCE com
-- privilégio para anon — mesmo que eu nunca o conceda. Não dá para
-- supor que o padrão é restritivo; tem que revogar explicitamente.
--
-- Para ser exato sobre o que isto é: NÃO está fechando um vazamento.
-- A RLS acima já barra o anon, porque nenhuma política dá linha a ele
-- — privilégio sem política não devolve nada. O que isto faz é tirar
-- uma permissão que nunca deveria existir, para que a proteção não
-- dependa de uma camada só. No dia em que alguém desabilitar a RLS
-- desta tabela para depurar algo, o anon continua sem acesso.
--
-- PUBLIC também: é o papel implícito do qual todos herdam, anon
-- inclusive, e é o que mais passa despercebido numa auditoria.
--
-- service_role fica de fora de propósito: é o papel administrativo do
-- painel, e revogar dele tiraria o seu próprio acesso à tabela.
revoke all on table public.brand_private from public;
revoke all on table public.brand_private from anon;

-- Privilégio NA TABELA, não coluna a coluna — a lição da 0014.
-- Quem limita as LINHAS são as políticas acima.
grant select, insert, update on public.brand_private to authenticated;


-- 3. Levar o dado para lá, sem perder nada ----------------------------
insert into public.brand_private (brand_id, cnpj_cpf)
select id, cnpj_cpf from public.brands where cnpj_cpf is not null
on conflict (brand_id) do update set cnpj_cpf   = excluded.cnpj_cpf,
                                     updated_at = now();


-- 4. Conferir que chegou tudo ----------------------------------------
-- Aqui não aborta: nada está sendo apagado, então um descompasso é
-- informação, não motivo para desfazer. Quem aborta é a 0016.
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

  raise notice 'Origem: % valor(es). Copiados com o mesmo conteudo: %.',
    na_origem, no_destino;

  if na_origem <> no_destino then
    raise notice 'ATENCAO: os numeros nao batem. A 0016 vai recusar o '
                 'drop enquanto isso nao for resolvido — que e o certo.';
  end if;
end $$;

commit;


-- ---------------------------------------------------------------------
-- CONFERÊNCIA — rode depois, o resultado é o que eu preciso ver
--
-- Esperado: uma linha por marca que tinha o dado, com tem_valor = true.
-- A coluna antiga AINDA EXISTE nesta etapa — é assim mesmo.
-- ---------------------------------------------------------------------
select bp.brand_id,
       b.name                                   as marca,
       (bp.cnpj_cpf is not null)                as tem_valor,
       length(regexp_replace(bp.cnpj_cpf, '\D', '', 'g')) as digitos
  from public.brand_private bp
  join public.brands b on b.id = bp.brand_id
 order by b.name;

select 'brand_private criada e populada. brands.cnpj_cpf CONTINUA '
       'existindo de proposito — quem remove e a 0016.' as resultado;
