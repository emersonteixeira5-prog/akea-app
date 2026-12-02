-- ---------------------------------------------------------------------
-- 0008 — Políticas do Storage para a marca (e o usuário) subirem mídia
--
-- Problema que isto resolve: os seis buckets existem, mas as regras de
-- escrita nunca foram escritas em nenhum lugar do projeto — viviam só no
-- painel. Resultado prático: o app monta o upload, manda, e o Storage
-- responde "new row violates row-level security policy". Todo o conteúdo
-- que está no ar hoje (logos, fotos) entrou à mão pelo painel ou aponta
-- para URLs de fora (Unsplash, Pexels).
--
-- Regra adotada: leitura pública (o app mostra a mídia por getPublicUrl,
-- sem token) e escrita só do dono, identificado pela PRIMEIRA PASTA do
-- caminho, que tem de ser o id do usuário logado:
--
--     <auth.uid()>/<pasta livre>/<arquivo>
--
-- Os dois hooks do app já gravam nesse formato (useImageUpload.ts e
-- useVideoUpload.ts). Se um dia algum upload passar a gravar fora desse
-- formato, ele volta a ser recusado aqui — de propósito.
--
-- Onde rodar: painel do Supabase > SQL Editor > New query > Run.
-- Pode rodar mais de uma vez; cada política é derrubada antes de ser
-- recriada.
-- ---------------------------------------------------------------------

-- Os buckets ficam públicos para leitura e com teto de tamanho. O teto é o
-- mesmo que o app promete na dica da tela de vídeo (100 MB) e um valor
-- folgado para imagem (10 MB), para o upload falhar no servidor com erro
-- claro em vez de consumir a franquia do celular até o fim.
update storage.buckets set public = true, file_size_limit = 104857600
 where id = 'Videos';

update storage.buckets set public = true, file_size_limit = 10485760
 where id in ('Logos', 'product-photos', 'donation-photos', 'result-photos', 'avatars');

-- ---------------------------------------------------------------------
-- Leitura: qualquer um, logado ou não. É o que o app do usuário precisa
-- para mostrar logo da marca, foto de produto e vídeo de apresentação.
-- ---------------------------------------------------------------------
drop policy if exists "akea_midia_leitura_publica" on storage.objects;
create policy "akea_midia_leitura_publica"
  on storage.objects for select
  using (
    bucket_id in ('Logos', 'Videos', 'product-photos', 'donation-photos', 'result-photos', 'avatars')
  );

-- ---------------------------------------------------------------------
-- Escrita: só conta logada, e só dentro da pasta com o próprio id.
-- insert, update e delete separados porque o upsert do app faz insert e,
-- quando o arquivo já existe, update — se faltar um dos dois, trocar a
-- mídia falha e criar a primeira funciona (ou o contrário), que é o tipo
-- de meio-funcionamento difícil de diagnosticar pela tela.
-- ---------------------------------------------------------------------
drop policy if exists "akea_midia_insert_dono" on storage.objects;
create policy "akea_midia_insert_dono"
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id in ('Logos', 'Videos', 'product-photos', 'donation-photos', 'result-photos', 'avatars')
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists "akea_midia_update_dono" on storage.objects;
create policy "akea_midia_update_dono"
  on storage.objects for update
  to authenticated
  using (
    bucket_id in ('Logos', 'Videos', 'product-photos', 'donation-photos', 'result-photos', 'avatars')
    and (storage.foldername(name))[1] = auth.uid()::text
  )
  with check (
    bucket_id in ('Logos', 'Videos', 'product-photos', 'donation-photos', 'result-photos', 'avatars')
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists "akea_midia_delete_dono" on storage.objects;
create policy "akea_midia_delete_dono"
  on storage.objects for delete
  to authenticated
  using (
    bucket_id in ('Logos', 'Videos', 'product-photos', 'donation-photos', 'result-photos', 'avatars')
    and (storage.foldername(name))[1] = auth.uid()::text
  );

-- ---------------------------------------------------------------------
-- Conferência rápida depois de rodar: deve listar as quatro políticas
-- acima. Se vier vazio, nada foi aplicado.
-- ---------------------------------------------------------------------
select policyname, cmd
  from pg_policies
 where schemaname = 'storage'
   and tablename = 'objects'
   and policyname like 'akea_midia_%'
 order by policyname;
