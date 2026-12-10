-- ---------------------------------------------------------------------
-- 0027 — Recria as 12 marcas, cada uma com a sua própria conta
--
-- ONDE RODAR: painel do Supabase > SQL Editor. Mas LEIA O PASSO 1
-- PRIMEIRO: sozinho, este arquivo não cria marca nenhuma.
--
--
-- PASSO 1 — CRIAR AS 12 CONTAS (é seu, não dá para fazer por SQL)
--
-- Marca pertence a um perfil, e perfil pertence a um usuário de
-- autenticação: `brands.owner_id -> profiles.id -> auth.users.id`. Para
-- cada marca ter dona própria, cada uma precisa de uma conta de
-- verdade.
--
-- Inserir direto em `auth.users` por SQL é caminho de quebrar o login: a
-- tabela tem colunas de identidade e senha com formato próprio, e o
-- Supabase não garante nada para quem escreve nela à mão. Senha também
-- não é coisa que eu deva manusear.
--
-- No painel: Authentication > Users > Add user. Para cada uma das 12:
--   - e-mail: o da tabela abaixo (troque pelos reais se já tiver)
--   - senha: você escolhe, e guarda no seu gerenciador
--   - marque "Auto Confirm User", senão a conta nasce sem confirmar e
--     não entra no app
--
-- Assim que o usuário é criado, o gatilho `on_auth_user_created`
-- (schema.sql:36) cria o perfil sozinho. Este arquivo cuida do resto.
--
--
-- PASSO 2 — RODAR ISTO
--
-- Editor vazio antes de colar, NADA selecionado no Run. Pode rodar
-- quantas vezes quiser: marca que já existe é atualizada, não duplicada.
--
-- Conta que faltar não vira erro: o script pula, segue com as outras e
-- lista no fim quais faltaram. Dá para criar seis hoje, rodar, criar as
-- outras seis amanhã e rodar de novo.
--
--
-- DE ONDE VEM CADA PEDAÇO
--
-- Nomes e categorias: seeds/0001_recria_marcas.sql, que é o registro do
-- que existia antes da perda de 14/09.
--
-- Logos: os 13 arquivos `Marcas de akea-NN.jpg.jpeg` que continuam no
-- bucket `Logos`. O mapeamento arquivo -> marca é o de
-- seeds/0002_logos_marcas.sql, feito olhando cada imagem. Eles
-- sobreviveram porque Storage e banco são coisas separadas: o cascade
-- apagou as LINHAS da tabela, não os arquivos.
--
-- "Akea" entra na lista porque estava nas 12 originais, mas repare que
-- ela é a plataforma, não uma marca parceira. Se não quiser a Akea na
-- vitrine junto das parceiras, apague a linha dela da tabela abaixo
-- antes de rodar.
-- ---------------------------------------------------------------------

do $$
declare
  -- id fixo | nome | e-mail da dona | arquivo do logo | categorias
  --
  -- Os ids são os mesmos de 0001_recria_marcas.sql de propósito: se
  -- alguma dessas marcas ainda existir em algum lugar, isto atualiza em
  -- vez de criar uma segunda com outro id.
  --
  -- TROQUE OS E-MAILS pelos reais antes de criar as contas no painel.
  -- Os abaixo são só um padrão para não ficar em branco.
  v_marcas constant text[] := array[
    'a1000001-0000-4000-8000-000000000001|Akea|akea@akea.app|Marcas de akea-13.jpg.jpeg|Acessórios,Bolsas,Roupas',
    'a1000002-0000-4000-8000-000000000002|Towa Dolls|towadolls@akea.app|Marcas de akea-01.jpg.jpeg|Bonecas',
    'a1000003-0000-4000-8000-000000000003|Angela Morales|angelamorales@akea.app|Marcas de akea-02.jpg.jpeg|Roupas',
    'a1000004-0000-4000-8000-000000000004|ByG Bolsos y Accesorios|byg@akea.app|Marcas de akea-05.jpg.jpeg|Bolsas,Acessórios',
    'a1000005-0000-4000-8000-000000000005|AK Fashion|akfashion@akea.app|Marcas de akea-08.jpg.jpeg|Roupas',
    'a1000006-0000-4000-8000-000000000006|VL Diseños Innovadores|vldisenos@akea.app|Marcas de akea-04.jpg.jpeg|Roupas',
    'a1000007-0000-4000-8000-000000000007|Yasmin|yasmin@akea.app|Marcas de akea-03.jpg.jpeg|Roupas',
    'a1000008-0000-4000-8000-000000000008|JJ Confecciones|jjconfecciones@akea.app|Marcas de akea-06.jpg.jpeg|Roupas',
    'a1000009-0000-4000-8000-000000000009|Rivieras Confección|rivieras@akea.app|Marcas de akea-12.jpg.jpeg|Roupas',
    'a1000010-0000-4000-8000-000000000010|Diseños Amalia|amalia@akea.app|Marcas de akea-10.jpg.jpeg|Roupas',
    'a1000011-0000-4000-8000-000000000011|Confecciones Erica|erica@akea.app|Marcas de akea-09.jpg.jpeg|Roupas',
    'a1000012-0000-4000-8000-000000000012|Mistura|mistura@akea.app|Marcas de akea-07.jpg.jpeg|Roupas'
  ];

  v_base constant text := 'https://etpsmssnwlacpjdqbndf.supabase.co/storage/v1/object/public/Logos/';

  v_linha    text;
  v_p        text[];
  v_id       uuid;
  v_nome     text;
  v_email    text;
  v_arquivo  text;
  v_cats     text[];
  v_dona     uuid;
  v_faltam   text := '';
  v_criadas  integer := 0;
