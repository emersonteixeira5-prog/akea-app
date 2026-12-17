# scripts/

Verificações que rodam sem banco, sem rede e sem dependência nova.

## `verificar-paginacao.ts`

Exercita as funções puras de `src/services/paginacao.ts` e
`src/services/erros.ts`: cálculo de faixa, junção de páginas sem
duplicar, detecção de fim de lista e resumo de erro.

Rodar:

    npx tsc scripts/verificar-paginacao.ts --ignoreConfig --outDir .tmp-verif --module commonjs --target es2020 --moduleResolution bundler --skipLibCheck --esModuleInterop
    node .tmp-verif/scripts/verificar-paginacao.js

Sai com código 1 se algo falhar, então serve em CI.

Usa o `tsc` que o projeto já tem. **Não** há framework de teste aqui de
propósito: instalar um é decisão de projeto, não efeito colateral de uma
correção.

## O que isto NÃO prova

A lógica de paginação, não as consultas. Nada aqui toca em PostgREST,
RLS ou PostgreSQL. Que `order=created_at.desc,id.desc` com `range`
devolva páginas sem sobreposição no banco de verdade continua
**não verificado** — depende do ambiente de teste descrito em
`supabase/testes/AMBIENTE_DE_TESTE.md`, e precisa de mais de 20 linhas
numa das listas para a segunda página existir.
