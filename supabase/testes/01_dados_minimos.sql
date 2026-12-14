-- ---------------------------------------------------------------------
-- PRÉ-REQUISITO: dado mínimo para os testes rodarem
--
-- Rode DEPOIS de todas as migrations e DEPOIS de criar os dois usuários
-- pelo painel (Authentication > Users > Add user).
--
-- POR QUE OS USUÁRIOS NÃO SÃO CRIADOS AQUI
--
-- `auth.users` é gerenciada pelo Supabase: hash de senha, identidades,
-- confirmação de e-mail. Inserir linha ali na mão funciona às vezes e
-- quebra de formas difíceis de diagnosticar. Criar pelo painel é o
-- caminho suportado — e de quebra exercita o gatilho
-- `on_auth_user_created`, que é parte do que se quer testar.
--
-- O QUE OS TESTES PRECISAM
--
--   * DOIS usuários — o segundo é o que prova que um não lê o documento
--     do outro. Com um só, o teste 5 é PULADO e a RLS não é verificada.
--   * UMA marca com dono, para `testes_0017` ter de onde partir.
--
-- Este arquivo roda como admin no SQL Editor, então a RLS é ignorada —
-- o que aqui é o que se quer: é preparação, não teste.
-- ---------------------------------------------------------------------

do $$
declare
  v_dono    uuid;
  v_usuarios integer;
begin
  select count(*) into v_usuarios from auth.users;

  if v_usuarios < 2 then
    raise exception
      'Faltam usuarios: existem %, sao necessarios 2. Crie em '
      'Authentication > Users > Add user antes de rodar este arquivo.',
      v_usuarios;
  end if;

  -- O gatilho handle_new_user deve ter criado o profile de cada um.
  if (select count(*) from public.profiles) < v_usuarios then
    raise exception
      'O gatilho on_auth_user_created nao criou profile para todos: '
      '% usuario(s), % profile(s). O schema.sql nao foi aplicado inteiro.',
      v_usuarios, (select count(*) from public.profiles);
  end if;

  select id into v_dono from auth.users order by created_at limit 1;

  insert into public.brands (owner_id, name, pickup_address)
  select v_dono, 'Marca de teste', 'Endereco de teste'
   where not exists (select 1 from public.brands where name = 'Marca de teste');

  raise notice 'Pronto: % usuario(s), 1 marca de teste.', v_usuarios;
end $$;


-- CONFERÊNCIA — esperado: usuarios >= 2, profiles = usuarios, marcas >= 1
select (select count(*) from auth.users)      as usuarios,
       (select count(*) from public.profiles) as profiles,
       (select count(*) from public.brands)   as marcas;
