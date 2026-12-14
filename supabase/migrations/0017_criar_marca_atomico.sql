-- ---------------------------------------------------------------------
-- 0017 — criar_marca: as duas inserções do cadastro viram uma só
--
-- ONDE RODAR: painel do Supabase > SQL Editor, editor vazio.
-- Pode rodar de novo sem efeito duplicado.
--
-- DEPENDE DA 0015 (precisa de brand_private). Independe da 0016: a
-- função não toca em brands.cnpj_cpf, então funciona antes e depois de
-- a coluna antiga ser removida.
--
-- ORDEM: 0015 -> 0017 -> publicar o app -> conferir -> 0016.
-- A 0017 tem que vir ANTES de publicar: o app novo chama esta função, e
-- publicar sem ela quebra o cadastro de marca inteiro.
--
--
-- O PROBLEMA
--
-- O cadastro fazia duas inserções separadas, do cliente: primeiro
-- `brands`, depois `brand_private`. Se a segunda falhasse — rede caindo,
-- privilégio faltando, qualquer coisa — a marca ficava criada SEM o
-- documento, e não havia como fornecê-lo depois: o campo só existia na
-- tela de cadastro. Cadastro pela metade, sem caminho de volta.
--
--
-- POR QUE ISTO RESOLVE
--
-- O corpo de uma função plpgsql roda dentro da transação de quem
-- chamou. Uma chamada `.rpc()` do app é UMA instrução, então se
-- qualquer linha daqui levantar exceção, tudo é desfeito: as duas
-- inserções acontecem, ou nenhuma acontece. Não existe estado
-- intermediário para o app ter que limpar depois.
--
--
-- POR QUE *NÃO* É SECURITY DEFINER
--
-- SECURITY DEFINER faria a função rodar com os poderes de quem a criou,
-- ignorando a RLS de quem chama — e aí o controle de acesso passaria a
-- depender de eu não errar dentro do corpo dela.
--
-- Em SECURITY INVOKER (o padrão, declarado aqui de propósito), ela roda
-- como o próprio usuário: `auth.uid()` é ele, e AS DUAS políticas de
-- insert continuam valendo normalmente. A atomicidade vem da transação,
-- não de privilégio extra. Nada é contornado.
--
-- `search_path = ''` e tudo qualificado com `public.`: assim nenhum
-- objeto plantado em outro schema pode se passar por um destes.
-- ---------------------------------------------------------------------

-- Em transação: criar a função e ajustar quem pode chamá-la tem que
-- ser uma coisa só. Toda função nasce com EXECUTE para PUBLIC, então
-- uma falha entre o `create` e o `revoke` deixaria exatamente o
-- buraco que o revoke existe para fechar.
begin;

create or replace function public.criar_marca(
  p_nome      text,
  p_documento text default null
)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  -- O dono NUNCA vem do aplicativo. Vem da sessão, e só.
  -- Aceitar owner_id como parâmetro deixaria qualquer pessoa logada
  -- criar marca no nome de outra — a política de insert barraria, mas
  -- o certo é o parâmetro não existir.
  v_dono uuid := auth.uid();
  v_id   uuid;
begin
  if v_dono is null then
    raise exception 'Nao autenticado: criar_marca exige uma sessao valida.'
      using errcode = '28000';
  end if;

  if coalesce(btrim(p_nome), '') = '' then
    raise exception 'O nome da marca e obrigatorio.'
      using errcode = '22023';
  end if;

  insert into public.brands (owner_id, name)
       values (v_dono, btrim(p_nome))
    returning id into v_id;

  -- Documento é opcional: o fluxo de hoje permite cadastrar marca sem
  -- ele, e a tela do perfil deixa preencher depois. String vazia não
  -- vira linha — guardar '' seria indistinguível de "não informou".
  if coalesce(btrim(p_documento), '') <> '' then
    insert into public.brand_private (brand_id, cnpj_cpf)
         values (v_id, btrim(p_documento));
  end if;

  return v_id;
end;
$$;

comment on function public.criar_marca(text, text) is
  'Cria a marca e o documento privado numa transacao so. SECURITY '
  'INVOKER: a RLS de quem chama continua valendo. Dono vem de '
  'auth.uid(), nunca do aplicativo. Ver migration 0017.';


-- Primeiro tirar, depois dar. No PostgreSQL toda função nasce com
-- EXECUTE para PUBLIC — ou seja, sem este revoke, anon poderia chamar.
-- A função barraria por auth.uid() ser nulo, mas depender disso é
-- deixar a porta destrancada e confiar na tranca de dentro.
revoke all on function public.criar_marca(text, text) from public;
revoke all on function public.criar_marca(text, text) from anon;

grant execute on function public.criar_marca(text, text) to authenticated;

commit;


-- ---------------------------------------------------------------------
-- CONFERÊNCIA — rode depois
--
-- Esperado: security_type = INVOKER, e quem_pode_executar listando
-- apenas authenticated (e o dono da função).
-- ---------------------------------------------------------------------
select p.proname                                   as funcao,
       case when p.prosecdef then 'DEFINER (ERRADO!)' else 'INVOKER' end as security_type,
       pg_get_function_identity_arguments(p.oid)   as argumentos,
       coalesce(array_to_string(p.proacl, ' | '), '(sem ACL — PUBLIC pode!)') as quem_pode_executar
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public' and p.proname = 'criar_marca';
