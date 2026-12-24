# Adendo ao checklist — paginação e erro

Complementa `CHECKLIST.md`, que está no PR #14. Este arquivo vem com o
PR #15; quando os dois forem mergeados, os dois ficam lado a lado em
`supabase/testes/`.

Vai separado porque a paginação é outra frente: o #15 sai de `master` e
não depende da `0015`, da `0017` nem de nada do CPF.

**Pode rodar sozinho**, num projeto descartável que tenha só o
`schema.sql` e as migrations `0001`–`0014`. Não precisa da `0015` nem da
`0017`.

---

## 8 · Semear volume

Sem isto a paginação não é testável: nenhuma lista do projeto real passa
de 20 linhas, então a primeira página é sempre a última e o botão
"Carregar mais" nunca aparece.

- [ ] Aplicar `testes/02_volume_para_paginacao.sql`
- [ ] Conferir: **25** peças em **5** instantes distintos

As 25 nascem com `created_at` **empatado**, cinco por instante. É de
propósito: empate é justamente o caso que o desempate por `id` existe
para resolver. Tentei provar isso contra produção e não consegui —
lá as nove peças têm datas distintas, e a ordem saiu igual com e sem
desempate. Sem empate no banco, o teste não testa nada.

O arquivo tem duas travas e se recusa a rodar sem a marca `Marca de
teste`, ou num banco com mais de 5 marcas. Produção tinha 15.

## 9 · Ordem estável

- [ ] Rodar a Conferência 2 do arquivo **4 ou 5 vezes**; a ordem tem de
      ser idêntica em todas
- [ ] Trocar para `order by created_at desc` **sozinho**, sem o `id`, e
      repetir
- [ ] Anotar se a ordem variou: `_____`

Se não variar, **não** conclua que o desempate é dispensável. O
PostgreSQL não promete ordem nenhuma entre linhas empatadas, e o plano
muda quando a tabela cresce ou ganha índice — que é exatamente quando a
paginação passa a importar. Defeito não observado não é defeito
ausente.

## 10 · Paginação no app

Com o `.env` apontando para o projeto de teste e logado como a marca
dona das peças semeadas.

### Catálogo

- [ ] Abrir o catálogo: aparecem **20** peças
- [ ] A aba "Ativos" mostra o total **real** (25 + as que já existiam),
      não 20 — a contagem vem de consulta própria, não da lista
- [ ] O botão "Carregar mais" aparece
- [ ] Tocar: chegam as 5 restantes e o botão **some** (página incompleta
      é fim garantido)
- [ ] Nenhuma peça repetida na lista
- [ ] Trocar para "Vendidos" e voltar: a lista recarrega do zero, sem
      acumular nem duplicar

### Pedidos da marca

Precisa de pedidos; crie-os pelo checkout, no app, e não por SQL — o
gatilho `guard_order_item_disponivel` é parte do que se quer exercitar.

- [ ] Os contadores das abas batem com o banco
- [ ] Avançar um pedido: ele **sai** da aba atual, o contador dela cai 1
      e o da aba seguinte sobe 1
- [ ] Com mais de 20 numa aba, "Carregar mais" funciona

### Meus pedidos

- [ ] A lista pagina e o botão some no fim

## 11 · Erro do banco não é mais engolido

Provocar uma falha real de permissão, sem desligar RLS: no SQL Editor do
projeto de teste, revogue temporariamente o update de uma coluna que o
perfil grava, tente salvar pelo app, e devolva o privilégio depois.

- [ ] A tela mostra a frase do app **e** uma linha curta com o código
- [ ] O console mostra `message`, `code`, `details` e `hint` separados
- [ ] Nenhuma chave ou credencial aparece na tela ou no console

## 12 · Limpeza

- [ ] Aplicar `testes/03_limpar_volume.sql`
- [ ] Conferir: `sobraram = 0`

Peça que entrou num pedido **não** será apagada: `order_items` aponta
para ela sem cascade e o banco recusa, corretamente. Se acontecer,
deixe-a.

---

## Resultados

| seção | passou | falhou | pendente | observação |
|---|---|---|---|---|
| 8 · volume | | | | |
| 9 · ordem estável | | | | |
| 10 · paginação no app | | | | |
| 11 · erro | | | | |
| 12 · limpeza | | | | |
