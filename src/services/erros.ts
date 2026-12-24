/**
 * Um lugar só para registrar erro e para resumi-lo na tela.
 *
 * POR QUE ISTO EXISTE
 *
 * O erro de salvar dados de pagamento levou horas para ser diagnosticado
 * porque a tela mostrava "não foi possível salvar" e jogava fora o que o
 * banco tinha dito — que era `permission denied for table brands`, com a
 * dica exata de qual GRANT faltava. Erro real é informação.
 *
 * Mas despejar a mensagem crua do PostgreSQL num alerta também não
 * serve: para quem está usando o app, `42501` não quer dizer nada, e um
 * texto em inglês no meio do app em português parece defeito.
 *
 * Então os dois destinos recebem coisas diferentes:
 *
 *   - CONSOLE: o objeto inteiro, com message, details, hint e code. É o
 *     que um desenvolvedor precisa, e é onde ele olha.
 *   - TELA: a frase do app mais uma linha curta de código técnico, para
 *     a pessoa conseguir dizer "deu erro 42501" a quem for ajudar.
 *
 * Nada aqui muda permissão, RLS, documento ou pagamento. É só como o
 * erro é contado.
 */

/** O formato de erro que o supabase-js devolve. */
type ErroDoBanco = {
  message?: string;
  details?: string | null;
  hint?: string | null;
  code?: string | null;
};

function comoErroDoBanco(erro: unknown): ErroDoBanco | null {
  if (erro && typeof erro === 'object') return erro as ErroDoBanco;
  return null;
}

/**
 * Manda o erro inteiro para o console, com um rótulo que diz de onde
 * veio. No nativo isso aparece no terminal do Metro; na web, no console
 * do navegador.
 *
 * `onde` é um identificador curto e estável, tipo `perfil:logo`, para
 * dar para procurar.
 */
export function registrarErro(onde: string, erro: unknown): void {
  const e = comoErroDoBanco(erro);
  // Separado em campos em vez de um objeto só: o console do navegador
  // colapsa objeto grande, e aí o `hint` — que costuma ser a parte que
  // resolve — fica escondido atrás de uma setinha.
  console.error(`[AKEA ${onde}]`, {
    message: e?.message ?? String(erro),
    code: e?.code ?? null,
    details: e?.details ?? null,
    hint: e?.hint ?? null,
  });
}

/**
 * Uma linha curta para pôr abaixo da frase do app.
 *
 * Devolve string vazia quando não há nada de útil a dizer — e aí quem
 * chama não acrescenta linha nenhuma, em vez de mostrar um "undefined"
 * ou um parágrafo em branco.
 */
export function resumoDoErro(erro: unknown): string {
  const e = comoErroDoBanco(erro);
  if (!e) return '';

  const texto = (e.message ?? '').trim();
  const codigo = (e.code ?? '').trim();

  if (!texto && !codigo) return '';
  if (!codigo) return texto;
  if (!texto) return `(${codigo})`;
  return `${texto} (${codigo})`;
}

/**
 * O par completo: registra no console e devolve o texto pronto para o
 * alerta, já com a frase do app na frente.
 *
 * `frase` é o texto traduzido — este arquivo não conhece i18n de
 * propósito, para não virar um lugar onde se decide o que o usuário lê.
 */
export function relatarErro(onde: string, frase: string, erro: unknown): string {
  registrarErro(onde, erro);
  const resumo = resumoDoErro(erro);
  return resumo ? `${frase}\n\n${resumo}` : frase;
}
