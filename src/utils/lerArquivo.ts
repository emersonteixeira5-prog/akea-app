import { Platform } from 'react-native';
import { File } from 'expo-file-system';

/**
 * Lê o arquivo escolhido (foto da câmera, da galeria) como bytes crus.
 *
 * Por que isto existe, e por que NÃO é um `fetch` na uri do arquivo:
 *
 * No aparelho, o `fetch` de uma uri `file://` devolveu uma resposta de
 * sucesso cujo corpo era o texto "File not found" — 14 bytes. O upload
 * seguiu adiante e gravou esses 14 bytes no Storage como se fossem a foto.
 * A checagem que existia só barrava arquivo de ZERO byte, então o app disse
 * "logo atualizada", e o que estava no servidor era uma mensagem de erro
 * com extensão .jpg. Foi assim com a primeira foto tirada pela câmera
 * (02/12, 22:45) — dá para conferir, o arquivo ainda está lá.
 *
 * O `expo-file-system` lê o arquivo pelo sistema de arquivos, sem rede no
 * meio, e diz antes se ele existe. Ele já vinha junto com o `expo`, então
 * não é módulo nativo novo: o APK que está na fila também o tem, e a
 * correção chega nele por update, sem build.
 *
 * Na web o caminho continua sendo o `fetch`: lá a uri é um `blob:` criado
 * pelo próprio navegador, que o expo-file-system não enxerga, e esse
 * caminho já estava funcionando.
 */
export async function lerBytes(uri: string): Promise<Uint8Array> {
  if (Platform.OS === 'web') {
    const resposta = await fetch(uri);
    // Sem este `ok` foi que o "File not found" passou: uma resposta de erro
    // tem corpo, e um corpo serve de arquivo para quem não conferir o status.
    if (!resposta.ok) {
      throw new Error(`Não foi possível ler o arquivo escolhido (${resposta.status}).`);
    }
    return new Uint8Array(await resposta.arrayBuffer());
  }

  const arquivo = new File(uri);
  if (!arquivo.exists) {
    throw new Error('O arquivo escolhido não foi encontrado no aparelho.');
  }
  return await arquivo.bytes();
}

/**
 * Menor tamanho que ainda pode ser uma foto. Abaixo disto é mensagem de erro
 * salva por engano, arquivo truncado ou leitura que falhou sem avisar — e é
 * melhor recusar do que publicar uma imagem quebrada no perfil de alguém.
 */
export const MINIMO_PLAUSIVEL_BYTES = 1024;
