-- ---------------------------------------------------------------------
-- 0028 — As 12 marcas de volta na vitrine, com nome e logo
--
-- ONDE RODAR: painel do Supabase > SQL Editor > New query > cole tudo >
-- Run. Editor vazio antes de colar e NADA selecionado. Pode rodar de
-- novo sem duplicar.
--
-- Diferente do 0027, este NÃO precisa que você crie conta nenhuma antes.
-- Roda e as marcas aparecem.
--
--
-- POR QUE ESTE ARQUIVO EXISTE SE JÁ EXISTE O 0027
--
-- O 0027 dá a cada marca a sua própria dona, que é o certo a longo prazo
-- — mas exige 12 contas criadas uma a uma no painel antes de rodar.
--
-- Este aqui põe as 12 na sua conta e devolve a vitrine agora. É um passo
-- intermediário assumido, não um substituto: quando as contas reais
-- existirem, o 0027 move cada marca para a dona dela pelo e-mail, sem
-- recriar nada e sem perder o que elas tiverem preenchido. Os ids são os
-- mesmos nos dois arquivos exatamente para isso.
--
--
-- POR QUE ISTO NÃO QUEBRA A SUA CONTA DE MARCA
--
-- O app mostra a marca MAIS ANTIGA de cada dono (marcaAtual.ts:35). A
-- Amadeobussiness é de 02/12 e estas nascem hoje, então ela continua
-- sendo a sua marca no painel. Por isso nenhuma linha aqui define
-- created_at à mão: datar para trás é o que inverteria essa ordem e faria
-- o seu painel abrir numa marca de demonstração.
--
--
-- DE ONDE VEM CADA PEDAÇO
--
-- Nomes e categorias: seeds/0001_recria_marcas.sql, o registro do que
-- existia antes da perda de 14/09.
--
-- Logos: os 13 arquivos "Marcas de akea-NN.jpg.jpeg" que continuam no
-- bucket Logos — conferidos hoje, os 13 estão lá. O mapeamento arquivo ->
-- marca é o de seeds/0002_logos_marcas.sql. Eles sobreviveram porque
-- Storage e banco são separados: o cascade apagou as LINHAS da tabela,
-- nunca os arquivos.
--
--
-- ANTES DE RODAR, RODE O 0012
--
-- A migração 0012 é a trava que impede isto tudo de sumir de novo. Sem
-- ela, apagar um usuário no painel de Authentication continua levando
-- junto as marcas dele. Já aconteceu duas vezes, e foi o que apagou
-- estas mesmas 12.
-- ---------------------------------------------------------------------

do $$
declare
  -- Sua conta (a mesma da Amadeobussiness).
  v_owner uuid := '7164320d-5770-483f-9036-182fbfd65453';
  v_base  text := 'https://etpsmssnwlacpjdqbndf.supabase.co/storage/v1/object/public/Logos/';

  -- id | nome | arquivo do logo | categorias | instagram
  v_marcas text[] := array[
    'a1000001-0000-4000-8000-000000000001|Akea|Marcas de akea-13.jpg.jpeg|Acessórios,Bolsas,Roupas|@AKEA',
    'a1000002-0000-4000-8000-000000000002|Towa Dolls|Marcas de akea-01.jpg.jpeg|Bonecas|',
    'a1000003-0000-4000-8000-000000000003|Angela Morales|Marcas de akea-02.jpg.jpeg|Roupas|',
    'a1000004-0000-4000-8000-000000000004|ByG Bolsos y Accesorios|Marcas de akea-05.jpg.jpeg|Bolsas,Acessórios|',
    'a1000005-0000-4000-8000-000000000005|AK Fashion|Marcas de akea-08.jpg.jpeg|Roupas|',
    'a1000006-0000-4000-8000-000000000006|VL Diseños Innovadores|Marcas de akea-04.jpg.jpeg|Roupas|',
    'a1000007-0000-4000-8000-000000000007|Yasmin|Marcas de akea-03.jpg.jpeg|Roupas|',
    'a1000008-0000-4000-8000-000000000008|JJ Confecciones|Marcas de akea-06.jpg.jpeg|Roupas|',
    'a1000009-0000-4000-8000-000000000009|Rivieras Confección|Marcas de akea-12.jpg.jpeg|Roupas|',
    'a1000010-0000-4000-8000-000000000010|Diseños Amalia|Marcas de akea-10.jpg.jpeg|Roupas|',
    'a1000011-0000-4000-8000-000000000011|Confecciones Erica|Marcas de akea-09.jpg.jpeg|Roupas|',
    'a1000012-0000-4000-8000-000000000012|Mistura|Marcas de akea-07.jpg.jpeg|Roupas|'
  ];

  v_linha text;
  v_p     text[];
  v_feito integer := 0;
begin
  if not exists (select 1 from profiles where id = v_owner) then
    raise exception 'O perfil % não existe. Ajuste v_owner para uma conta sua que exista hoje.', v_owner;
  end if;

  foreach v_linha in array v_marcas loop
    v_p := string_to_array(v_linha, '|');

    insert into brands (id, owner_id, name, logo_url, categories, instagram)
    values (
      v_p[1]::uuid,
      v_owner,
      v_p[2],
      -- O nome do arquivo tem espaços e vai dentro de uma URL.
      v_base || replace(v_p[3], ' ', '%20'),
      string_to_array(v_p[4], ','),
      nullif(v_p[5], '')
    )
    on conflict (id) do update
      -- Nome, logo e categorias voltam ao padrão; bio, endereço de
      -- retirada e vídeo ficam como estiverem, para rodar de novo não
      -- apagar o que já tiver sido preenchido.
      set owner_id   = excluded.owner_id,
          name       = excluded.name,
          logo_url   = excluded.logo_url,
          categories = excluded.categories;

    v_feito := v_feito + 1;
  end loop;

  raise notice '% marcas criadas ou atualizadas', v_feito;
end $$;


-- ---------------------------------------------------------------------
-- CONFERÊNCIA — é esta saída que eu preciso ver.
--
-- Esperado: 15 linhas (as 12 + Sena, Amadeobussiness e dnlbyu), e "com
-- logo" em todas as 12 novas. A dnlbyu segue sem logo, que é o normal
-- dela.
--
-- A segunda consulta tem que mostrar marca_do_painel = Amadeobussiness.
-- Se mostrar outra coisa, me avise antes de usar o app: significa que
-- alguma marca ficou mais antiga que ela e o seu painel vai abrir errado.
-- ---------------------------------------------------------------------
select name                                                              as marca,
       case when logo_url is null then '--- SEM LOGO ---'
            else regexp_replace(logo_url, '^.*/', '') end                as logo,
       array_to_string(categories, ', ')                                 as categorias,
       to_char(created_at, 'DD/MM HH24:MI')                              as criada_em
  from brands
 order by created_at, id;

select (select count(*) from brands)                                     as total_de_marcas,
       (select name from brands
         where owner_id = '7164320d-5770-483f-9036-182fbfd65453'
         order by created_at, id limit 1)                                as marca_do_painel;
