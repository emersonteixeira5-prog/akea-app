-- ---------------------------------------------------------------------
-- 0018 — Teto de vídeo sobe de 25 MB para 40 MB
--
-- ONDE RODAR: painel do Supabase > SQL Editor > New query > cole tudo >
-- Run, com nada selecionado. Pode rodar quantas vezes quiser: é um
-- update de valor, sem efeito acumulado.
--
--
-- POR QUE NÃO 100 MB, QUE FOI O PEDIDO
--
-- Porque não é possível. No plano Free o Supabase tem um teto GLOBAL de
-- 50 MB por arquivo, acima do limite de cada bucket, e o teto do bucket
-- tem de ficar ABAIXO do global. Pôr 100 aqui não daria erro nenhum
-- nesta migration — e o upload de 65 MB continuaria falhando, agora com
-- um 413 vindo do servidor que não tem explicação na tela.
--
-- Subir o global exige plano Pro. Lá o teto vai a 500 GB, e aí a
-- conversa passa a ser só de cota.
--
--
-- POR QUE 40 E NÃO 50
--
-- 50 é o máximo do plano, e usar o máximo não deixa margem: um arquivo
-- de 50,2 MB passaria pela conferência do app (que arredonda) e levaria
-- 413 do servidor. Com 40, quem estourar vê a mensagem do app, em
-- português, dizendo quanto tem e quanto cabe.
--
-- 40 MB também é o que a cota aguenta. O Free dá 1 GB de Storage:
--
--   20 marcas x 40 MB de vídeo           =  800 MB
--   20 logos a ~1 MB                     =   20 MB
--   20 marcas x 12 produtos a ~1 MB      =  240 MB
--                                          --------
--                                          1060 MB   -> NÃO cabe
--
-- Cabe depois de uma limpeza que já estava pendente: os 7 vídeos demo
-- soltos na raiz do bucket Videos, de julho, somam ~130 MB e não são
-- usados por marca nenhuma. Apagando-os sobra folga. Enquanto eles
-- estiverem lá, 40 MB por marca é apertado.
--
--
-- O QUE PESA MAIS NÃO É O ARMAZENAMENTO, É A SAÍDA
--
-- O Free dá 5 GB de saída por mês, e vídeo é o que consome. Na conta
-- simples, ignorando cache:
--
--   vídeo de 25 MB  ->  ~200 exibições por mês esgotam os 5 GB
--   vídeo de 40 MB  ->  ~125 exibições por mês
--
-- Ou seja: subir o teto não reduz só o espaço, reduz quantas pessoas
-- conseguem assistir antes da cota acabar. Com a apresentação chegando,
-- vale saber disso antes, não depois.
--
--
-- O QUE ESTE ARQUIVO NÃO FAZ
--
-- Não apaga nada, não recusa o que já está guardado, e não mexe em
-- imagem — Logos, avatars, product-photos e result-photos continuam em
-- 2 MB, pelo motivo medido que está na 0011.
--
-- Se mudar o número aqui, mude em src/constants/midia.ts também, senão
-- o app promete um limite e o servidor aplica outro.
-- ---------------------------------------------------------------------

update storage.buckets
   set file_size_limit = 40 * 1024 * 1024
 where id = 'Videos';


-- CONFERÊNCIA — esperado: Videos com teto_mb = 40, imagens em 2.
--
-- Se vier ZERO linha, o bucket não existe com esse nome e o update não
-- fez nada — sem erro. Confira o nome em Storage no painel.
select id                              as bucket,
       public                          as publico,
       file_size_limit / 1024 / 1024   as teto_mb
  from storage.buckets
 order by id;
