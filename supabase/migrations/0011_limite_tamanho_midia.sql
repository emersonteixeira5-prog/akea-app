-- ---------------------------------------------------------------------
-- 0011 — Teto de tamanho por bucket de mídia
--
-- ONDE RODAR: painel do Supabase > SQL Editor > New query > cole tudo >
-- Run. Com o editor vazio antes de colar e NADA selecionado na hora de
-- clicar em Run: com uma seleção ativa o editor manda só o trecho
-- selecionado. Pode rodar quantas vezes quiser — é um update de valor,
-- não tem efeito acumulado.
--
--
-- O QUE MUDA
--
-- O 0008 deixou os tetos folgados: 100 MB para vídeo e 10 MB para
-- qualquer imagem. Era o certo para aquele momento, quando o problema
-- era upload nenhum passar pela RLS. Agora o problema é outro: cota.
--
--                      antes        agora
--   Videos             100 MB       25 MB
--   Logos               10 MB        2 MB
--   avatars             10 MB        2 MB
--   product-photos      10 MB        2 MB
--   result-photos       10 MB        2 MB
--
--
-- POR QUE ESTES NÚMEROS
--
-- O plano Free dá 1 GB de Storage e 5 GB de saída por mês, e o vídeo
-- divide essa cota com as imagens. Com ~20 marcas no beta, um vídeo de
-- 25 MB, um logo de 1 MB e uma dúzia de produtos a 2 MB cada dá algo
-- como 600 MB no pior caso — cabe, com folga para crescer.
--
-- Com o teto antigo, TRÊS marcas enchendo o vídeo já comeriam 30% do
-- GB. E foto de produto a 10 MB não melhora nada na tela (a vitrine
-- mostra miniatura); só torna a lista lenta em rede ruim e queima a
-- franquia de saída, que é o limite que estoura antes do de
-- armazenamento quando o app começa a ter gente olhando.
--
-- 25 MB cobrem o que a tela recomenda — até 60 segundos em 720p ou
-- 1080p com H.264.
--
-- Nas imagens o teto é 2 MB em todas, e não menos, por um motivo medido:
-- o expo-image-picker comprime mas não redimensiona, então o tamanho da
-- saída depende da câmera do aparelho. Os logos que já subiram pelo app
-- têm 929.375, 1.003.806 e 1.048.596 bytes — o último passa de 1 MB por
-- 20 bytes. Um teto de 1 MB recusaria upload de um jeito que não tem
-- explicação para quem está do outro lado: a mesma foto passa num
-- celular e falha noutro. 2 MB é o dobro do medido, e o conserto de
-- verdade é redimensionar antes de subir (expo-image-manipulator), que é
-- pacote nativo e espera o próximo build.
--
--
-- ESTE ARQUIVO É A TRAVA QUE VALE
--
-- O app confere o tamanho antes de subir (src/constants/midia.ts, os
-- mesmos números), mas isso é cortesia, não segurança: o aparelho pode
-- estar com uma versão antiga do bundle, e a anon key é pública — ela
-- está dentro do APK e do bundle web, por projeto. Quem quiser mandar um
-- arquivo de 500 MB manda direto na API do Storage sem passar pelo app.
-- É aqui que ele leva 413.
--
-- Se mudar um número aqui, mude em src/constants/midia.ts também, senão
-- o app promete um limite e o servidor aplica outro.
--
--
-- O QUE NÃO ACONTECE
--
-- Isto NÃO apaga nem recusa o que já está guardado. Arquivo acima do
-- teto novo continua lá e continua sendo servido; o teto só vale para
-- upload novo. O `presentation.mp4` da Amadeobussiness tem 3,24 MB e os
-- 7 vídeos demo soltos na raiz de Videos, de julho, somam 130 MB — esses
-- se apagam à mão no painel, em Storage > Videos.
-- ---------------------------------------------------------------------

update storage.buckets
   set file_size_limit = 25 * 1024 * 1024
 where id = 'Videos';

update storage.buckets
   set file_size_limit = 2 * 1024 * 1024
 where id in ('Logos', 'avatars', 'product-photos', 'result-photos');


-- ---------------------------------------------------------------------
-- CONFERÊNCIA — é esta saída que eu preciso ver para confirmar.
--
-- Esperado: cinco linhas, e a coluna teto_mb exatamente assim —
--
--   Logos             2
--   Videos           25
--   avatars           2
--   product-photos    2
--   result-photos     2
--
-- Se algum bucket vier com teto_mb nulo, o update não achou o id: nome
-- de bucket é sensível a caixa ('logos' minúsculo é outro bucket), e aí
-- aquele bucket ficou sem teto nenhum — me diga qual.
--
-- `publico` tem de ser true nos cinco: é o que faz a logo e o vídeo
-- aparecerem para quem não está logado. Se algum vier false, foi o 0008
-- que não rodou inteiro.
-- ---------------------------------------------------------------------
select id                                    as bucket,
       file_size_limit / 1024 / 1024         as teto_mb,
       public                                as publico
  from storage.buckets
 where id in ('Logos', 'Videos', 'avatars', 'product-photos', 'result-photos')
 order by id;
