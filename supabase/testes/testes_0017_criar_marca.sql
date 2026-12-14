-- ---------------------------------------------------------------------
-- TESTES da 0017 (criar_marca) e da RLS de brand_private
--
-- ISTO NÃO É UMA MIGRATION. Não altera estrutura e não deixa dado.
-- O nome começa com `testes_` justamente para não ser confundido com os
-- arquivos de supabase/migrations/.
--
-- ONDE RODAR: painel do Supabase > SQL Editor, editor vazio.
-- RODE DEPOIS da 0015 e da 0017.
--
-- NÃO DEIXA NADA PARA TRÁS: tudo roda dentro de uma transação que
-- termina em `rollback`.
--
--
-- POR QUE CADA TESTE TROCA DE PAPEL
--
-- O SQL Editor roda como `postgres`, que é superusuário — e para
-- superusuário a RLS NEM É CONSULTADA. Um teste de permissão rodando
-- assim passa sempre, inclusive quando a proteção não existe. A versão
-- anterior deste arquivo tinha esse defeito nos testes 1, 2 e 6: eles
-- provavam que o SQL compila, não que a RLS pega.
--
-- Agora toda operação que precisa provar permissão roda com
-- `set local role authenticated`, que é o papel que o PostgREST usa
-- quando o app manda o token. O `request.jwt.claims` é de onde
-- auth.uid() lê. Juntos, reproduzem o que acontece de verdade.
--
-- `reset role` só nos pontos onde é preciso ser dono da tabela (a
-- restrição temporária do teste de atomicidade), e volta logo depois.
--
--
-- COMO LER: cada teste imprime "PASSOU" ou "FALHOU". Procure FALHOU.
-- ---------------------------------------------------------------------

begin;

do $$
declare
  v_dono      uuid;
  v_outro     uuid;
  v_marca     uuid;
  v_marca_rls uuid;
  v_doc       text;
  v_conta     integer;
  v_erro      text;
  v_falhas    integer := 0;
  v_pode      boolean;
