# Implantação do CPF em tabela privada — 0015 e 0016

Duas migrations, e a ordem entre elas e a publicação do app **não é
opcional**. Trocar a ordem quebra o cadastro de marca.

## Por que duas etapas

O app que está no ar grava `cnpj_cpf` em `brands`. O app novo grava em
`brand_private`. Qualquer sequência de um passo só deixa um dos dois
falando com um banco que não é o que ele espera:

| sequência | o que acontece |
|---|---|
| remover a coluna, depois publicar | app antigo falha ao inserir em `brands` — **a marca nem é criada** |
| publicar, depois criar a tabela | app novo grava em tabela que não existe — **documento perdido** no intervalo |

Por isso a coluna antiga e a tabela nova **coexistem** durante a troca.

## A sequência

**1. Rodar a `0015`.** Cria `brand_private`, configura RLS e privilégios,
copia o que já existe. **Não apaga nada.** O app que está no ar continua
funcionando sem perceber diferença.

**2. Publicar o app atualizado.** A partir daqui, cadastro novo grava em
`brand_private`.

**3. Conferir.** Cadastre uma marca de teste com documento preenchido e
confirme que o valor aparece em `brand_private`. Só prossiga depois de
ver isso acontecer.

**4. Rodar a `0016`.** Ela recolhe o que tiver entrado pela coluna antiga
na janela entre os passos 1 e 2, confere valor a valor e só então remove
`brands.cnpj_cpf`. Se um só valor não bater, ela aborta e não apaga nada.

## O que fica exposto durante a troca

Entre o passo 1 e o passo 4, **`brands.cnpj_cpf` continua pública** — é o
preço de não quebrar o cadastro. A janela é controlada por você: quanto
mais curta, melhor.

Se precisar fechar a exposição antes de concluir a troca, dá para zerar
os valores da coluna antiga depois do passo 1 (os documentos já estarão
em `brand_private`). Isso mantém a coluna existindo para o app antigo
gravar, sem nada público dentro. **Não deixei isso automático de
propósito:** é uma decisão sua, não um efeito colateral de rodar um
arquivo.

## Desfazer

| situação | arquivo |
|---|---|
| antes do passo 4 | `rollback/0015_desfazer.sql` — apaga a tabela nova; os dados seguem em `brands` |
| depois do passo 4 | `rollback/0016_desfazer.sql` — recria a coluna e devolve os valores |

`0015_desfazer.sql` **se recusa a rodar** se a `0016` já tiver passado,
porque aí ele destruiria o único lugar onde os documentos estão.
