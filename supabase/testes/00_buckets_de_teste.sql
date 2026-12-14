-- ---------------------------------------------------------------------
-- PRÉ-REQUISITO: cria os buckets de Storage no projeto DESCARTÁVEL
--
-- Rode ANTES da 0008. Não é migration: no projeto real os buckets foram
-- criados a mão pelo painel, e por isso nunca entraram no repositório.
--
-- POR QUE ISTO PRECISA EXISTIR
--
-- A 0008 e a 0011 fazem `update storage.buckets ... where id = '...'`.
-- Se o bucket não existir, o update acerta ZERO linhas e **não dá erro
-- nenhum**. A migration "passa", e o teto de tamanho e a leitura pública
-- simplesmente não são aplicados. É a pior forma de falhar: silenciosa.
--
-- `public = false` aqui de propósito: quem decide isso é a 0008, e assim
-- dá para ver se ela realmente fez efeito.
-- ---------------------------------------------------------------------

insert into storage.buckets (id, name, public)
values ('Logos',           'Logos',           false),
       ('Videos',          'Videos',          false),
       ('avatars',         'avatars',         false),
       ('product-photos',  'product-photos',  false),
       ('result-photos',   'result-photos',   false),
       -- Órfão do módulo de doações, removido do app. Está aqui só
       -- porque a 0008 ainda o cita; ver item C5 da auditoria.
       ('donation-photos', 'donation-photos', false)
on conflict (id) do nothing;


-- CONFERÊNCIA — esperado: 6 linhas, todas com publico = false.
-- Depois da 0008 e da 0011, rode de novo: publico vira true e os tetos
-- passam a 25 MB (Videos) e 2 MB (o resto).
select id                              as bucket,
       public                          as publico,
       coalesce(file_size_limit / 1024 / 1024, 0) as teto_mb
  from storage.buckets
 order by id;
