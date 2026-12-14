-- ---------------------------------------------------------------------
-- ROLLBACK da 0016 (conclusão)
--
-- QUANDO USAR: se remover a coluna tiver quebrado algo que você precisa
-- de volta no ar agora — por exemplo, se precisar republicar a versão
-- ANTIGA do app, que grava cnpj_cpf em brands.
--
-- ELE RECRIA A COLUNA PÚBLICA. Ou seja, reabre o vazamento de propósito,
-- como medida temporária. Não use como "limpeza": o lugar certo do dado
-- é brand_private.
--
-- Roda em transação. Pode rodar de novo sem efeito duplicado.
-- ---------------------------------------------------------------------

begin;

alter table public.brands add column if not exists cnpj_cpf text;

update public.brands b
   set cnpj_cpf = bp.cnpj_cpf
  from public.brand_private bp
 where bp.brand_id = b.id
   and bp.cnpj_cpf is not null;

-- brand_private NÃO é apagada aqui, de propósito: enquanto você decide,
-- o dado fica nos dois lugares. Perder dado por causa de um rollback
-- apressado é pior que ter uma tabela sobrando. Para removê-la depois,
-- conscientemente, use supabase/rollback/0015_desfazer.sql.

commit;

select count(*) filter (where cnpj_cpf is not null) as valores_de_volta_em_brands
  from public.brands;
