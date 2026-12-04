import { supabase, SUPABASE_URL, type StorageBucket } from '@/services/supabase';

/**
 * Apaga do Storage o arquivo que uma URL pública aponta.
 *
 * POR QUE ISSO EXISTE
 *
 * O nome do arquivo de imagem é um carimbo de tempo
 * (`${userId}/${pasta}/${Date.now()}.jpg`, em useImageUpload), então trocar a
 * foto nunca sobrescreve: cria outra e deixa a anterior no bucket para
 * sempre. Em 02/12 havia quatro logos na pasta de uma única marca, três
 * deles mortos. Com 1 GB no plano Free e vídeo no mesmo balde, o lixo come
 * a cota rápido.
 *
 * A alternativa seria nome fixo por campo (`logo.jpg`) e deixar o upsert
 * resolver. Não serve por dois motivos: a extensão entra no nome, então um
 * JPEG seguido de um PNG continuaria virando dois arquivos; e a URL pública
 * ficaria igual entre as trocas, com o CDN servindo a imagem velha. O nome
 * único resolve os dois, e o preço dele é esta função.
 *
 *
 * ORDEM DE USO, E ELA IMPORTA
 *
 * Chame DEPOIS de a URL nova estar gravada no banco. Apagar antes deixa o
 * registro apontando para um arquivo que não existe mais se a gravação
 * falhar — e aí a tela fica sem imagem sem ninguém ter pedido.
 *
 * Nunca lança. Falha em apagar é só um arquivo a mais ocupando espaço; não
 * é motivo para quebrar o fluxo de quem só queria trocar a foto.
 */
export async function apagarMidiaPelaUrl(
  bucket: StorageBucket,
  urlAntiga: string | null | undefined,
  urlNova?: string | null,
): Promise<void> {
  if (!urlAntiga) return;

  const caminhoAntigo = caminhoDaUrlPublica(bucket, urlAntiga);
  if (!caminhoAntigo) return;

  // O vídeo usa caminho fixo e só muda o sufixo `?v=` para furar o cache do
  // CDN. Sem esta comparação, trocar um mp4 por outro mp4 apagaria o arquivo
  // que acabou de subir — o upsert gravou por cima, é o MESMO objeto.
  const caminhoNovo = urlNova ? caminhoDaUrlPublica(bucket, urlNova) : null;
  if (caminhoNovo && caminhoNovo === caminhoAntigo) return;

  // Cinto e suspensório. A RLS do Storage já só deixa apagar dentro da pasta
  // com o próprio id (akea_midia_delete_dono, migração 0008), mas uma URL
  // vinda do banco é dado de fora: se ela apontar para a pasta de outra
  // pessoa, nem vale a viagem até o servidor.
  const { data } = await supabase.auth.getUser();
  const meuId = data.user?.id;
  if (!meuId || caminhoAntigo.split('/')[0] !== meuId) return;

  const { error } = await supabase.storage.from(bucket).remove([caminhoAntigo]);
  if (error) {
    console.warn('Não foi possível apagar a mídia antiga:', caminhoAntigo, error.message);
  }
}

/**
 * Desmonta uma URL pública do Storage de volta no caminho dentro do bucket.
 *
 * Devolve null quando a URL não é deste projeto, não é deste bucket ou não
 * tem o formato esperado — caso de uma URL externa gravada à mão no banco,
 * que não é nossa para apagar.
 */
function caminhoDaUrlPublica(bucket: StorageBucket, url: string): string | null {
  const prefixo = `${SUPABASE_URL}/storage/v1/object/public/${bucket}/`;
  if (!url.startsWith(prefixo)) return null;

  // Fora o sufixo de versão (`?v=173…`) e qualquer fragmento.
  const resto = url.slice(prefixo.length).split('?')[0].split('#')[0];
  if (!resto) return null;

  // getPublicUrl() escapa o caminho, e há arquivos com espaço no nome —
  // `remove()` espera o caminho cru.
  try {
    return decodeURIComponent(resto);
  } catch {
    return resto;
  }
}
