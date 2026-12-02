-- =====================================================================
-- Ampliação do catálogo — 5 peças novas para cada uma das 13 marcas
-- =====================================================================
-- Rodar no SQL Editor do projeto etpsmssnwlacpjdqbndf, com NADA
-- selecionado no editor (senão o painel executa só o trecho destacado).
--
-- POR QUE: antes deste script cada marca já tinha 3 produtos (a Sena, 6),
-- num total de 42. Cobertura não era o problema — volume era: a vitrine
-- terminava rápido demais para quem está avaliando o app. Depois daqui
-- são 107 peças, 8 por marca (11 na Sena).
--
-- FOTOS: as 65 URLs foram testadas uma a uma antes de entrarem aqui,
-- carregando de verdade em 800x800. Não confie em foto do Unsplash sem
-- testar: parte do acervo é paga e recusa o hotlink, e no app isso vira
-- card cinza. O recorte ?w=800&h=800&fit=crop segue o que as peças
-- antigas já usavam.
--
-- TEMA POR MARCA: quem é de bolsa recebeu bolsa, quem é de boneca
-- recebeu boneca, e as de roupa foram distribuídas entre vestido, tricô,
-- jeans e linho para a vitrine não ficar repetitiva.
--
-- PREÇOS: em centavos, de R$ 69 a R$ 499 — a mesma faixa do catálogo
-- que já existia.
--
-- TODAS ENTRAM COMO 'active' e peça única. Nenhuma marcada como vendida:
-- numa avaliação, item vendido só rende card sem saída.
--
-- Idempotente: o `not exists` no fim impede duplicar se rodar de novo.
-- Marca que não existir é ignorada em silêncio (o join não casa).
-- =====================================================================

insert into products (brand_id, name, description, price_cents, photo_url, status, is_unique_piece)
select b.id, v.produto, v.descricao, v.preco,
       'https://images.unsplash.com/photo-' || v.foto || '?w=800&h=800&fit=crop',
       'active', true
