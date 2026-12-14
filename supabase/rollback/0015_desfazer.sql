-- ---------------------------------------------------------------------
-- ROLLBACK da 0015 (preparação)
--
-- QUANDO USAR: se a 0015 tiver criado algum problema e você quiser
-- voltar ao estado anterior ANTES de publicar o app novo.
--
-- É seguro: nesta altura `brands.cnpj_cpf` ainda existe e ainda tem os
-- valores originais — a 0015 copiou, não moveu. Apagar brand_private
-- aqui não perde documento nenhum.
--
-- NÃO USE DEPOIS DA 0016. Depois dela a coluna antiga não existe mais e
-- brand_private é o único lugar onde os documentos estão: rodar isto
-- apagaria todos. Para desfazer a 0016, use 0016_desfazer.sql PRIMEIRO.
-- ---------------------------------------------------------------------

-- Trava de segurança: recusa rodar se a coluna antiga já tiver sido
-- removida, porque aí este arquivo destruiria o único dado restante.
do $$
begin
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public'
       and table_name   = 'brands'
       and column_name  = 'cnpj_cpf')
  then
    raise exception
      'RECUSADO: brands.cnpj_cpf nao existe, entao a 0016 ja rodou e '
      'brand_private e o unico lugar com os documentos. Rode '
      '0016_desfazer.sql antes deste arquivo.';
  end if;
end $$;

drop table if exists public.brand_private;

select 'brand_private removida. Os documentos seguem em brands.cnpj_cpf.'
       as resultado;
