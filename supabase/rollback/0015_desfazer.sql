-- ---------------------------------------------------------------------
-- ROLLBACK da migration 0015 — devolve o cnpj_cpf para brands
--
-- QUANDO USAR: só se a 0015 tiver quebrado alguma coisa que você precise
-- de volta no ar agora. Ela RECRIA a coluna pública — ou seja, reabre o
-- vazamento de propósito, como medida temporária.
--
-- NÃO use como "limpeza". O lugar certo do dado é a tabela privada.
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

-- A tabela privada NÃO é apagada aqui, de propósito: enquanto você
-- decide, o dado fica nos dois lugares. Perder dado por causa de um
-- rollback apressado é pior que ter uma tabela sobrando.
--
-- Para apagá-la depois, conscientemente:
--   drop table public.brand_private;

commit;

select count(*) filter (where cnpj_cpf is not null) as valores_de_volta_em_brands
  from public.brands;
