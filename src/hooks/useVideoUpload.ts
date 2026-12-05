import { useState } from 'react';
import * as DocumentPicker from 'expo-document-picker';
import { Platform } from 'react-native';
import { File } from 'expo-file-system';
import { supabase, SUPABASE_URL, type StorageBucket } from '@/services/supabase';
import { showAlert } from '@/utils/alert';
import { MINIMO_PLAUSIVEL_BYTES } from '@/utils/lerArquivo';
import { erroDeTamanho } from '@/constants/midia';
import { t } from '@/i18n';

// Uma constante para os dois usos abaixo. O envio é feito na mão, por
// XMLHttpRequest, para conseguir a barra de progresso — o que significa que
// o nome do bucket aparece duas vezes: na URL montada e no getPublicUrl.
// Separados, bastava alterar um para o arquivo subir num bucket e a URL
// apontar para outro, sem erro nenhum.
const BUCKET_VIDEOS: StorageBucket = 'Videos';

export function useVideoUpload() {
  const [uploading, setUploading] = useState(false);
  const [progress, setProgress] = useState(0);

  async function pickAndUpload(brandId: string): Promise<string | null> {
    const result = await DocumentPicker.getDocumentAsync({
      type: 'video/*',
      copyToCacheDirectory: true,
    });

    if (result.canceled || !result.assets?.[0]) return null;
    const asset = result.assets[0];

    // O bucket recusa acima do teto (migração 0011). Barrar aqui troca um 413
    // no meio do upload — depois de gastar os dados do celular — por um aviso
    // imediato, com o mesmo número que a dica da tela promete.
    const erroDoMetadado = erroDeTamanho(BUCKET_VIDEOS, asset.size);
    if (erroDoMetadado) {
      showAlert(t('videoTooLargeTitle'), erroDoMetadado);
      return null;
    }

    setUploading(true);
    setProgress(0);

    try {
      const { data: sessionData } = await supabase.auth.getSession();
      const token = sessionData.session?.access_token;
      const userId = sessionData.session?.user.id;
      if (!token || !userId) throw new Error('Sessão expirada — faça login novamente.');

      // A extensão sai do nome do arquivo, não fixa em .mp4: um .mov gravado
      // como presentation.mp4 confunde o player no Android e na web, que
      // decidem o decoder pela extensão antes de olhar o Content-Type.
      const nome = asset.name ?? '';
      const ext = nome.includes('.') ? nome.split('.').pop()!.toLowerCase() : 'mp4';
      const extOk = ['mp4', 'mov', 'webm', 'm4v'].includes(ext) ? ext : 'mp4';
      const path = `${userId}/${brandId}/presentation.${extOk}`;
      const uploadUrl = `${SUPABASE_URL}/storage/v1/object/${BUCKET_VIDEOS}/${path}`;
      const contentType =
        asset.mimeType ||
        (extOk === 'mov' ? 'video/quicktime' : extOk === 'webm' ? 'video/webm' : 'video/mp4');
      const cabecalhos = {
        Authorization: `Bearer ${token}`,
        'Content-Type': contentType,
        'x-upsert': 'true',
      };

      if (Platform.OS === 'web') {
        // Na web a uri é um blob: do próprio navegador e o fetch resolve. O
        // XMLHttpRequest fica por causa da barra de progresso, que o fetch
        // não dá.
        const response = await fetch(asset.uri);
        if (!response.ok) throw new Error(`Não foi possível ler o arquivo escolhido (${response.status}).`);
        const blob = await response.blob();
        if (blob.size < MINIMO_PLAUSIVEL_BYTES) throw new Error('Não foi possível ler o arquivo escolhido.');
        // `asset.size` do DocumentPicker pode não vir; aqui o tamanho é certo.
        const erroReal = erroDeTamanho(BUCKET_VIDEOS, blob.size);
        if (erroReal) throw new Error(erroReal);

        await new Promise<void>((resolve, reject) => {
          const xhr = new XMLHttpRequest();
          xhr.open('POST', uploadUrl);
          Object.entries(cabecalhos).forEach(([k, v]) => xhr.setRequestHeader(k, v));
          xhr.upload.onprogress = (e) => {
            if (e.lengthComputable) setProgress(Math.round((e.loaded / e.total) * 100));
          };
          xhr.onload = () => {
            if (xhr.status >= 200 && xhr.status < 300) resolve();
            else reject(new Error(`Upload falhou: ${xhr.status}`));
          };
          xhr.onerror = () => reject(new Error('Erro de rede durante o upload'));
          xhr.send(blob);
        });
      } else {
        // No aparelho, NÃO dá para ler o arquivo por fetch: numa uri file:// o
        // fetch devolveu uma resposta de sucesso com o texto "File not found"
        // no corpo, e eram esses 14 bytes que subiam no lugar do arquivo —
        // foi o que aconteceu com a primeira foto tirada pela câmera. O mesmo
        // valeria aqui, com o agravante de o player só dizer depois "não foi
        // possível carregar o vídeo".
        //
        // O upload do expo-file-system ainda resolve um segundo problema: ele
        // envia direto do disco, sem carregar o arquivo inteiro na memória.
        // Um vídeo de 100 MB virando blob derrubaria o app em aparelho
        // modesto. E ele dá o progresso, que era o motivo do XHR.
        const arquivo = new File(asset.uri);
        if (!arquivo.exists) throw new Error('O arquivo escolhido não foi encontrado no aparelho.');
        if (arquivo.size < MINIMO_PLAUSIVEL_BYTES) throw new Error('Não foi possível ler o arquivo escolhido.');
        const erroReal = erroDeTamanho(BUCKET_VIDEOS, arquivo.size);
        if (erroReal) throw new Error(erroReal);

        const resultado = await arquivo.upload(uploadUrl, {
          httpMethod: 'POST',
          headers: cabecalhos,
          mimeType: contentType,
          onProgress: ({ bytesSent, totalBytes }) => {
            if (totalBytes > 0) setProgress(Math.round((bytesSent / totalBytes) * 100));
          },
        });

        if (resultado.status < 200 || resultado.status >= 300) {
          throw new Error(`Upload falhou: ${resultado.status}`);
        }
      }

      const { data } = supabase.storage.from(BUCKET_VIDEOS).getPublicUrl(path);
      // O caminho é sempre o mesmo e o upsert sobrescreve, então a URL pública
      // não muda de um vídeo para o outro — e o CDN continua entregando o
      // antigo. O sufixo de versão força o download do arquivo novo.
      return `${data.publicUrl}?v=${Date.now()}`;
    } catch (err: unknown) {
      const msg = err instanceof Error ? err.message : 'Erro desconhecido';
      showAlert('Erro no upload', msg);
      return null;
    } finally {
      setUploading(false);
      setProgress(0);
    }
  }

  return { uploading, progress, pickAndUpload };
}
