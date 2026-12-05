import { useState } from 'react';
import { Platform } from 'react-native';
import * as ImagePicker from 'expo-image-picker';
import { supabase, type ImageBucket } from '@/services/supabase';
import { showAlert } from '@/utils/alert';
import { lerBytes, MINIMO_PLAUSIVEL_BYTES } from '@/utils/lerArquivo';
import { erroDeTamanho } from '@/constants/midia';
import { t } from '@/i18n';

/**
 * Mesmas opções para câmera e galeria: a pessoa enquadra a foto nas duas.
 *
 * `mediaTypes` vai como lista, e não como `MediaTypeOptions.Images`: a forma
 * antiga está depreciada no expo-image-picker 57 e avisa no console a cada
 * abertura da câmera. Some numa versão futura.
 */
const OPCOES: ImagePicker.ImagePickerOptions = {
  mediaTypes: ['images'],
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
    // Primeira passada, pelo metadado do picker: barra antes de ler o
    // arquivo do disco, que em foto grande leva um tempo visível.
    const erroDoMetadado = erroDeTamanho(bucket, asset.fileSize);
    if (erroDoMetadado) {
      showAlert(t('imageTooLargeTitle'), erroDoMetadado);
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

      const bytes = await lerBytes(asset.uri);

      // Tamanho implausível é leitura que falhou sem avisar — ver o comentário
      // do "File not found" em utils/lerArquivo.ts. Publicar isso deixaria uma
      // imagem quebrada no perfil, com o app dizendo que deu certo.
      if (bytes.byteLength < MINIMO_PLAUSIVEL_BYTES) {
        showAlert('Falha no upload', 'Não foi possível ler o arquivo escolhido. Tente novamente.');
        return null;
      }

      // Segunda passada, e é esta que vale: `asset.fileSize` não vem sempre
      // (na web o expo-image-picker costuma deixar indefinido), e aí a
      // checagem de cima não barrou nada. Aqui o tamanho é o dos bytes que
      // estão prestes a subir, então não tem como escapar.
      const erroReal = erroDeTamanho(bucket, bytes.byteLength);
      if (erroReal) {
        showAlert(t('imageTooLargeTitle'), erroReal);
        return null;
      }

      // Mandar BYTES, e não um Blob, é o que faz o `contentType` valer.
      // Com um Blob o supabase-js monta um FormData e manda multipart, e aí
      // quem decide o tipo é o Blob, não a opção — um blob sem tipo vira
      // `text/plain`, que foi como a primeira logo (02/12, 21:56) ficou
      // gravada no Storage, sendo um JPEG. Com bytes o cabeçalho é nosso.
      const tipo = asset.mimeType || 'image/jpeg';
      const path = `${userId}/${folder}/${Date.now()}.${extensaoDe(asset)}`;

      const { error: uploadError } = await supabase.storage
        .from(bucket)
        .upload(path, bytes, {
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
