-- ---------------------------------------------------------------------
-- 0010 — Fecha profiles sem depender do nome da política
--
-- Por que existe este arquivo: depois de rodar o 0009, a sondagem
-- anônima ainda devolveu as mesmas 8 linhas de `profiles`. Conferi que
-- não é a RLS desligada — um insert anônimo de propósito voltou
-- 42501 "new row violates row-level security policy", ou seja, a RLS
-- está ligada e avaliando políticas. Então sobrou uma política de
-- SELECT permissiva de pé.
--
-- São duas explicações possíveis, e este arquivo cobre as duas:
--
--   1. o 0009 não chegou a rodar (erro no meio, ou o editor com algo
--      selecionado — foi o que aconteceu no 0004);
--   2. existe uma segunda política de leitura criada direto no painel,
--      com outro nome, que o `drop policy "profiles_select_all"` do
--      0009 não alcançou. O schema.sql deste repositório foi em parte
--      reconstruído por sondagem, então ele não é a lista completa do
--      que vive no banco.
--
-- A diferença deste para o 0009: em vez de derrubar UMA política pelo
-- nome, ele derruba TODA política de SELECT que estiver em `profiles`,
-- qualquer que seja o nome, e só então cria a nossa. Políticas de
-- escrita não são tocadas — e se houver alguma com cmd = ALL, ela
-- aparece na conferência do fim em vez de ser removida às cegas, porque
-- derrubar uma dessas levaria junto a permissão de escrita.
--
-- Pode rodar mais de uma vez. Onde: painel > SQL Editor > New query >
-- editor vazio, nada selecionado > Run.
-- ---------------------------------------------------------------------

-- 1. A função de checagem (igual à do 0009; recriar não custa nada).
create or replace function public.pode_ver_perfil_do_doador(p_profile uuid)
returns boolean
language sql
security definer
stable
set search_path = public
as $$
  select exists (
    select 1
      from donations d
      join brands b on b.id = d.brand_id
     where d.user_id = p_profile
       and b.owner_id = auth.uid()
  );
$$;

revoke all on function public.pode_ver_perfil_do_doador(uuid) from public;
grant execute on function public.pode_ver_perfil_do_doador(uuid) to anon, authenticated;

-- 2. Derruba toda política de SELECT de profiles, pelo nome que ela
--    tiver. `format(%I)` cita o nome, então nome com espaço ou
--    maiúscula (o padrão do painel é "Enable read access for all
--    users") também cai.
do $$
declare
  p record;
begin
  for p in
    select policyname
      from pg_policies
     where schemaname = 'public'
       and tablename  = 'profiles'
       and cmd = 'SELECT'
  loop
    raise notice 'derrubando política de select: %', p.policyname;
    execute format('drop policy %I on public.profiles', p.policyname);
  end loop;
end $$;

-- 3. A regra que fica: o próprio perfil, mais o nome do doador para a
--    marca que recebeu a doação. Nada além disso, para mais ninguém.
create policy "profiles_select_proprio_ou_doador"
  on profiles for select
  using (
    auth.uid() = id
    or public.pode_ver_perfil_do_doador(id)
  );

-- ---------------------------------------------------------------------
-- Conferência — é esta saída que eu preciso ver para confirmar.
--
-- Esperado no primeiro resultado: UMA linha de SELECT, chamada
-- profiles_select_proprio_ou_doador, e as de UPDATE que já existiam.
-- Se aparecer qualquer linha com cmd = 'ALL', me mostra: essa é a que
-- pode estar abrindo a leitura por outro caminho.
--
-- Esperado no segundo: uma linha, a função criada.
-- ---------------------------------------------------------------------
select policyname, cmd, qual
  from pg_policies
 where schemaname = 'public'
   and tablename = 'profiles'
 order by cmd, policyname;

select proname as funcao, prosecdef as security_definer
  from pg_proc
 where proname = 'pode_ver_perfil_do_doador'
   and pronamespace = 'public'::regnamespace;
