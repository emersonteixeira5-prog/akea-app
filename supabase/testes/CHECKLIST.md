# AKEA — Checklist de validação no projeto de teste

Projeto de teste (ref): `________________`  ·  Data: `__________`

Regra: **teste não executado não é teste aprovado.** Resultado
desconhecido fica marcado como pendente, não como passou.

Detalhes e o porquê de cada passo estão em `AMBIENTE_DE_TESTE.md`. Aqui
é só a lista.

---

## 1 · Preparar o ambiente

- [ ] Criar projeto Supabase novo e descartável
- [ ] Confirmar que a URL no topo do painel **não** é a de produção
- [ ] Aplicar `supabase/schema.sql`
- [ ] Aplicar `testes/00_buckets_de_teste.sql`
- [ ] Conferir: 6 buckets, todos com `publico = false`
- [ ] Aplicar `migrations/0001` … `0014`, na ordem
- [ ] Conferir que nenhuma acusou erro
- [ ] **Reconferir os buckets:** agora `publico = true`, `Videos` = 25 MB,
      o resto = 2 MB

> Esse último item não estava na sua lista e é o que mais importa nessa
> parte. A `0008` e a `0011` fazem `update storage.buckets`: sem o
> bucket, acertam zero linhas e **não dão erro**. Passam verdes sem ter
> feito nada. Conferir que os buckets existem não prova que as
> migrations agiram — só reler depois prova.

- [ ] Aplicar `migrations/0015`
- [ ] Aplicar `migrations/0017`

## 2 · Usuários e dados

- [ ] Criar **dois** usuários em *Authentication → Users → Add user*
- [ ] Conferir que os dois têm `profiles` (gatilho `on_auth_user_created`)
- [ ] Desligar "Confirm email" — só se for testar o cadastro pelo app
- [ ] Aplicar `testes/01_dados_minimos.sql`
- [ ] Conferir: 2 usuários, 2 profiles, ≥ 1 marca

## 3 · Função `criar_marca`

Aplicar `testes/testes_0017_criar_marca.sql`. São **onze** verificações,
não oito — a sua lista juntou 0a/0b/0c num item só e 5a/5b noutro.

- [ ] `0a` · `anon` **não** tem EXECUTE
- [ ] `0b` · `authenticated` tem EXECUTE
- [ ] `0c` · a função é SECURITY **INVOKER**
- [ ] `1` · marca + documento numa chamada, sob RLS
- [ ] `2` · marca sem documento não cria linha vazia
- [ ] `2b` · documento só com espaços não cria linha
- [ ] `3` · atomicidade: falha não deixa marca pela metade
- [ ] `4` · recusa sem sessão
- [ ] `5a` · outro usuário **não lê** documento alheio
- [ ] `5b` · outro usuário **não altera** documento alheio
- [ ] `6` · o dono atualiza o próprio documento

**Qualquer `PULADO` invalida o conjunto.** O 5 só roda com dois
usuários; com um só ele se declara pulado, e aí a RLS não foi testada —
que era o defeito da versão anterior deste script.

Resultado: `____ passaram · ____ falharam · ____ pulados`

O script termina em `rollback`: não grava nada.

## 4 · Migration `0016`

**Corrigi o Cenário A da sua lista.** Você escreveu "documento privado
diferente do documento antigo, sem conflito". Pelo código da `0016`, se
os dois lados estão preenchidos e diferentes, **isso é o conflito** —
cai no Cenário B e aborta. O caso A é o oposto: a coluna antiga está
**vazia** e só o lado privado tem valor. É a marca cadastrada pelo app
novo, cujo documento nunca passou pela coluna velha.

**Faça B antes de A, no mesmo banco.** O B aborta sem mudar nada, então
não gasta o banco; e corrigir o conflito do B deixa exatamente o estado
inicial do A. Assim você não precisa de cópia nem de segundo projeto
para esta parte.

### Cenário B — conflito

- [ ] Montar: `brands.cnpj_cpf` = `ANTIGO-111`, `brand_private` = `PRIVADO-222`
- [ ] Rodar a `0016`
- [ ] Confirmar `ABORTADO`, **nomeando** a marca
- [ ] Confirmar que `brands.cnpj_cpf` ainda existe
- [ ] Confirmar que os dois valores estão intactos

### Cenário A — privado preservado

- [ ] Resolver o conflito: `brands.cnpj_cpf = null` nessa marca
- [ ] Rodar a `0016`
- [ ] Confirmar que passou
- [ ] Confirmar `brand_private` = `PRIVADO-222` (intocado)
- [ ] Confirmar que a coluna `brands.cnpj_cpf` sumiu

O SQL de preparação e de conferência está em `AMBIENTE_DE_TESTE.md`.

## 5 · Rollback da `0015`

**Precisa de um banco onde a `0016` ainda não rodou** — ela remove a
coluna que o rollback usa para devolver os documentos. Ou um segundo
projeto descartável, ou fazer esta seção **antes** da seção 4.

- [ ] Criar uma marca **pelo app novo** (documento só em `brand_private`)
- [ ] Anotar: `so_no_privado = ____` (consulta em `AMBIENTE_DE_TESTE.md`)
- [ ] Reverter o app para a versão que não usa `criar_marca`
- [ ] Aplicar `rollback/0017_desfazer.sql`
- [ ] Aplicar `rollback/0015_desfazer.sql`
- [ ] Conferir: `documentos_em_brands` = `total_privados` de antes
- [ ] Confirmar que a leitura pública voltou — é o esperado: rollback
      restaura o estado anterior, defeito incluído

A ordem importa: `criar_marca` insere em `brand_private`. Apagar a tabela
com a função viva quebra todo cadastro de marca.

## 6 · Aplicativo

- [ ] Apontar o `.env` para o projeto de teste
- [ ] Reiniciar o Expo — **recarregar a página não basta**, as variáveis
      `EXPO_PUBLIC_*` entram no pacote no build
- [ ] Confirmar a faixa **âmbar** com o ref do projeto de teste
- [ ] Cadastrar uma marca com documento, na web
- [ ] Abrir o perfil, ler e editar o documento
- [ ] Conferir que o documento **não** aparece em catálogo nem em
      tela pública
- [ ] Repetir no nativo
- [ ] Confirmar que nenhuma chave aparece na faixa nem no console

### O teste que fecha tudo

Sem login nenhum, com a chave anon do projeto de teste:

- [ ] `brands` **não** devolve nenhum campo de documento
- [ ] `brand_private` devolve **zero linhas**

É esta a verificação que prova o trabalho inteiro. Rodar como admin no
SQL Editor **não serve**: admin ignora RLS, e a consulta passa mesmo com
a proteção desligada. Tem que ser pela API, sem sessão.

## 7 · Encerramento

- [ ] Registrar resultados e erros
- [ ] Confirmar que nenhum SQL rodou em produção
- [ ] Restaurar o `.env`
- [ ] Reiniciar o Expo depois de restaurar
- [ ] Confirmar que a faixa **sumiu** (= voltou para produção)
- [ ] Manter os PRs #13 e #14 sem merge

> A faixa agora é o seu sinal nos dois sentidos: âmbar = teste,
> nenhuma = produção. Se depois de restaurar ela continuar aparecendo, o
> `.env` não voltou ou o Expo não reiniciou.

---

## Resultados

| seção | passou | falhou | pendente | observação |
|---|---|---|---|---|
| 1 · ambiente | | | | |
| 2 · usuários e dados | | | | |
| 3 · `criar_marca` (11) | | | | |
| 4 · `0016` A e B | | | | |
| 5 · rollback `0015` | | | | |
| 6 · aplicativo | | | | |
