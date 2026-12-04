-- ---------------------------------------------------------------------
-- 0009 — Fecha a leitura pública da tabela profiles
--
-- Este arquivo junta o que antes estava separado em 0009 e 0010. Nenhum
-- dos dois chegou a surtir efeito no banco, então não há o que preservar:
-- rodar só este resolve. Pode rodar mais de uma vez sem estragar nada.
--
-- ONDE RODAR: painel do Supabase > SQL Editor > New query > cole tudo >
-- Run. Com o editor vazio antes de colar e NADA selecionado na hora de
-- clicar em Run: com uma seleção ativa o editor manda só o trecho
-- selecionado, e foi exatamente isso que fez o 0004 parecer ter rodado
-- sem ter rodado.
--
--
-- O PROBLEMA
--
-- Vale hoje `profiles_select_all ... using (true)`. A chave anon — que
-- vai dentro do bundle da web e dentro do APK, e portanto está nas mãos
-- de qualquer pessoa — lê nome completo, cidade e saldo de pontos de
-- TODOS os cadastrados, sem login nenhum. Conferido por sondagem agora,
-- 02/12/2026: sete linhas devolvidas sem sessão.
--
--
-- QUEM PRECISA LER PERFIL DE OUTRA PESSOA, no app de hoje
--
--   - o próprio dono, em oito telas, todas com .eq('id', <próprio id>):
--     RootNavigator, PerfilScreen (duas), PontosImpactoScreen,
--     CarrinhoScreen, CheckoutScreen, CompletarPerfilUsuarioScreen e
--     CompletarPerfilMarcaScreen;
--   - a marca, e só o NOME do doador, em duas telas — Fila de doações e
--     Postar resultado, as duas via
--     `donations.select('*, profiles(full_name)')`.
--
-- Nenhuma tela lê perfil de terceiro fora disso, e nenhuma lê perfil sem
-- estar logada (auditado linha por linha em 02/12/2026). Daí a regra que
-- fica: o próprio perfil, mais o doador que tem doação com a marca de
-- quem está perguntando.
--
--
-- POR QUE A CHECAGEM VAI NUMA FUNÇÃO, E NÃO DENTRO DA POLÍTICA
--
-- Dentro de uma política, uma subconsulta em `donations` ainda passaria
-- pela RLS de `donations` — a política de profiles ficaria dependendo de
-- outra política para funcionar. Frágil de manter e difícil de depurar
-- quando quebra. SECURITY DEFINER resolve isso: a função enxerga a
-- tabela por conta própria.
-- ---------------------------------------------------------------------


-- 1. A função de checagem.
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

-- O execute vai para anon também, e não por descuido: a política abaixo
-- chama a função em TODA leitura de profiles, inclusive a anônima. Sem a
-- permissão, a consulta anônima falharia com "permission denied for
-- function" em vez de simplesmente não devolver linha — barulho inútil
-- no lugar de uma recusa limpa. Para anon, auth.uid() é nulo, o exists()
-- é falso e a função não entrega nada.
revoke all on function public.pode_ver_perfil_do_doador(uuid) from public;
grant execute on function public.pode_ver_perfil_do_doador(uuid) to anon, authenticated;


-- 2. Derruba toda política de SELECT que estiver em profiles, pelo nome
--    que ela tiver.
--
--    Por que varrer em vez de derrubar "profiles_select_all" pelo nome:
--    o schema.sql deste repositório foi em parte reconstruído por
--    sondagem, então ele não é a lista completa do que vive no banco.
--    Pode haver uma segunda política de leitura criada direto no painel,
--    com outro nome — o padrão que o painel sugere é "Enable read access
--    for all users", com espaços e maiúsculas. O format(%I) cita o nome,
--    então nome assim também cai.
--
--    Políticas de escrita não são tocadas. E uma com cmd = ALL também
--    não: derrubá-la levaria junto a permissão de escrita. Se existir,
--    ela aparece na conferência do fim, para ser olhada com calma.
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
--
--    `profiles_update_own` fica como está: ninguém mexe no perfil alheio.
create policy "profiles_select_proprio_ou_doador"
  on profiles for select
  using (
    auth.uid() = id
    or public.pode_ver_perfil_do_doador(id)
  );


-- ---------------------------------------------------------------------
-- CONFERÊNCIA — é esta saída que eu preciso ver para confirmar.
--
-- Esperado no primeiro resultado: UMA linha de SELECT, chamada
-- profiles_select_proprio_ou_doador, mais as de UPDATE que já existiam.
-- Se aparecer qualquer linha com cmd = 'ALL', me mostre: essa é a que
-- pode estar abrindo a leitura por outro caminho.
--
-- Esperado no segundo: uma linha, a função, com security_definer = true.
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
