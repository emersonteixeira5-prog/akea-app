import { useState } from 'react';
import * as ImagePicker from 'expo-image-picker';
import {  } from 'react-native';
import { supabase, type ImageBucket } from '@/services/supabase';
import { showAlert } from '@/utils/alert';

/**
 * Abre a galeria, faz upload para o bucket indicado do Supabase Storage
 * e retorna a URL pública do arquivo.
 *
 * A lista de buckets vive em services/supabase.ts, junto do cliente, porque
 * o upload de vídeo também precisa dela. `ImageBucket` exclui `Videos`.
 */
export function useImageUpload(bucket: ImageBucket) {
  const [uploading, setUploading] = useState(false);

  async function pickAndUpload(folder = 'uploads'): Promise<string | null> {
    const { status } = await ImagePicker.requestMediaLibraryPermissionsAsync();
    if (status !== 'granted') {
      showAlert('Permissão necessária', 'Precisamos de acesso à galeria para selecionar fotos.');
      return null;
    }

    const result = await ImagePicker.launchImageLibraryAsync({
      mediaTypes: ImagePicker.MediaTypeOptions.Images,
      allowsEditing: true,
      quality: 0.8,
    });

    if (result.canceled || result.assets.length === 0) return null;

    const asset = result.assets[0];

    // Mesmo motivo do vídeo: o bucket de imagem recusa acima de 10 MB.
    const TETO_BYTES = 10 * 1024 * 1024;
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
      const blob = await response.blob();

      // blob vazio acontece quando o fetch de file:// falha no Android: sem
      // esta checagem o upload "dá certo" e grava um arquivo de 0 byte, que
      // depois aparece como imagem quebrada no app do usuário.
      if (!blob.size) {
        showAlert('Falha no upload', 'Não foi possível ler o arquivo escolhido. Tente novamente.');
        return null;
      }

      const ext = (asset.uri.split('.').pop() ?? 'jpg').toLowerCase();
      const path = `${userId}/${folder}/${Date.now()}.${ext}`;

      const { error: uploadError } = await supabase.storage
        .from(bucket)
        .upload(path, blob, {
          contentType: asset.mimeType ?? 'image/jpeg',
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

  return { pickAndUpload, uploading };
}