begin
  -- Os ids são colhidos AGORA, como admin: `authenticated` não lê
  -- auth.users, e com razão.
  select b.owner_id into v_dono
    from public.brands b
   where b.owner_id is not null
   order by b.created_at
   limit 1;

  select u.id into v_outro
    from auth.users u
   where u.id is distinct from v_dono
   limit 1;

  if v_dono is null then
    raise exception 'Sem marca com dono no banco: nao da para testar.';
  end if;

  -- =================================================================
  -- 0. Privilégios da função, no catálogo
  --
  -- Resposta definitiva: toda função nasce com EXECUTE para PUBLIC, e
  -- anon herda de PUBLIC. Se o revoke da 0017 não tiver pego, sai aqui.
  -- =================================================================
  select has_function_privilege('anon', 'public.criar_marca(text, text)', 'EXECUTE')
    into v_pode;

  if v_pode then
    v_falhas := v_falhas + 1;
    raise notice 'FALHOU  0a. anon TEM EXECUTE em criar_marca';
  else
    raise notice 'PASSOU  0a. anon nao tem EXECUTE em criar_marca';
  end if;

  select has_function_privilege('authenticated', 'public.criar_marca(text, text)', 'EXECUTE')
    into v_pode;

  if v_pode then
    raise notice 'PASSOU  0b. authenticated tem EXECUTE';
  else
    v_falhas := v_falhas + 1;
    raise notice 'FALHOU  0b. authenticated NAO tem EXECUTE — o app nao cadastra';
  end if;

  select p.prosecdef into v_pode
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'criar_marca';

  if v_pode then
    v_falhas := v_falhas + 1;
    raise notice 'FALHOU  0c. criar_marca esta SECURITY DEFINER';
  else
    raise notice 'PASSOU  0c. criar_marca esta SECURITY INVOKER';
  end if;

  -- =================================================================
  -- A partir daqui, tudo como usuario comum logado.
  -- =================================================================
  perform set_config('request.jwt.claims',
                     json_build_object('sub', v_dono)::text, true);
  execute 'set local role authenticated';

  -- =================================================================
  -- 1. Cadastro de marca COM documento, sob RLS
  -- =================================================================
  v_marca := public.criar_marca('TESTE automatizado com doc', '12345678901');

  select cnpj_cpf into v_doc
    from public.brand_private where brand_id = v_marca;

  if v_marca is not null and v_doc = '12345678901' then
    raise notice 'PASSOU  1. marca e documento gravados numa chamada, sob RLS';
  else
    v_falhas := v_falhas + 1;
    raise notice 'FALHOU  1. marca=% documento=%', v_marca, v_doc;
  end if;

  -- =================================================================
  -- 2. Cadastro SEM documento (permitido pelo fluxo atual)
  -- =================================================================
  v_marca := public.criar_marca('TESTE automatizado sem doc', null);

  select count(*) into v_conta
    from public.brand_private where brand_id = v_marca;

  if v_marca is not null and v_conta = 0 then
    raise notice 'PASSOU  2. marca sem documento, sem linha vazia em brand_private';
  else
    v_falhas := v_falhas + 1;
    raise notice 'FALHOU  2. marca=% linhas_privadas=%', v_marca, v_conta;
  end if;

  v_marca := public.criar_marca('TESTE automatizado doc vazio', '   ');
  select count(*) into v_conta
    from public.brand_private where brand_id = v_marca;

  if v_conta = 0 then
    raise notice 'PASSOU 2b. documento so com espacos nao cria linha';
  else
    v_falhas := v_falhas + 1;
    raise notice 'FALHOU 2b. criou linha para documento vazio';
  end if;

  -- =================================================================
  -- 3. ATOMICIDADE: se brand_private falhar, a marca NAO pode existir
  --
  -- A restrição temporária precisa de dono da tabela, então aqui — e só
  -- aqui — volto a admin. A chamada em si roda como authenticated.
  -- =================================================================
  execute 'reset role';
  alter table public.brand_private
    add constraint teste_forcar_falha check (cnpj_cpf <> 'FORCAR_FALHA');
  execute 'set local role authenticated';

  begin
    v_marca := public.criar_marca('TESTE atomicidade', 'FORCAR_FALHA');
    v_falhas := v_falhas + 1;
    raise notice 'FALHOU  3. deveria ter levantado excecao e nao levantou';
  exception when others then
    -- O handler é um savepoint: desfaz até aqui. Se a atomicidade
    -- funciona, a marca também foi desfeita.
    select count(*) into v_conta
      from public.brands where name = 'TESTE atomicidade';

    if v_conta = 0 then
      raise notice 'PASSOU  3. documento falhou e a marca NAO ficou criada (atomico)';
    else
      v_falhas := v_falhas + 1;
      raise notice 'FALHOU  3. marca ficou criada sem documento — cadastro pela metade';
    end if;
  end;

  execute 'reset role';
  alter table public.brand_private drop constraint teste_forcar_falha;

  -- =================================================================
  -- 4. Usuario NAO autenticado
  -- =================================================================
  perform set_config('request.jwt.claims', null, true);
  execute 'set local role authenticated';

  begin
    v_marca := public.criar_marca('TESTE sem sessao', '999');
    v_falhas := v_falhas + 1;
    raise notice 'FALHOU  4. criou marca sem sessao';
  exception when others then
    get stacked diagnostics v_erro = message_text;
    raise notice 'PASSOU  4. recusado sem sessao (%)', left(v_erro, 60);
  end;

  -- =================================================================
  -- 5. Acesso ao documento de OUTRA marca
  -- =================================================================
  execute 'reset role';
  perform set_config('request.jwt.claims',
                     json_build_object('sub', v_dono)::text, true);
  execute 'set local role authenticated';

  v_marca_rls := public.criar_marca('TESTE alheia', '55566677788');

  if v_outro is null then
    raise notice 'PULADO  5. so existe um usuario no projeto; sem com quem testar';
  else
    execute 'reset role';
    perform set_config('request.jwt.claims',
                       json_build_object('sub', v_outro)::text, true);
    execute 'set local role authenticated';

    select count(*) into v_conta
      from public.brand_private where brand_id = v_marca_rls;

    if v_conta = 0 then
      raise notice 'PASSOU 5a. outro usuario NAO le o documento alheio';
    else
      v_falhas := v_falhas + 1;
      raise notice 'FALHOU 5a. outro usuario leu documento alheio';
    end if;

    update public.brand_private set cnpj_cpf = 'INVADIDO'
     where brand_id = v_marca_rls;
    get diagnostics v_conta = row_count;

    if v_conta = 0 then
      raise notice 'PASSOU 5b. outro usuario NAO altera o documento alheio';
    else
      v_falhas := v_falhas + 1;
      raise notice 'FALHOU 5b. outro usuario alterou documento alheio';
    end if;
  end if;

  -- =================================================================
  -- 6. O proprietario atualiza o proprio documento, sob RLS
  -- =================================================================
  execute 'reset role';
  perform set_config('request.jwt.claims',
                     json_build_object('sub', v_dono)::text, true);
  execute 'set local role authenticated';

  update public.brand_private set cnpj_cpf = '00011122233'
   where brand_id = v_marca_rls;
  get diagnostics v_conta = row_count;

  select cnpj_cpf into v_doc
    from public.brand_private where brand_id = v_marca_rls;

  if v_conta = 1 and v_doc = '00011122233' then
    raise notice 'PASSOU  6. dono atualiza o proprio documento, sob RLS';
  else
    v_falhas := v_falhas + 1;
    raise notice 'FALHOU  6. linhas=% valor=%', v_conta, v_doc;
  end if;

  execute 'reset role';

  -- =================================================================
  raise notice '-----------------------------------------------';
  if v_falhas = 0 then
    raise notice 'RESULTADO: todos passaram.';
  else
    raise notice 'RESULTADO: % teste(s) FALHARAM.', v_falhas;
  end if;
  raise notice 'Nada foi gravado: o rollback abaixo desfaz tudo.';
end $$;

rollback;


-- ---------------------------------------------------------------------
-- CONFERÊNCIA pós-rollback — garante que o teste não deixou sujeira.
-- Esperado: zero nas duas colunas.
-- ---------------------------------------------------------------------
select (select count(*) from public.brands where name like 'TESTE %')
         as marcas_de_teste_que_sobraram,
       (select count(*) from pg_constraint where conname = 'teste_forcar_falha')
         as restricao_temporaria_que_sobrou;
