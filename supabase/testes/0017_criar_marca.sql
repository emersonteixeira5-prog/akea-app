-- ---------------------------------------------------------------------
-- TESTES da 0017 (criar_marca) e da RLS de brand_private
--
-- ONDE RODAR: painel do Supabase > SQL Editor, editor vazio.
-- RODE DEPOIS da 0015 e da 0017.
--
-- NÃO DEIXA NADA PARA TRÁS. Tudo roda dentro de uma transação que
-- termina em `rollback`: as marcas de teste são criadas, conferidas e
-- desfeitas. Nenhum dado seu é alterado.
--
-- COMO LER O RESULTADO: cada teste imprime um NOTICE começando com
-- "PASSOU" ou "FALHOU". Procure por FALHOU. No fim sai um resumo.
--
-- Os testes simulam usuários logados trocando `request.jwt.claims`, que
-- é de onde auth.uid() lê. É a mesma coisa que o PostgREST faz quando o
-- app manda o token.
-- ---------------------------------------------------------------------

begin;

do $$
declare
  v_dono     uuid;
  v_outro    uuid;
  v_marca    uuid;
  v_doc      text;
  v_conta    integer;
  v_erro     text;
  v_falhas   integer := 0;
  v_marca_rls uuid;
begin
  -- Dois usuários reais do projeto: o dono de alguma marca, e outro
  -- qualquer, para os testes de acesso cruzado.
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
  -- 1. Cadastro de marca COM documento
  -- =================================================================
  perform set_config('request.jwt.claims',
                     json_build_object('sub', v_dono)::text, true);

  v_marca := public.criar_marca('TESTE automatizado com doc', '12345678901');

  select cnpj_cpf into v_doc
    from public.brand_private where brand_id = v_marca;

  if v_marca is not null and v_doc = '12345678901' then
    raise notice 'PASSOU  1. marca criada e documento gravado na mesma chamada';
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
    raise notice 'PASSOU  2. marca criada sem documento, sem linha vazia em brand_private';
  else
    v_falhas := v_falhas + 1;
    raise notice 'FALHOU  2. marca=% linhas_privadas=%', v_marca, v_conta;
  end if;

  -- 2b. String vazia nao vira linha (seria indistinguivel de "nao informou")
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
  -- Forco a falha com uma restricao temporaria. Ela some junto com o
  -- rollback no fim do arquivo.
  -- =================================================================
  alter table public.brand_private
    add constraint teste_forcar_falha check (cnpj_cpf <> 'FORCAR_FALHA');

  begin
    v_marca := public.criar_marca('TESTE atomicidade', 'FORCAR_FALHA');
    v_falhas := v_falhas + 1;
    raise notice 'FALHOU  3. a chamada deveria ter levantado excecao e nao levantou';
  exception when others then
    -- O handler acima e um savepoint: desfaz ate aqui. Se a atomicidade
    -- funciona, a marca tambem foi desfeita.
    select count(*) into v_conta
      from public.brands where name = 'TESTE atomicidade';

    if v_conta = 0 then
      raise notice 'PASSOU  3. documento falhou e a marca NAO foi criada (atomico)';
    else
      v_falhas := v_falhas + 1;
      raise notice 'FALHOU  3. marca ficou criada sem o documento — cadastro pela metade';
    end if;
  end;

  alter table public.brand_private drop constraint teste_forcar_falha;

  -- =================================================================
  -- 4. Usuario NAO autenticado
  -- =================================================================
  perform set_config('request.jwt.claims', null, true);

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
  perform set_config('request.jwt.claims',
                     json_build_object('sub', v_dono)::text, true);
  v_marca_rls := public.criar_marca('TESTE alheia', '55566677788');

  if v_outro is null then
    raise notice 'PULADO  5. so existe um usuario no projeto; sem com quem testar';
  else
    -- Troca de usuario. A RLS passa a valer para o outro.
    perform set_config('request.jwt.claims',
                       json_build_object('sub', v_outro)::text, true);
    execute 'set local role authenticated';

    select count(*) into v_conta
      from public.brand_private where brand_id = v_marca_rls;

    if v_conta = 0 then
      raise notice 'PASSOU 5a. outro usuario NAO le o documento da marca alheia';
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

    execute 'reset role';
  end if;

  -- =================================================================
  -- 6. O proprietario atualiza o proprio documento
  -- =================================================================
  perform set_config('request.jwt.claims',
                     json_build_object('sub', v_dono)::text, true);

  update public.brand_private set cnpj_cpf = '00011122233'
   where brand_id = v_marca_rls;

  select cnpj_cpf into v_doc
    from public.brand_private where brand_id = v_marca_rls;

  if v_doc = '00011122233' then
    raise notice 'PASSOU  6. dono atualiza o proprio documento';
  else
    v_falhas := v_falhas + 1;
    raise notice 'FALHOU  6. dono nao conseguiu atualizar (valor=%)', v_doc;
  end if;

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
-- Esperado: 0.
-- ---------------------------------------------------------------------
select count(*) as marcas_de_teste_que_sobraram
  from public.brands where name like 'TESTE %';