from (values
  -- Akea — acessórios, bolsas e roupas
  ('Akea', 'Brinco de Retalhos Circular', 'Discos de tecido doado montados em camadas, fechados com linha encerada. Leve, quase não pesa na orelha.', 6900, '1624588057318-5f1b2eb81012'),
  ('Akea', 'Pulseira Trançada de Tiras', 'Tiras de malha excedente trançadas à mão, com fecho ajustável de metal reaproveitado.', 7500, '1659032882718-3e54e7da86ab'),
  ('Akea', 'Mochila de Lona Recuperada', 'Lona de toldo desmontado, costurada com alças reforçadas e bolso interno forrado.', 27900, '1584917865442-de89df76afd3'),
  ('Akea', 'Bolsa Carteiro de Banner', 'Corpo em banner publicitário lavado e selado, alça regulável feita de cinto antigo.', 18900, '1682745230951-8a5aa9a474a0'),
  ('Akea', 'Poncho de Retalhos de Lã', 'Retalhos de lã costurados em faixas horizontais, com franja trabalhada à mão na barra.', 32900, '1584093091778-e7f4e76e8063'),

  -- Towa Dolls — bonecas
  ('Towa Dolls', 'Boneca Coelha de Algodão Cru', 'Corpo em algodão cru, orelhas de feltro reaproveitado e rosto bordado ponto a ponto.', 12900, '1780955963768-ccce1c834329'),
  ('Towa Dolls', 'Ursinho de Retalhos de Malha', 'Montado com as sobras de malha da semana, enchimento de fibra reciclada.', 10900, '1767166554027-d3645ae537fd'),
  ('Towa Dolls', 'Boneca Bailarina de Pano', 'Saia em tule resgatado de vestido de festa, costurada sobre corpo de algodão.', 13900, '1667692769585-c1dfc0d7ef4f'),
  ('Towa Dolls', 'Dupla de Bonecas Irmãs', 'Duas bonecas do mesmo lote de tecido, com roupas que se completam.', 19900, '1667695250661-e1bc1374a482'),
  ('Towa Dolls', 'Boneco de Pano Sonolento', 'Boneco de dormir com pijama de flanela recuperada e olhos bordados fechados.', 11500, '1771082294292-8104233c1d18'),

  -- Angela Morales — arte, costura e bordado
  ('Angela Morales', 'Vestido Longo Bordado à Mão', 'Bordado floral aplicado ponto a ponto sobre viscose resgatada. Leva três dias de trabalho.', 39900, '1623609163859-ca93c959b98a'),
  ('Angela Morales', 'Vestido Envelope de Algodão', 'Transpasse ajustável em algodão de lençóis doados, com faixa de amarrar na cintura.', 26900, '1562157873-818bc0726f68'),
  ('Angela Morales', 'Casaco de Retalhos Bordado', 'Casaco montado em blocos de tecido, com bordado corrido cobrindo as emendas.', 45900, '1710432105403-a427c47a2e52'),
  ('Angela Morales', 'Cardigã de Lã Reconstruído', 'Duas peças de tricô doadas, desmanchadas e tricotadas juntas numa só.', 27900, '1574201635302-388dd92a4c3f'),
  ('Angela Morales', 'Camisa de Linho com Vivo', 'Linho recuperado, com vivo em tecido contrastante no colarinho e nos punhos.', 22900, '1591357037205-166318b51afd'),

  -- ByG Bolsos y Accesorios — bolsas e acessórios
  ('ByG Bolsos y Accesorios', 'Bolsa Sacola de Couro Resgatado', 'Couro de estofamento recuperado, costurado à mão, com fundo reforçado.', 33900, '1705909237050-7a7625b47fac'),
  ('ByG Bolsos y Accesorios', 'Bolsa de Ombro Estruturada', 'Estrutura firme em entretela reaproveitada, forro de algodão listrado.', 28900, '1590874103328-eac38a683ce7'),
  ('ByG Bolsos y Accesorios', 'Porta-Moedas de Retalhos', 'Peça pequena feita das sobras das bolsas maiores — nenhuma sai igual à outra.', 7900, '1605733513597-a8f8341084e6'),
  ('ByG Bolsos y Accesorios', 'Colar de Contas de Tecido', 'Contas enroladas uma a uma com tiras de tecido, montadas em fio encerado.', 8900, '1599071338288-49173359e0fd'),
  ('ByG Bolsos y Accesorios', 'Argola Envolta em Tecido', 'Argola de metal reaproveitado, envolvida em tira de algodão tingido à mão.', 6900, '1679590988898-50c20140aec0'),

  -- AK Fashion — roupas
  ('AK Fashion', 'Jaqueta Jeans Reconstruída', 'Duas jaquetas descartadas viraram uma, com mangas de tom contrastante.', 29900, '1543076447-215ad9ba6923'),
  ('AK Fashion', 'Calça Reta de Brim Claro', 'Brim claro de uniformes doados, remodelado em corte reto e barra virada.', 23900, '1614699745279-2c61bd9d46b5'),
  ('AK Fashion', 'Camisa de Linho Manga Curta', 'Linho leve recuperado, com bolso aplicado e botões de coco.', 18900, '1651895884377-5f631be84282'),
  ('AK Fashion', 'Conjunto de Alfaiataria Bege', 'Blazer e calça montados a partir de dois ternos descartados do mesmo tom.', 47900, '1710432105404-1828930a667c'),
  ('AK Fashion', 'Suéter de Tricô Reaproveitado', 'Tricô doado, desmanchado e refeito em ponto mais fechado.', 24900, '1601379327928-bedfaf9da2d0'),

  -- VL Diseños Innovadores — roupas
  ('VL Diseños Innovadores', 'Vestido Curto Color Block', 'Três tecidos doados combinados em blocos de cor, com recorte na cintura.', 24900, '1595777457583-95e059d581b8'),
  ('VL Diseños Innovadores', 'Suéter de Gola Alta Remendado', 'Remendos aplicados à vista, em linha contrastante, na técnica do cerzido aparente.', 25900, '1615310748170-29d7088865ad'),
  ('VL Diseños Innovadores', 'Jaqueta Acolchoada de Retalhos', 'Enchimento de fibra reciclada entre duas camadas de retalhos costurados.', 35900, '1710432104387-877eba0ac09d'),
  ('VL Diseños Innovadores', 'Jardineira de Brim Reconstruída', 'Montada com duas calças de brim descartadas, com alças reguláveis.', 28900, '1555583743-991174c11425'),
  ('VL Diseños Innovadores', 'Camisa Túnica de Linho', 'Comprimento alongado em linho recuperado, com fendas laterais.', 21500, '1713881649391-a1c8ddaf83cd'),

  -- Yasmin — roupas
  ('Yasmin', 'Vestido de Alças Estampado', 'Estampa original resgatada de tecido dos anos 90, remodelada em corte soltinho.', 23900, '1612336307429-8a898d10e223'),
  ('Yasmin', 'Vestido Midi Plissado', 'Plissado feito a ferro, peça por peça, em tecido de cortina doada.', 29500, '1567401893414-76b7b1e5a7a5'),
  ('Yasmin', 'Blusa de Linho Gola V', 'Linho recuperado com decote em V e acabamento em viés feito à mão.', 16900, '1665201462900-809f7773ff5f'),
  ('Yasmin', 'Blusa de Tricô Canelada', 'Malha canelada de peças doadas, refeita em modelagem justa ao corpo.', 19900, '1580331451062-99ff652288d7'),
  ('Yasmin', 'Saia Midi de Retalhos', 'Retalhos combinados em gomos verticais, com cós de elástico embutido.', 22500, '1710432104537-90f17bb95f47'),

  -- JJ Confecciones — roupas
  ('JJ Confecciones', 'Suéter Oversized de Lã', 'Lã de peças doadas, tricotada em ponto grosso e modelagem ampla.', 28900, '1600369672890-ac00f1907858'),
  ('JJ Confecciones', 'Cardigã Aberto de Tricô', 'Cardigã sem botões, com bolsos aplicados e barra trabalhada à mão.', 26500, '1643015862949-5c8d15a4242e'),
  ('JJ Confecciones', 'Jaqueta Jeans Escura Remendada', 'Remendos em sashiko cobrindo os pontos gastos do jeans original.', 27900, '1527016021513-b09758b777bd'),
  ('JJ Confecciones', 'Camisa de Linho Listrada', 'Listras do próprio tecido doado, aproveitadas no sentido do corte.', 19900, '1627686011747-74adda3d2343'),
  ('JJ Confecciones', 'Vestido Camisa de Algodão', 'Camisaria masculina descartada, remodelada em vestido com cinto de tecido.', 25900, '1568252542512-9fe8fe9c87bb'),

  -- Rivieras Confección — roupas
  ('Rivieras Confección', 'Conjunto de Moletom Reaproveitado', 'Moletom e calça do mesmo lote de malha recuperada, com punhos refeitos.', 33900, '1773747203071-2c3024d65a70'),
  ('Rivieras Confección', 'Casaco Trench Reconstruído', 'Trench de gabardine resgatada, com forro trocado e cinto refeito.', 44900, '1753162658031-8a0d6350c75f'),
  ('Rivieras Confección', 'Vestido Longo de Verão', 'Algodão leve de lençóis doados, com alças finas e barra ampla.', 27900, '1617019114583-affb34d1b3cd'),
  ('Rivieras Confección', 'Suéter de Tricô Grosso', 'Ponto grosso feito com fios de duas peças doadas, unidos no mesmo trabalho.', 25500, '1602706294170-1fed8eecd9f9'),
  ('Rivieras Confección', 'Calça Jeans Wide Reconstruída', 'Pernas alargadas com painéis de outro jeans, mantendo a cintura original.', 24900, '1658310207500-f68b71439532'),

  -- Diseños Amalia — roupas
  ('Diseños Amalia', 'Vestido de Festa Restaurado', 'Cetim resgatado, restaurado ponto a ponto, com drapeado refeito sob medida.', 44900, '1501432377862-3d0432b87a14'),
  ('Diseños Amalia', 'Blusa de Tricô com Recortes', 'Recortes geométricos aproveitando as partes íntegras de três peças doadas.', 21900, '1610973310510-82f514ea1986'),
  ('Diseños Amalia', 'Camisa de Linho Sob Medida', 'Linho recuperado, ajustado ao corpo de quem encomenda, com pences nas costas.', 23900, '1582261484646-a545de6d2382'),
  ('Diseños Amalia', 'Saia Envelope de Retalhos', 'Transpasse com amarração lateral, montada em retalhos de tons próximos.', 20900, '1753162657535-0710ef1888df'),
  ('Diseños Amalia', 'Bolsa de Mão de Tecido Doado', 'Bolsa pequena de alça curta, forrada com o avesso estampado do mesmo tecido.', 15900, '1594223274512-ad4803739b7c'),

  -- Confecciones Erica — roupas
  ('Confecciones Erica', 'Camisa Ampla de Linho Cru', 'Linho cru recuperado, modelagem solta e costura francesa nas laterais.', 20900, '1746436576869-bf5082894f5c'),
  ('Confecciones Erica', 'Blusa de Linho com Amarração', 'Amarração frontal ajustável, feita com sobras do próprio corte.', 17900, '1776633733518-d81137214dc9'),
  ('Confecciones Erica', 'Vestido Reto de Algodão', 'Corte reto sem pences, em algodão de estoque parado há anos.', 22900, '1657815929003-b97cc426cb3d'),
  ('Confecciones Erica', 'Suéter de Malha Reciclada', 'Fio de poliéster reciclado, tricotado em ponto meia com gola redonda.', 23500, '1611911813383-67769b37a149'),
  ('Confecciones Erica', 'Colete Acolchoado de Retalhos', 'Colete quente com enchimento reciclado e frente montada em retalhos.', 26900, '1583316174775-bd6dc0e9f298'),

  -- Mistura — roupas
  ('Mistura', 'Jaqueta Jeans com Pintura', 'Pintura feita à mão nas costas, sobre jaqueta jeans resgatada.', 31900, '1601036572102-f8cd483c9518'),
  ('Mistura', 'Calça Cargo Reconstruída', 'Bolsos de uniformes descartados aplicados sobre calça de brim recuperada.', 26900, '1618393649689-c997c7455ef5'),
  ('Mistura', 'Suéter Listrado de Retalhos', 'Listras formadas pelos próprios fios doados, sem tingimento adicional.', 24500, '1641642231157-0849081598a2'),
  ('Mistura', 'Casaco de Lã Patchwork', 'Blocos de lã e tweed combinados em patchwork, com forro de cetim resgatado.', 38900, '1568371600021-36b968768c30'),
  ('Mistura', 'Vestido Curto de Malha', 'Malha recuperada em modelagem justa, com barra arrematada à mão.', 21900, '1564584217132-2271feaeb3c5'),

  -- Sena — roupas
  ('Sena', 'Casaco Longo de Retalhos', 'Casaco de comprimento longo, montado em blocos de lã e tweed doados.', 49900, '1780504542528-b950bc6c6b39'),
  ('Sena', 'Jaqueta Jeans Bordada', 'Bordado aplicado sobre jeans resgatado, com flores nas costas e nos punhos.', 32900, '1517841905240-472988babdf9'),
  ('Sena', 'Suéter de Tricô Bicolor', 'Dois fios doados tricotados juntos, criando o efeito bicolor no ponto.', 27900, '1631541911232-72bc7448820a'),
  ('Sena', 'Camisa Social de Linho', 'Camisa social recuperada, com gola e punhos refeitos em linho contrastante.', 24900, '1693008561904-4aea66aa18ca'),
  ('Sena', 'Bolsa Tote de Retalhos Grandes', 'Sacola ampla montada com os retalhos maiores, forrada em lona reaproveitada.', 29900, '1548036328-c9fa89d128fa')
) as v(marca, produto, descricao, preco, foto)
join brands b on b.name = v.marca
where not exists (
  select 1 from products p where p.brand_id = b.id and p.name = v.produto
);

-- ---------------------------------------------------------------------
-- Conferência — última consulta, é o que o painel exibe
-- ---------------------------------------------------------------------
select b.name as marca,
       count(p.id) filter (where p.status = 'active') as ativos,
       count(p.id) filter (where p.status = 'sold')   as vendidos,
       count(p.id) filter (where p.photo_url is null) as sem_foto
from brands b
left join products p on p.brand_id = b.id
group by b.name
order by b.name;
