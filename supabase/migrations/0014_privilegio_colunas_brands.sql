-- ---------------------------------------------------------------------
-- 0014 — Conserta o privilégio por coluna em brands
--
-- ONDE RODAR: painel do Supabase > SQL Editor. Editor vazio, nada
-- selecionado. Pode rodar de novo sem efeito duplicado.
--
-- RODE JUNTO COM O 0013. Sem este arquivo, os campos de pagamento que o
-- 0013 cria existem mas a marca não consegue salvar neles.
--
--
-- O QUE ACONTECEU
--
-- Logo depois do 0013, salvar o perfil da marca passou a dar erro. A
-- tela mostrava só "Não foi possível salvar"; o que o banco devolvia era:
--
--   42501 — permission denied for table brands
--   hint: GRANT UPDATE ON public.brands TO authenticated;
--
-- Não é RLS. É privilégio de tabela, que é uma camada antes dela.
--
-- O diagnóstico, feito com dois PATCH na mesma sessão:
--
--   update tocando só colunas antigas  -> 204, funciona
--   update tocando uma coluna nova     -> 403, 42501
--
-- Ou seja: o privilégio de UPDATE em brands foi concedido COLUNA A
-- COLUNA, não na tabela. Coluna criada depois nasce de fora da lista, e
-- como o Postgres recusa o comando inteiro quando uma das colunas não
-- tem permissão, o update todo morre.
--
-- Isso não é um problema deste campo. É uma armadilha que ia disparar em
-- TODA coluna nova de brands, para sempre, com uma mensagem que não
-- aponta para a causa.
--
--
-- POR QUE CONCEDER NA TABELA É SEGURO AQUI
--
-- Privilégio diz "pode escrever nesta tabela". Quem decide EM QUAIS
-- LINHAS é a RLS, que está ligada em brands (schema.sql:208) com:
--
--   brands_update_own  using (auth.uid() = owner_id)
--
-- Então conceder UPDATE na tabela não deixa ninguém editar a marca de
-- outra pessoa: continua valendo a política de dono. O que muda é só
-- que coluna nova deixa de nascer bloqueada.
--
-- DELETE fica de fora de propósito: não existe política de delete em
-- brands, ninguém apaga marca pelo app, e conceder privilégio sem
-- política é deixar uma porta destrancada que não precisa existir.
-- ---------------------------------------------------------------------

grant select, insert, update on public.brands to authenticated;


-- ---------------------------------------------------------------------
-- CONFERÊNCIA 1 — o privilégio agora é de tabela?
--
-- Esperado: três linhas (SELECT, INSERT, UPDATE) com nivel = 'TABELA'.
-- Se aparecer 'SO ALGUMAS COLUNAS', não aplicou.
-- ---------------------------------------------------------------------
select g.privilege_type                                   as privilegio,
       case when exists (
         select 1 from information_schema.table_privileges tp
          where tp.table_name = 'brands'
            and tp.grantee = 'authenticated'
            and tp.privilege_type = g.privilege_type
       ) then 'TABELA' else 'SO ALGUMAS COLUNAS' end      as nivel
  from (select unnest(array['SELECT','INSERT','UPDATE']) as privilege_type) g;


-- ---------------------------------------------------------------------
-- CONFERÊNCIA 2 — a mesma armadilha existe em outra tabela?
--
-- Lista as tabelas onde 'authenticated' tem UPDATE em COLUNAS mas não na
-- tabela inteira. Cada uma dessas vai quebrar do mesmo jeito no dia em
-- que ganhar uma coluna nova.
--
-- ATENÇÃO: aparecer nessa lista NÃO significa que a tabela deve receber
-- o mesmo grant. Rodado em 09/12/2026, apareceu `profiles` — e ali o
-- privilégio por coluna é PROPOSITAL, não um descuido.
--
-- Verificado na sessão de um usuário real, escrevendo o mesmo valor que
-- já estava lá (portanto sem alterar nada):
--
--   PATCH profiles { full_name }      -> 204, grava
--   PATCH profiles { impact_points }  -> 403, bloqueado
--
-- É isso que impede alguém de pôr impact_points: 999999 na própria linha
-- — a política profiles_update_own deixa a pessoa editar a PRÓPRIA linha,
-- e o checkout concede desconto de pontos × 10. O app só LÊ esses pontos;
-- quem os escreve é a função finalizar_compra, que roda com privilégio
-- próprio.
--
-- Em brands não havia coluna sensível assim, e por isso conceder na
-- tabela foi seguro lá. Em profiles, conceder na tabela seria abrir um
-- desconto infinito. Se profiles ganhar uma coluna nova, o certo é
-- conceder NAQUELA COLUNA, nunca na tabela.
-- ---------------------------------------------------------------------
select distinct cp.table_name                             as tabela,
       'tem UPDATE por coluna, mas nao na tabela'         as situacao
  from information_schema.column_privileges cp
 where cp.grantee = 'authenticated'
   and cp.privilege_type = 'UPDATE'
   and cp.table_schema = 'public'
   and not exists (
     select 1 from information_schema.table_privileges tp
      where tp.table_name = cp.table_name
        and tp.table_schema = 'public'
        and tp.grantee = 'authenticated'
        and tp.privilege_type = 'UPDATE'
   )
 order by 1;
