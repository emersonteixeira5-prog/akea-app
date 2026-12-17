/**
 * Verificação das funções puras de paginação e de erro.
 *
 * NÃO precisa de PostgreSQL, de rede nem de Supabase: só exercita a
 * lógica que decide faixas, junta páginas e resume erro. É por isso que
 * dá para rodar aqui, e é também o limite do que isto prova — o
 * comportamento das CONSULTAS continua sem verificação até rodarem
 * contra um banco.
 *
 * Roda sem dependência nova: compila com o tsc que o projeto já tem.
 * Ver scripts/README.md.
 */
import { TAMANHO_DA_PAGINA, faixaDaPagina, juntarSemDuplicar, podeTerMais } from '../src/services/paginacao';
import { resumoDoErro } from '../src/services/erros';

// O projeto nao tem @types/node (nao precisa: e um app Expo). Declarado
// aqui so para este script, em vez de acrescentar dependencia.
declare const process: { exit(codigo: number): never };

let falhas = 0;
function conferir(nome: string, real: unknown, esperado: unknown) {
  const a = JSON.stringify(real);
  const b = JSON.stringify(esperado);
  if (a === b) {
    console.log(`  PASSOU  ${nome}`);
  } else {
    console.log(`  FALHOU  ${nome}\n          esperado ${b}\n          veio     ${a}`);
    falhas++;
  }
}

console.log('\nfaixaDaPagina — as faixas nao podem se sobrepor nem deixar buraco');
conferir('pagina 0', faixaDaPagina(0), [0, TAMANHO_DA_PAGINA - 1]);
conferir('pagina 1', faixaDaPagina(1), [TAMANHO_DA_PAGINA, TAMANHO_DA_PAGINA * 2 - 1]);
conferir('pagina 2', faixaDaPagina(2), [TAMANHO_DA_PAGINA * 2, TAMANHO_DA_PAGINA * 3 - 1]);
// O fim de uma faixa tem de ser exatamente o inicio da seguinte menos 1.
const [, fim0] = faixaDaPagina(0);
const [ini1] = faixaDaPagina(1);
conferir('faixas encostam sem buraco', ini1, fim0 + 1);

console.log('\njuntarSemDuplicar — a mesma linha nunca aparece duas vezes');
const a1 = [{ id: 'a' }, { id: 'b' }];
conferir('pagina seguinte inteira', juntarSemDuplicar(a1, [{ id: 'c' }]), [{ id: 'a' }, { id: 'b' }, { id: 'c' }]);
conferir('linha repetida e ignorada', juntarSemDuplicar(a1, [{ id: 'b' }, { id: 'c' }]), [{ id: 'a' }, { id: 'b' }, { id: 'c' }]);
conferir('pagina toda repetida nao muda nada', juntarSemDuplicar(a1, [{ id: 'a' }, { id: 'b' }]), a1);
conferir('pagina vazia nao muda nada', juntarSemDuplicar(a1, []), a1);
conferir('a ordem de chegada e mantida', juntarSemDuplicar([{ id: 'b' }], [{ id: 'a' }]), [{ id: 'b' }, { id: 'a' }]);

console.log('\npodeTerMais — pagina incompleta e fim garantido');
conferir('pagina cheia', podeTerMais(TAMANHO_DA_PAGINA), true);
conferir('pagina pela metade', podeTerMais(TAMANHO_DA_PAGINA - 1), false);
conferir('pagina vazia', podeTerMais(0), false);

console.log('\nresumoDoErro — o que a pessoa ve embaixo da frase do app');
conferir('mensagem e codigo', resumoDoErro({ message: 'permission denied', code: '42501' }), 'permission denied (42501)');
conferir('so mensagem', resumoDoErro({ message: 'falhou' }), 'falhou');
conferir('so codigo', resumoDoErro({ code: '23503' }), '(23503)');
conferir('erro vazio nao vira linha em branco', resumoDoErro({}), '');
conferir('nulo nao quebra', resumoDoErro(null), '');
conferir('message nulo e tratado', resumoDoErro({ message: null, code: null }), '');

console.log(falhas === 0 ? `\nRESULTADO: todas passaram.\n` : `\nRESULTADO: ${falhas} FALHARAM.\n`);
process.exit(falhas === 0 ? 0 : 1);
