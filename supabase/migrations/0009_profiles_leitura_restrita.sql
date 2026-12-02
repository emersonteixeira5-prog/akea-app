-- ---------------------------------------------------------------------
-- 0009 — Fecha a leitura pública da tabela profiles
--
-- Hoje vale `profiles_select_all ... using (true)`: a chave anon, que vai
-- dentro do bundle web e do APK, lê nome completo, cidade e saldo de
-- pontos de TODOS os cadastrados, sem login. Conferido por sondagem: oito
-- linhas devolvidas sem sessão nenhuma.
--
-- Quem precisa ler perfil de outra pessoa, no app de hoje:
--   - o próprio dono, em sete telas (todas com .eq('id', <própio id>));
--   - a marca, só o NOME do doador, em duas telas — Fila de doações e
--     Postar resultado, as duas via `donations.select('*, profiles(full_name)')`.
-- Nenhuma tela lê perfil de terceiro fora disso, e nada lê perfil sem
-- estar logado. Então a regra fica: o próprio, mais o doador que tem
-- doação com a marca de quem está perguntando.
--
-- A checagem vai numa função SECURITY DEFINER de propósito: dentro de uma
-- política, uma subconsulta em `donations` ainda passaria pela RLS de
-- `donations`, e a política ficaria dependendo de outra política para
-- funcionar — frágil de manter e difícil de depurar quando quebra.
--
-- Onde rodar: painel do Supabase > SQL Editor > New query > Run.
-- Pode rodar mais de uma vez.
-- ---------------------------------------------------------------------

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

-- O execute vai para anon também, não por descuido: a política abaixo
-- chama a função em toda leitura de profiles, e sem permissão a consulta
-- anônima falharia com "permission denied for function" em vez de
-- simplesmente não devolver linha. Para anon, auth.uid() é nulo e o
-- exists() é falso — a função não entrega nada.
revoke all on function public.pode_ver_perfil_do_doador(uuid) from public;
grant execute on function public.pode_ver_perfil_do_doador(uuid) to anon, authenticated;

drop policy if exists "profiles_select_all" on profiles;
drop policy if exists "profiles_select_proprio_ou_doador" on profiles;

create policy "profiles_select_proprio_ou_doador"
  on profiles for select
  using (
    auth.uid() = id
    or public.pode_ver_perfil_do_doador(id)
  );

-- `profiles_update_own` fica como está: ninguém mexe no perfil alheio.

-- ---------------------------------------------------------------------
-- Conferência. Esperado: duas linhas (o select novo e o update antigo),
-- e NENHUMA chamada "profiles_select_all".
-- ---------------------------------------------------------------------
select policyname, cmd, qual
  from pg_policies
 where schemaname = 'public'
   and tablename = 'profiles'
 order by policyname;
