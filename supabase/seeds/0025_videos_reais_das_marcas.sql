-- ---------------------------------------------------------------------
-- 0025 — Aponta cada marca para o SEU vídeo, que já estava no Storage
--
-- Descoberta: o bucket Videos já tinha sete vídeos reais das marcas,
-- subidos à mão em 18/07, mas NENHUMA marca aponta para eles — todas as
-- treze ainda usam vídeo genérico do Pexels. Os arquivos ficavam
-- invisíveis para quem não estivesse logado no painel porque faltava a
-- política de leitura, que o 0008 acabou de criar.
--
-- Conferi os sete: todos respondem 200 e video/mp4 na URL pública.
--
-- O %20 no lugar do espaço é de propósito: o app passa esta string
-- direta para o player, sem encodar nada.
--
-- Onde rodar: painel do Supabase > SQL Editor > New query > Run.
-- ---------------------------------------------------------------------

update brands set video_url = 'https://etpsmssnwlacpjdqbndf.supabase.co/storage/v1/object/public/Videos/sena.mp4'
 where name = 'Sena';

update brands set video_url = 'https://etpsmssnwlacpjdqbndf.supabase.co/storage/v1/object/public/Videos/ak%20fashion.mp4'
 where name = 'AK Fashion';

update brands set video_url = 'https://etpsmssnwlacpjdqbndf.supabase.co/storage/v1/object/public/Videos/bolsos.mp4'
 where name = 'ByG Bolsos y Accesorios';

update brands set video_url = 'https://etpsmssnwlacpjdqbndf.supabase.co/storage/v1/object/public/Videos/vl%20disenos.mp4'
 where name = 'VL Diseños Innovadores';

update brands set video_url = 'https://etpsmssnwlacpjdqbndf.supabase.co/storage/v1/object/public/Videos/towa_doll_compressed.mp4'
 where name = 'Towa Dolls';

update brands set video_url = 'https://etpsmssnwlacpjdqbndf.supabase.co/storage/v1/object/public/Videos/yasmin_compressed.mp4'
 where name = 'Yasmin';

-- Este é o único palpite da lista: "aangelk.mp4" é o nome do arquivo, e
-- Angela Morales é a única Angela entre as marcas. Se não for dela,
-- apague só este bloco antes de rodar.
update brands set video_url = 'https://etpsmssnwlacpjdqbndf.supabase.co/storage/v1/object/public/Videos/aangelk.mp4'
 where name = 'Angela Morales';

-- ---------------------------------------------------------------------
-- Conferência: as sete de cima devem aparecer com "proprio", e as outras
-- seis seguem no Pexels até a marca subir o vídeo dela pelo app.
-- ---------------------------------------------------------------------
select name,
       case when video_url like '%supabase.co%' then 'proprio' else 'pexels' end as origem
  from brands
 order by origem, name;
