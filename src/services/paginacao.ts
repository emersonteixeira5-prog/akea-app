/**
 * Pedaços comuns das listas que carregam por página.
 *
 * POR QUE ORDENAR POR DOIS CAMPOS
 *
 * Esta é a parte que não é óbvia. Ordenar só por `created_at desc`
 * parece suficiente, mas não é: quando duas linhas têm o MESMO
 * `created_at`, o PostgreSQL pode devolvê-las em qualquer ordem, e a
 * ordem pode mudar entre uma consulta e outra. Com paginação isso vira
 * defeito de verdade — a mesma linha aparece na página 1 e na 2, e
 * outra não aparece em nenhuma.
 *
 * E empate não é raro aqui: `finalizar_compra` grava todos os
 * `order_items` de uma compra na mesma transação, com o mesmo
 * `now()`. Vários pedidos criados no mesmo instante é o caso normal,
 * não o excepcional.
 *
 * Por isso toda consulta paginada ordena também por `id`, que é único.
 * Com o desempate, a ordem é total e a mesma em toda consulta.
 *
 * O `juntarSemDuplicar` é a segunda trava, para o caso de alguém ter
 * inserido uma linha entre uma página e a seguinte — aí a janela
 * desliza e uma linha pode repetir mesmo com ordem estável.
 */

/**
 * 20 por página: o suficiente para encher a tela mais alta sem deixar
 * espaço em branco, e pouco o bastante para a primeira carga ser rápida
 * no 3G, que é o que boa parte das marcas usa.
 */
export const TAMANHO_DA_PAGINA = 20;

/** A faixa que o `.range()` do supabase-js espera, contando do zero. */
export function faixaDaPagina(pagina: number): [number, number] {
  const inicio = pagina * TAMANHO_DA_PAGINA;
  return [inicio, inicio + TAMANHO_DA_PAGINA - 1];
}

/**
 * Junta a página nova na lista que já está na tela, descartando o que
 * já estava lá.
 *
 * Mantém a ordem de chegada: a lista continua na ordem que o banco
 * mandou, e a linha repetida é ignorada na segunda aparição em vez de
 * empurrar a primeira para o fim.
 */
export function juntarSemDuplicar<T extends { id: string }>(atual: T[], novos: T[]): T[] {
  if (novos.length === 0) return atual;
  const vistos = new Set(atual.map((item) => item.id));
  const inéditos = novos.filter((item) => !vistos.has(item.id));
  return inéditos.length === 0 ? atual : [...atual, ...inéditos];
}

/**
 * Se a página veio cheia, PODE haver mais — não é garantia, mas é a
 * única pista sem pagar uma contagem a cada rolagem. Página incompleta
 * é garantia de fim.
 */
export function podeTerMais(recebidos: number): boolean {
  return recebidos === TAMANHO_DA_PAGINA;
}
