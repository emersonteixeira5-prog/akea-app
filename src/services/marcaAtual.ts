import { supabase, type Brand } from '@/services/supabase';

/**
 * Busca a marca da conta logada.
 *
 * Existe porque esta mesma consulta estava repetida em oito lugares, sempre
 * com `.maybeSingle()` solto — e o `maybeSingle` devolve ERRO, não a primeira
 * linha, quando o dono tem mais de uma marca. O estrago disso aparecia longe
 * daqui: o navegador achava que o perfil estava incompleto e prendia a conta
 * na tela de "Completar perfil"; o catálogo ficava sem `brandId` e não salvava
 * produto; e a tela de completar perfil, não achando a marca existente,
 * INSERIA outra — que é a origem das marcas fantasma que já foram apagadas à
 * mão por seed.
 *
 * `order + limit(1)` resolve o caso de várias: pega sempre a mais antiga, que
 * é a marca original do cadastro. Uma conta de marca normal tem só uma, então
 * na prática isto muda apenas o comportamento no caso quebrado.
 *
 * O desempate por `id` não é enfeite: as marcas criadas pelo mesmo seed têm
 * `created_at` idêntico ao segundo, e sem um segundo critério o Postgres pode
 * devolver uma diferente a cada consulta — o painel abriria numa marca e o
 * catálogo noutra, na mesma sessão.
 */
export async function buscarMarcaAtual(
  colunas = '*',
): Promise<{ marca: Brand | null; erro: string | null }> {
  const { data: userData } = await supabase.auth.getUser();
  const userId = userData.user?.id;
  if (!userId) return { marca: null, erro: 'Sessão expirada — faça login novamente.' };

  const { data, error } = await supabase
    .from('brands')
    .select(colunas)
    .eq('owner_id', userId)
    .order('created_at', { ascending: true })
    .order('id', { ascending: true })
    .limit(1)
    .maybeSingle();

  if (error) return { marca: null, erro: error.message };
  return { marca: (data as Brand | null) ?? null, erro: null };
}
