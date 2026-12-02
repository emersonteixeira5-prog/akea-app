-- =====================================================================
-- Foto que faltava: "Colar de Retalhos Trançado" (Akea)
-- =====================================================================
-- Rodar no SQL Editor, com NADA selecionado no editor.
--
-- POR QUE: depois do 0023 o catálogo ficou com 107 peças e apenas esta
-- sem photo_url — ela vem do seed 0004, que entrou de propósito sem
-- foto. No app isso vira card com placeholder cinza no meio de 106
-- cards com imagem, e é justamente o tipo de detalhe que chama atenção
-- numa avaliação.
--
-- A foto é do mesmo lote verificado do 0023 (acervo livre do Unsplash,
-- testada carregando em 800x800) e não está em uso por nenhuma outra
-- peça.
--
-- Idempotente: só preenche onde ainda está nulo, então rodar de novo
-- não sobrescreve nada.
-- =====================================================================

update products p
set photo_url = 'https://images.unsplash.com/photo-1655111379423-b85edc4da9ac?w=800&h=800&fit=crop'
from brands b
where p.brand_id = b.id
  and b.name = 'Akea'
  and p.name = 'Colar de Retalhos Trançado'
  and p.photo_url is null;

-- ---------------------------------------------------------------------
-- Conferência — deve voltar zero linhas
-- ---------------------------------------------------------------------
select b.name as marca, p.name as peca_sem_foto
from products p
join brands b on b.id = p.brand_id
where p.photo_url is null
order by b.name;
