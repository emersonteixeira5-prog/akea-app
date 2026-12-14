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

---

## Validando a `0016`: dois cenários independentes

A `0016` tem duas regras que só aparecem com dado montado de propósito.
Rode **um de cada vez**, cada um a partir de um banco já com a `0015`
aplicada e a `0016` ainda **não** aplicada.

### Cenário A — privado preenchido, coluna antiga vazia

É o caso da marca cadastrada pelo **app novo**: o documento nunca passou
pela coluna velha.

```sql
-- preparar
update public.brands set cnpj_cpf = null where name = 'Marca de teste';
insert into public.brand_private (brand_id, cnpj_cpf)
select id, 'PRIVADO-999' from public.brands where name = 'Marca de teste'
on conflict (brand_id) do update set cnpj_cpf = 'PRIVADO-999';
```

Rode a `0016`. **Esperado:** passa, remove a coluna, e
`brand_private.cnpj_cpf` continua `PRIVADO-999`.

**O que isso prova:** a cópia não sobrescreve com nulo nem apaga o valor
privado. Era exatamente o defeito da versão anterior da migration, em que
o `coalesce` fazia o lado antigo vencer sempre.

```sql
-- conferir depois
select cnpj_cpf from public.brand_private bp
  join public.brands b on b.id = bp.brand_id
 where b.name = 'Marca de teste';   -- esperado: PRIVADO-999
```

### Cenário B — valores diferentes nos dois lados

```sql
-- preparar (a partir de um banco SEM a 0016 aplicada)
update public.brands set cnpj_cpf = 'ANTIGO-111' where name = 'Marca de teste';
insert into public.brand_private (brand_id, cnpj_cpf)
select id, 'PRIVADO-222' from public.brands where name = 'Marca de teste'
on conflict (brand_id) do update set cnpj_cpf = 'PRIVADO-222';
```

Rode a `0016`. **Esperado:** `ABORTADO`, com a mensagem **nomeando**
`Marca de teste`.

```sql
-- conferir depois: NADA pode ter mudado
select (select count(*) from information_schema.columns
         where table_name = 'brands' and column_name = 'cnpj_cpf')  as coluna_ainda_existe,  -- 1
       (select cnpj_cpf from public.brands where name = 'Marca de teste')      as antigo,     -- ANTIGO-111
       (select bp.cnpj_cpf from public.brand_private bp join public.brands b on b.id = bp.brand_id
         where b.name = 'Marca de teste')                                      as privado;    -- PRIVADO-222
```

**O que isso prova:** com conflito, a migration não escolhe por conta
própria. Não existe regra automática que saiba qual dos dois é o certo —
o antigo pode ser digitação recente no app velho, o privado pode ser
correção feita no perfil. Abortar é a única resposta honesta.

Como o cenário B aborta sem alterar nada, dá para corrigir o conflito e
rodar de novo no mesmo banco. O cenário A, não: ele **conclui** e remove
a coluna.

---

## Testando o rollback da `0015` — precisa de outro banco

**A sequência acima não serve para isso**, e esse é um furo que eu tinha
deixado: o passo 9 aplica a `0016`, que remove `brands.cnpj_cpf` — e é
exatamente a coluna que o rollback da `0015` precisa para devolver os
documentos. Depois da `0016`, ele **se recusa a rodar**, de propósito,
porque apagaria o único lugar onde os documentos estão.

Então o teste do rollback vai num **segundo projeto descartável**, ou
numa cópia do primeiro feita **antes** do passo 9. Reconstrua até o passo
8 e pare ali.

### A ordem segura do rollback completo

O rollback da `0015` apaga `brand_private`. Mas duas outras coisas
dependem dela, e desfazer fora de ordem quebra o app:

| ordem | o quê | por quê |
|---|---|---|
| 1 | **reverter o app** | o app novo grava em `brand_private` e chama `criar_marca`. Enquanto estiver no ar, apagar os dois quebra o cadastro |
| 2 | **`rollback/0017_desfazer.sql`** | remove `criar_marca`. A função insere em `brand_private`; deixá-la viva com a tabela apagada é erro garantido no cadastro |
| 3 | **`rollback/0015_desfazer.sql`** | devolve os documentos para `brands.cnpj_cpf`, confere e só então apaga a tabela |

Inverter 2 e 3 não corrompe dado — o `0015_desfazer` roda em transação e
confere antes de apagar — mas deixa uma função apontando para tabela
inexistente, e todo cadastro de marca falha até alguém perceber.

### Confirmando que nenhum documento se perdeu

```sql
-- ANTES do rollback: quantos documentos existem, e quantos existem SO
-- no lado privado (os que o app novo criou e nunca passaram por brands)
select count(*) filter (where bp.cnpj_cpf is not null)                      as total_privados,
       count(*) filter (where bp.cnpj_cpf is not null and b.cnpj_cpf is null) as so_no_privado
  from public.brand_private bp
  join public.brands b on b.id = bp.brand_id;
```

Rode o `0015_desfazer.sql` e compare:

```sql
-- DEPOIS: tem que bater com total_privados acima
select count(*) filter (where cnpj_cpf is not null) as documentos_em_brands
  from public.brands;
```

Se `so_no_privado` era maior que zero e os números batem, está provado o
que importa: **o rollback não perdeu o que o app novo criou.** Era o
defeito da versão anterior, que apagava a tabela checando apenas se a
coluna antiga existia.

Para exercitar a recusa por conflito, monte o cenário B acima e rode o
rollback: ele deve abortar nomeando a marca, sem apagar nada.

## O que continua sem validação

Nada abaixo foi executado. **Não considere nenhuma correção validada até
rodar.**

| o que | depende de |
|---|---|
| sintaxe plpgsql aceita pelo servidor | passos 1–5 e 9 |
| os 9 casos de `testes_0017` | passo 8 |
| atomicidade de `criar_marca` | passo 8, teste 3 |
| `anon` sem `EXECUTE` | passo 8, teste 0a |
| `0016` cenário A (privado preservado) | passo 9 com o cenário A montado |
| `0016` cenário B (aborta por conflito) | passo 9 com o cenário B montado |
| rollback da `0015` recuperando documento | **segundo projeto**, parado no passo 8 |
| ordem app → `0017_desfazer` → `0015_desfazer` | idem |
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
(*Settings → API*), e reiniciar o `expo start` — variáveis `EXPO_PUBLIC_*`
entram no pacote na hora do build, então recarregar a página não basta.

**Declare o projeto de produção uma vez**, em
`EXPO_PUBLIC_SUPABASE_PROD_REF`: é o primeiro rótulo da URL de produção.
A partir daí o app mostra uma faixa no topo sempre que **não** estiver
falando com ele:

| situação | faixa |
|---|---|
| apontado para produção | nenhuma |
| apontado para outro projeto | âmbar, `PROJETO DE TESTE · <ref>` |
| `PROD_REF` não preenchida | **vermelha**, `AMBIENTE NÃO DECLARADO · <ref>` |

Projeto desconhecido nunca é tratado como produção: na dúvida, a faixa
aparece. Um aviso a mais custa um segundo de atenção; um aviso a menos
custa dado de produção.

A faixa identifica o projeto pelo endereço, **nunca pela chave**, e não
mostra credencial nenhuma — só o identificador, que já vai no app
publicado como todo endereço.
