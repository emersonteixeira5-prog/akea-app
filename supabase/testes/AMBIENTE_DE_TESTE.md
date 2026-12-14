# Ambiente de teste descartável

Como levantar um projeto Supabase novo no estado atual do AKEA, para
validar migrations sem tocar em produção.

---

## O que descobri antes de escrever isto

**As migrations sozinhas não reconstroem o banco.** Conferi as dezessete,
da `0001` à `0017`: **nenhuma cria tabela, exceto a `0015`**. Todas as
outras são `alter table`, `create policy`, `create function`, `grant` —
deltas sobre uma estrutura que já existe.

Essa estrutura vem do `schema.sql`. Ou seja: `schema.sql` é obrigatório
como base, mesmo estando desatualizado. O que ele está é **incompleto**,
não errado — ele parou no estado de depois da `0002`.

**E isso funciona, porque a sobreposição é inofensiva.** Verifiquei:

- `0001` usa `add column if not exists` — as duas colunas já estão no
  `schema.sql`, então ela não faz nada e não reclama.
- `0002` usa `drop policy if exists` antes de cada `create policy`, e
  `create or replace function` — reaplica por cima sem conflito.

Então a sequência `schema.sql` → `0001` → … → `0017` é segura. As duas
primeiras são praticamente no-ops; da `0003` em diante é tudo novo.

**Não criei um segundo esquema.** Nada aqui duplica a definição das
tabelas: o procedimento usa os arquivos originais, na ordem original.

---

## Pré-requisitos que não estão no repositório

Três coisas o projeto real tem e os arquivos não trazem.

### 1. Buckets de Storage — e eles falham em silêncio

A `0008` e a `0011` fazem `update storage.buckets ... where id = '...'`.
**Se o bucket não existir, o update acerta zero linhas e não dá erro.** A
migration "passa", e o teto de tamanho e a leitura pública não são
aplicados. Num projeto novo, sem os buckets, você teria duas migrations
verdes que não fizeram nada.

Por isso `00_buckets_de_teste.sql` existe: cria os seis buckets que as
migrations citam (`Logos`, `Videos`, `avatars`, `product-photos`,
`result-photos`, `donation-photos`) antes da `0008`.

### 2. Usuários no Auth

`auth.users` é gerenciada pelo Supabase — hash de senha, identidades,
confirmação de e-mail. Inserir linha ali na mão funciona às vezes e
quebra de formas difíceis de diagnosticar.

Crie **dois** pelo painel: *Authentication → Users → Add user*. Dois, não
um: o segundo é o que prova que um usuário não lê o documento do outro.
Com um só, o teste 5 é **pulado** e a RLS não é verificada.

Criar pelo painel também exercita o gatilho `on_auth_user_created`, que é
parte do que se quer testar.

### 3. Configuração do Auth

Só importa para testar o **cadastro pelo app**, não para os testes SQL:

- *Authentication → Providers → Email*: se "Confirm email" estiver ligado
  (padrão), `signUp` não devolve sessão, e o cadastro de marca falha por
  falta de `auth.uid()`. Para testar o fluxo de ponta a ponta sem mexer
  em caixa de e-mail, **desligue** no projeto descartável.
- *Authentication → URL Configuration*: a *Site URL* é para onde vai o
  link de recuperação de senha. É o item C6 da auditoria, e o projeto de
  teste é onde dá para conferir sem risco.

---

## Procedimento de reconstrução

No **projeto novo e vazio**, SQL Editor, um arquivo por vez, lendo a
saída de cada um antes de seguir.

| # | arquivo | observação |
|---|---|---|
| 1 | `supabase/schema.sql` | cria tabelas, RLS, gatilhos. Base obrigatória |
| 2 | `testes/00_buckets_de_teste.sql` | antes da `0008`, senão ela não faz efeito |
| 3 | `migrations/0001` … `0014` | na ordem. `0001` e `0002` são no-ops |
| 4 | `migrations/0015` | cria `brand_private` |
| 5 | `migrations/0017` | `criar_marca`. Depende da `0015` |
| 6 | criar 2 usuários no painel | *Authentication → Users → Add user* |
| 7 | `testes/01_dados_minimos.sql` | confere os usuários e cria a marca |
| 8 | `testes/testes_0017_criar_marca.sql` | os testes. Termina em `rollback` |
| 9 | `migrations/0016` | **por último**, e só depois dos testes |

A `0016` vai por último de propósito: ela remove `brands.cnpj_cpf`, e é a
etapa que a sequência de implantação executa **depois** de o app novo
estar no ar. Testá-la antes inverteria a ordem que se quer validar.

### Etapas sensíveis a dado

- **`0007`** faz `update brands ... where name = 'Akea'`. Em banco vazio
  acerta zero linhas, sem erro. Normal.
- **`0012`** procura as chaves estrangeiras pelo catálogo e **levanta
  exceção** se não achar. Em banco vindo do `schema.sql` elas existem. Se
  essa migration reclamar, o passo 1 não rodou inteiro.
- **`0016`** depende de haver documento nos dois lugares para exercitar a
  detecção de divergência. Para testá-la de verdade, crie o conflito a
  mão: preencha `brands.cnpj_cpf` e `brand_private.cnpj_cpf` com valores
  **diferentes** na mesma marca e confirme que ela **aborta** nomeando a
  marca, sem apagar a coluna.

---

## O que continua sem validação

Nada abaixo foi executado. **Não considere nenhuma correção validada até
rodar.**

| o que | depende de |
|---|---|
| sintaxe plpgsql aceita pelo servidor | passos 1–5 e 9 |
| os 9 casos de `testes_0017` | passo 8 |
| atomicidade de `criar_marca` | passo 8, teste 3 |
| `anon` sem `EXECUTE` | passo 8, teste 0a |
| divergência abortando na `0016` | passo 9 com conflito montado a mão |
| rollback da `0015` recuperando documento | criar marca pelo app novo, depois rodar o rollback |
| cadastro e perfil no app | app apontado para o projeto de teste |
| web **e** nativo | idem, nos dois alvos |

As verificações locais que **foram** feitas: `npx tsc --noEmit` limpo,
`$$` pareados nos sete arquivos SQL, todo `begin` com `commit` ou
`rollback`, parênteses balanceados. Isso pega arquivo truncado e
delimitador aberto. **Não pega erro de sintaxe** que só o PostgreSQL
recusa, nem lógica errada.

---

## Como apontar o app para o projeto de teste

No `.env`, trocar `EXPO_PUBLIC_SUPABASE_URL` e
`EXPO_PUBLIC_SUPABASE_ANON_KEY` pelos do projeto descartável
(*Settings → API*), e reiniciar o `expo start`.

**Confira a URL antes de cada teste de escrita.** O app não avisa em qual
projeto está, e as duas telas são idênticas. Terminar o teste e esquecer
de voltar o `.env` é o jeito mais fácil de achar que está testando e
estar mexendo em produção.
