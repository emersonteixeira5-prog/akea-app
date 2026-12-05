import { t } from '@/i18n';
import type { StorageBucket } from '@/services/supabase';

/**
 * Teto de tamanho por bucket, em MB.
 *
 * POR QUE ESTES NÚMEROS
 *
 * O plano Free do Supabase dá 1 GB de Storage e 5 GB de saída por mês, e
 * o vídeo divide essa cota com as imagens. Com ~20 marcas no beta, um
 * vídeo de 25 MB, um logo de 1 MB e uma dúzia de produtos a 2 MB cada dá
 * algo como 600 MB no pior caso — cabe, com folga para crescer.
 *
 * O limite de antes era 100 MB para vídeo e 10 MB para qualquer imagem.
 * Folgado demais: três marcas enchendo o vídeo já comeriam 30% da cota, e
 * foto de produto a 10 MB não melhora nada na tela (a vitrine mostra
 * miniatura) e só torna a lista lenta em rede ruim.
 *
 * 25 MB cobrem o que a tela recomenda — até 60 segundos em 720p ou 1080p
 * com H.264. Acima disso o problema não é o limite, é a exportação: vale
 * recomprimir em vez de subir o arquivo da câmera cru.
 *
 * Os valores precisam acompanhar o `file_size_limit` dos buckets
 * (migração 0011). Aqui é só para dar aviso imediato e mensagem legível;
 * a trava que vale é a do servidor, porque o app pode estar desatualizado
 * e o PostgREST aceita upload de qualquer cliente com a anon key.
 */
export const TETO_MB: Record<StorageBucket, number> = {
  Videos: 25,
  // Aparecem pequenos na tela (56 px no perfil, 64 px na lista de marcas),
  // então 1 MB já é mais resolução do que qualquer aparelho mostra.
  Logos: 1,
  avatars: 1,
  // Essas duas ocupam a largura da tela, daí o dobro.
  'product-photos': 2,
  'result-photos': 2,
};

/**
 * Confere o tamanho e devolve a mensagem de erro, ou null se estiver bom.
 *
 * Recebe o tamanho em bytes podendo ser indefinido: na web o
 * `asset.fileSize` do expo-image-picker às vezes não vem, e nesse caso
 * não há o que barrar aqui — quem chama confere de novo depois de ler os
 * bytes, onde o tamanho é certo. Os dois lugares usam esta função para o
 * número do aviso ser o mesmo nos dois.
 */
export function erroDeTamanho(bucket: StorageBucket, bytes: number | undefined): string | null {
  if (!bytes) return null;

  const tetoMb = TETO_MB[bucket];
  if (bytes <= tetoMb * 1024 * 1024) return null;

  const mb = bytes / 1048576;
  return t(bucket === 'Videos' ? 'videoTooLargeMsg' : 'imageTooLargeMsg', {
    // Abaixo de 10 MB a casa decimal importa (1,4 MB contra 1 MB); acima
    // dela só faz o aviso ficar comprido.
    atual: mb < 10 ? mb.toFixed(1) : mb.toFixed(0),
    teto: String(tetoMb),
  });
}
