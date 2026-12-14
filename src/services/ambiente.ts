/**
 * Diz contra qual projeto Supabase o app está falando.
 *
 * Existe porque trocar a URL no `.env` para testar e esquecer de voltar
 * é o jeito mais fácil de achar que está testando e estar escrevendo em
 * produção — as duas telas são idênticas e o app não dava nenhum sinal.
 *
 * REGRAS QUE ESTE ARQUIVO SEGUE
 *
 * 1. A identificação é pela URL do projeto, nunca pela chave. Chave é
 *    credencial; URL é endereço. Comparar credencial para decidir o que
 *    mostrar na tela seria usar um segredo como se fosse rótulo.
 *
 * 2. O projeto de produção é declarado EXPLICITAMENTE, em
 *    EXPO_PUBLIC_SUPABASE_PROD_REF. Não há lista de "projetos de teste"
 *    conhecidos: a pergunta é "este é o de produção?", e não "este
 *    parece de teste?".
 *
 * 3. Projeto desconhecido NUNCA é tratado como produção. Se a variável
 *    não estiver configurada, ou a URL não bater, o aviso aparece. O
 *    erro que importa evitar é o silêncio: um aviso a mais custa um
 *    segundo de atenção, um aviso a menos custa dado de produção.
 *
 * Nada aqui toca em autenticação, cadastro, permissão ou dado.
 */

declare const process: {
  env: {
    EXPO_PUBLIC_SUPABASE_URL?: string;
    EXPO_PUBLIC_SUPABASE_PROD_REF?: string;
  };
};

export type Ambiente = 'producao' | 'outro' | 'desconhecido';

/**
 * O identificador do projeto é o primeiro rótulo da URL:
 * `https://abcdefgh.supabase.co` -> `abcdefgh`. Não é segredo — vai no
 * app publicado, em texto claro, como todo endereço.
 */
export function refDoProjeto(url: string | undefined): string | null {
  if (!url) return null;
  const m = url.match(/^https?:\/\/([a-z0-9-]+)\.supabase\.(co|in)\b/i);
  return m ? m[1].toLowerCase() : null;
}

const REF_ATUAL = refDoProjeto(process.env.EXPO_PUBLIC_SUPABASE_URL);
const REF_PROD = (process.env.EXPO_PUBLIC_SUPABASE_PROD_REF ?? '').trim().toLowerCase();

export const ambiente: Ambiente =
  REF_PROD === ''
    ? // Produção não foi declarada. Não dá para afirmar que este é o
      // projeto certo, então não se afirma.
      'desconhecido'
    : REF_ATUAL === REF_PROD
      ? 'producao'
      : 'outro';

/** O que mostrar na faixa. Só o identificador do projeto, nunca a chave. */
export const rotuloDoAmbiente: string | null =
  ambiente === 'producao'
    ? null
    : ambiente === 'desconhecido'
      ? 'AMBIENTE NÃO DECLARADO' + (REF_ATUAL ? ` · ${REF_ATUAL}` : '')
      : `PROJETO DE TESTE · ${REF_ATUAL ?? 'sem URL'}`;