begin
  foreach v_linha in array v_marcas loop
    v_p       := string_to_array(v_linha, '|');
    v_id      := v_p[1]::uuid;
    v_nome    := v_p[2];
    v_email   := lower(trim(v_p[3]));
    v_arquivo := v_p[4];
    v_cats    := string_to_array(v_p[5], ',');

    -- lower(email) porque o painel grava como foi digitado e um
    -- "Yasmin@..." não casaria com "yasmin@...".
    select id into v_dona from auth.users where lower(email) = v_email;

    if v_dona is null then
      v_faltam := v_faltam || '  - ' || v_nome || '  (' || v_email || ')' || chr(10);
      continue;
    end if;

    -- A conta nasce como 'user'; quem tem marca é 'brand'. Sem isto o
    -- app manda a pessoa para as telas de comprador e ela nunca vê o
    -- painel da marca.
    update profiles
       set account_type = 'brand',
           full_name    = case when full_name = '' then v_nome else full_name end
     where id = v_dona;

    insert into brands (id, owner_id, name, categories, logo_url)
    values (v_id, v_dona, v_nome, v_cats,
            -- O nome do arquivo tem espaços e vai dentro de uma URL.
            v_base || replace(v_arquivo, ' ', '%20'))
    on conflict (id) do update
      -- Só dona e logo. Nome, bio, endereço e categorias ficam como
      -- estão: se a marca já entrou e preencheu o perfil dela, rodar
      -- isto de novo não pode apagar o que ela escreveu.
      set owner_id = excluded.owner_id,
          logo_url = excluded.logo_url;

    v_criadas := v_criadas + 1;
    raise notice 'ok   % -> %', v_nome, v_email;
  end loop;

  raise notice '--- % marcas ligadas à sua dona ---', v_criadas;

  if v_faltam <> '' then
    raise notice '';
    raise notice 'FALTAM ESTAS CONTAS (crie em Authentication > Users e rode de novo):';
    raise notice '%', v_faltam;
  end if;
end $$;


-- ---------------------------------------------------------------------
-- CONFERÊNCIA — é esta saída que eu preciso ver.
--
-- Esperado, com as 12 contas criadas: 15 linhas (as 12 + Sena,
-- Amadeobussiness e dnlbyu), cada uma com um `dona` DIFERENTE, e
-- "com logo" em todas as 12.
--
-- A coluna `dona` repetida em duas linhas quaisquer significa marca
-- compartilhando conta — que é justamente o que não queremos: o app
-- mostra só a marca mais antiga de cada dona (marcaAtual.ts:35), então
-- a segunda ficaria invisível para quem gerencia.
-- ---------------------------------------------------------------------
select b.name                                    as marca,
       u.email                                   as dona,
       p.account_type                            as tipo,
       case when b.logo_url is null then 'SEM LOGO' else 'com logo' end as logo,
       case when b.pickup_address is null then 'falta ponto de coleta' else 'ok' end as coleta
  from brands b
  join profiles  p on p.id = b.owner_id
  join auth.users u on u.id = b.owner_id
 order by b.name;

select count(*)                        as marcas,
       count(distinct owner_id)        as donas_distintas
  from brands;
