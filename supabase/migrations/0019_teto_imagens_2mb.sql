-- ---------------------------------------------------------------------
-- 0019 — Teto de imagem cai de 10 MB para 2 MB
--
-- ONDE RODAR: painel do Supabase > SQL Editor > New query > cole tudo >
-- Run, com o editor vazio antes e NADA selecionado. Pode rodar quantas
-- vezes quiser: é update de valor, sem efeito acumulado.
--
--
-- POR QUE ESTA MIGRATION EXISTE
--
-- A 0011 ia fazer isto e NUNCA RODOU em produção. Descobrimos em
-- 24/12/2026, pela conferência da 0018: as imagens estavam em 10 MB, que
-- é o valor da 0008, e não nos 2 MB que a 0011 mandava.
--
-- Consequência: o app promete 2 MB (src/constants/midia.ts, desde
-- sempre) e o servidor aceitava 10. Quem mandasse direto na API do
-- Storage, sem passar pelo app, subia cinco vezes mais do que a conta de
-- cota previa. Esta migration alinha o servidor ao que o app já diz.
--
-- Por isso aqui NÃO há nada a mudar no aplicativo, e nada a publicar.
-- É só servidor.
--
--
-- NÃO RODE A 0011 PARA RESOLVER ISTO
--
-- Ela faz as duas coisas no mesmo arquivo: baixa as imagens para 2 MB E
-- põe `Videos` de volta em 25 MB, desfazendo a 0018 em silêncio.
--
-- Em banco NOVO, rodando tudo em ordem, a 0011 é inofensiva: 0008 deixa
-- vídeo em 100, a 0011 baixa para 25, a 0018 sobe para 40, e o resultado
-- final está certo. O perigo é só rodá-la SOZINHA, fora de ordem, num
-- banco que já passou da 0018.
--
--
-- POR QUE 2 MB, E NÃO MENOS
--
-- O motivo é medido, e está na 0011: o expo-image-picker comprime com
-- quality 0.8 mas NÃO redimensiona, então o tamanho da saída depende da
-- câmera do aparelho. Os logos que subiram pelo app têm 929.375,
-- 1.003.806 e 1.048.596 bytes — o último passa de 1 MB por 20 bytes. Um
-- teto de 1 MB cairia no meio dessa distribuição e recusaria upload de
-- um jeito sem explicação para quem está do outro lado: a mesma foto
-- passa num celular e falha noutro.
--
-- 2 MB é o dobro do medido. O conserto de verdade é redimensionar antes
-- de subir (expo-image-manipulator, ~1440 px no lado maior), que põe o
-- arquivo em ~300 KB sem perda visível — mas é pacote nativo, então
-- exige build novo e não vai por OTA.
--
--
-- O QUE ISTO NÃO FAZ
--
-- Não apaga nem recusa o que já está guardado: arquivo acima do teto
-- novo continua lá e continua sendo servido. O teto só vale para upload
-- novo.
--
-- E não encosta em `Videos`, que fica nos 40 MB da 0018.
-- ---------------------------------------------------------------------


-- PARTE 1 — os quatro buckets que o app usa para imagem.
-- É a parte da 0011 que faltava.

update storage.buckets
   set file_size_limit = 2 * 1024 * 1024
 where id in ('Logos', 'avatars', 'product-photos', 'result-photos');


-- PARTE 2 — os dois buckets órfãos.
--
-- Apareceram na conferência da 0018 e não estão em migration nenhuma:
--
--   Produtos         SEM TETO (null), público. Nenhuma linha do código
--                    menciona este bucket. Sem teto, o único freio é o
--                    cap global de 50 MB do plano Free.
--   donation-photos  10 MB, público. Sobra do módulo de doações, que foi
--                    removido do app no PR #2.
--
-- Bucket público, sem uso e sem teto é a pior combinação das três: nada
-- legítimo escreve nele, então um teto baixo não quebra nada, e sem teto
-- ele é o caminho mais largo para encher a cota de alguém.
--
-- Isto NÃO apaga os buckets nem o que houver dentro — só limita upload
-- novo. Apagar de verdade exige saber o que tem lá dentro, e isso se vê
-- no painel, em Storage.
--
-- Se preferir tratar os órfãos separado, apague este bloco: a Parte 1
-- vale sozinha.

update storage.buckets
   set file_size_limit = 2 * 1024 * 1024
 where id in ('Produtos', 'donation-photos');


-- CONFERÊNCIA
--
-- Esperado: Videos em 40, todo o resto em 2, e teto_mb sem nenhum null.
--
-- Se alguma linha vier com teto_mb nulo, apareceu bucket novo depois
-- desta migration — vale olhar de onde veio.
select id                            as bucket,
       public                        as publico,
       file_size_limit / 1024 / 1024 as teto_mb
  from storage.buckets
 order by (id = 'Videos') desc, id;
