-- ---------------------------------------------------------------------
-- ROLLBACK da 0017
--
-- Remove a função. NÃO toca em dado nenhum: marcas e documentos já
-- criados continuam exatamente onde estão.
--
-- ATENÇÃO: se o app que chama `criar_marca` estiver no ar, remover a
-- função QUEBRA o cadastro de marca. Volte o código junto (`git revert`
-- do merge) ou republique a versão anterior antes de rodar isto.
-- ---------------------------------------------------------------------

drop function if exists public.criar_marca(text, text);

select case when exists (
         select 1 from pg_proc p
           join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public' and p.proname = 'criar_marca')
       then 'AINDA EXISTE — algo falhou'
       else 'OK: criar_marca removida. Nenhum dado foi tocado.'
       end as resultado;
