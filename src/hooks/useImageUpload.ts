import { useState } from 'react';
import { Platform } from 'react-native';
import * as ImagePicker from 'expo-image-picker';
import { supabase, type ImageBucket } from '@/services/supabase';
import { showAlert } from '@/utils/alert';

/** Teto do bucket de imagem, o mesmo de 0008_storage_politicas.sql. */
const TETO_BYTES = 10 * 1024 * 1024;

/** Mesmas opções para câmera e galeria: a pessoa enquadra a foto nas duas. */
const OPCOES = {
  mediaTypes: ImagePicker.MediaTypeOptions.Images,
  allowsEditing: true,
  quality: 0.8,
};

/**
 * Extensão do arquivo, nesta ordem: nome do arquivo, mimeType, e só então a
 * URI.
 *
 * A URI não serve sozinha. Na web ela é um blob URL
 * (`blob:http://localhost:8081/5f2e…`) e não tem ponto nenhum depois do host,
 * então o `uri.split('.').pop()` de antes devolvia a URL INTEIRA como se
 * fosse a extensão — o caminho ia para o Storage com um nome impossível. Na
 * câmera do iOS acontece algo parecido: a URI é um arquivo temporário cujo
 * nome nem sempre traz extensão.
 *
 * Isso nunca apareceu antes porque nenhum upload do app chegava ao Storage
 * até as políticas do 0008 existirem — toda tentativa parava antes, na RLS.
 */
function extensaoDe(asset: ImagePicker.ImagePickerAsset): string {
  const doNome = asset.fileName?.includes('.')
    ? asset.fileName.split('.').pop()?.toLowerCase()
    : undefined;
  const doMime = asset.mimeType?.startsWith('image/')
    ? asset.mimeType.slice('image/'.length).toLowerCase()
    : undefined;
  const daUri = asset.uri.split('.').pop()?.toLowerCase();
  // Uma extensão de verdade é curta e só tem letras e números; qualquer coisa
  // fora disso é pedaço de URL ou de base64 e é descartada aqui.
  const plausivel = (e?: string) => (e && /^[a-z0-9]{1,5}$/.test(e) ? e : undefined);

  const ext = plausivel(doNome) ?? plausivel(doMime) ?? plausivel(daUri) ?? 'jpg';
  return ext === 'jpeg' ? 'jpg' : ext;
}

/**
 * Faz upload de uma imagem para o bucket indicado do Supabase Storage e
 * devolve a URL pública.
 *
 * Duas portas de entrada, a mesma subida: `takeAndUpload` abre a câmera e
 * `pickAndUpload` abre a galeria. Quem chama escolhe — o menu com as duas
 * opções é o componente EscolherFotoModal.
 *
 * A lista de buckets vive em services/supabase.ts, junto do cliente, porque
 * o upload de vídeo também precisa dela. `ImageBucket` exclui `Videos`.
 */
export function useImageUpload(bucket: ImageBucket) {
  const [uploading, setUploading] = useState(false);

  async function enviar(asset: ImagePicker.ImagePickerAsset, folder: string): Promise<string | null> {
    if (asset.fileSize && asset.fileSize > TETO_BYTES) {
      showAlert(
        'Imagem muito grande',
        `Esta imagem tem ${(asset.fileSize / 1048576).toFixed(1)} MB. O limite é 10 MB.`,
      );
      return null;
    }

    setUploading(true);

    try {
      // A primeira pasta do caminho tem de ser o id do usuário logado: é nela
      // que as políticas do Storage se apoiam para deixar cada dono escrever
      // só no que é seu (ver supabase/migrations/0008_storage_politicas.sql).
      // Sem isso, qualquer conta logada sobrescreveria o logo de outra marca,
      // porque os nomes de arquivo são previsíveis e o upsert está ligado.
      const { data: sessionData } = await supabase.auth.getSession();
      const userId = sessionData.session?.user.id;
      if (!userId) {
        showAlert('Sessão expirada', 'Faça login novamente para enviar a imagem.');
        return null;
      }

      const response = await fetch(asset.uri);
      const bruto = await response.blob();

      // blob vazio acontece quando o fetch de file:// falha no Android: sem
      // esta checagem o upload "dá certo" e grava um arquivo de 0 byte, que
      // depois aparece como imagem quebrada no app do usuário.
      if (!bruto.size) {
        showAlert('Falha no upload', 'Não foi possível ler o arquivo escolhido. Tente novamente.');
        return null;
      }

      // O tipo tem de estar NO BLOB, não só na opção `contentType`.
      //
      // Quando o corpo é um Blob, o supabase-js monta um FormData e manda
      // multipart — e aí o `contentType` das opções é ignorado: quem decide é
      // o tipo que o próprio Blob carrega. O blob que volta do fetch de uma
      // uri blob:/file: costuma vir sem tipo, e o padrão do navegador para
      // uma entrada de FormData sem tipo é `text/plain`.
      //
      // Não é teoria: a primeira logo enviada pelo app (02/12) está gravada
      // no Storage como text/plain, sendo um JPEG. Aparece no app porque o
      // navegador adivinha pelo conteúdo, mas qualquer lugar que respeite o
      // tipo declarado trata a imagem como arquivo de texto.
      const tipo = asset.mimeType || bruto.type || 'image/jpeg';
      const blob = bruto.type === tipo ? bruto : new Blob([bruto], { type: tipo });

      const path = `${userId}/${folder}/${Date.now()}.${extensaoDe(asset)}`;

      const { error: uploadError } = await supabase.storage
        .from(bucket)
        .upload(path, blob, {
          contentType: tipo,
          upsert: true,
        });

      if (uploadError) {
        showAlert('Falha no upload', uploadError.message);
        return null;
      }

      const { data } = supabase.storage.from(bucket).getPublicUrl(path);
      return data.publicUrl;
    } catch (err: unknown) {
      showAlert('Erro ao fazer upload', String(err instanceof Error ? err.message : err));
      return null;
    } finally {
      setUploading(false);
    }
  }

  /** Abre a galeria. */
  async function pickAndUpload(folder = 'uploads'): Promise<string | null> {
    const { status } = await ImagePicker.requestMediaLibraryPermissionsAsync();
    if (status !== 'granted') {
      showAlert('Permissão necessária', 'Precisamos de acesso à galeria para selecionar fotos.');
      return null;
    }

    const result = await ImagePicker.launchImageLibraryAsync(OPCOES);
    if (result.canceled || !result.assets?.[0]) return null;
    return enviar(result.assets[0], folder);
  }

  /** Abre a câmera. */
  async function takeAndUpload(folder = 'uploads'): Promise<string | null> {
    // Na web não há o que pedir: a permissão do expo-image-picker sempre volta
    // 'granted' e o launchCameraAsync só marca capture="camera" num
    // <input type="file">. No navegador do celular isso abre a câmera; no
    // desktop, onde não há câmera para abrir, cai no seletor de arquivo
    // comum — a pessoa ainda consegue mandar a foto, só não tira na hora.
    if (Platform.OS !== 'web') {
      const { status } = await ImagePicker.requestCameraPermissionsAsync();
      if (status !== 'granted') {
        showAlert(
          'Permissão necessária',
          'Precisamos de acesso à câmera para tirar a foto. Você pode liberar nos ajustes do aparelho.',
        );
        return null;
      }
    }

    const result = await ImagePicker.launchCameraAsync(OPCOES);
    if (result.canceled || !result.assets?.[0]) return null;
    return enviar(result.assets[0], folder);
  }

  return { pickAndUpload, takeAndUpload, uploading };
}
