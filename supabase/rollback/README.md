# Como desfazer

Um arquivo por migration que mexe em dado ou em estrutura, com o mesmo
número. `0015_desfazer.sql` desfaz a `0015`.

**Nenhum deles apaga dado.** Um rollback feito às pressas, num momento de
aperto, é exatamente quando se perde coisa sem querer — então eles
restauram o estado anterior e deixam o que sobrou para você remover
depois, com calma e de propósito.

## Antes de rodar qualquer um

1. Confira o que você tem agora, não o que acha que tem.
2. Rode a consulta de conferência no fim do arquivo da migration.
3. Rollback de banco **não** desfaz o código: se a migration veio com um
   PR, volte o código junto (`git revert` do merge), senão o app fica
   falando com um banco que não é mais o que ele espera.

## Migrations sem arquivo aqui

As que só adicionam (coluna nova, política nova, privilégio) não têm
rollback escrito: desfazer é remover o que foi adicionado, e isso não
corre risco de perder dado. As que **movem ou apagam** dado sempre têm.
