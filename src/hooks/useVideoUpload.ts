import { useState } from 'react';
import * as DocumentPicker from 'expo-document-picker';
import {  } from 'react-native';
import { supabase, SUPABASE_URL, type StorageBucket } from '@/services/supabase';
import { showAlert } from '@/utils/alert';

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

    // O bucket recusa acima de 100 MB (0008_storage_politicas.sql). Barrar aqui
    // troca um 413 no meio do upload — depois de gastar os dados do celular —
    // por um aviso imediato, com o mesmo número que a dica da tela promete.
    const TETO_BYTES = 100 * 1024 * 1024;
    if (asset.size && asset.size > TETO_BYTES) {
      showAlert(
        'Vídeo muito grande',
        `Este vídeo tem ${(asset.size / 1048576).toFixed(0)} MB. O limite é 100 MB — tente um vídeo mais curto.`,
      );
      return null;
    }

    setUploading(true);
    setProgress(0);

    try {
      const { data: sessionData } = await supabase.auth.getSession();
      const token = sessionData.session?.access_token;
      const userId = sessionData.session?.user.id;
      if (!token || !userId) throw new Error('Sessão expirada — faça login novamente.');

      const response = await fetch(asset.uri);
      const blob = await response.blob();

      // Mesmo motivo do upload de imagem: blob de 0 byte sobe sem erro e
      // depois o player só mostra "não foi possível carregar o vídeo".
      if (!blob.size) throw new Error('Não foi possível ler o arquivo escolhido.');

      // A extensão sai do nome do arquivo, não fixa em .mp4: um .mov gravado
      // como presentation.mp4 confunde o player no Android e na web, que
      // decidem o decoder pela extensão antes de olhar o Content-Type.
      const nome = asset.name ?? '';
      const ext = nome.includes('.') ? nome.split('.').pop()!.toLowerCase() : 'mp4';
      const extOk = ['mp4', 'mov', 'webm', 'm4v'].includes(ext) ? ext : 'mp4';
      const path = `${userId}/${brandId}/presentation.${extOk}`;
      const uploadUrl = `${SUPABASE_URL}/storage/v1/object/${BUCKET_VIDEOS}/${path}`;

      await new Promise<void>((resolve, reject) => {
        const xhr = new XMLHttpRequest();
        xhr.open('POST', uploadUrl);
        xhr.setRequestHeader('Authorization', `Bearer ${token}`);
        xhr.setRequestHeader('Content-Type', asset.mimeType || (extOk === 'mov' ? 'video/quicktime' : extOk === 'webm' ? 'video/webm' : 'video/mp4'));
        xhr.setRequestHeader('x-upsert', 'true');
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
