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
 * 40 MB desde a 0018, e 40 por dois motivos. O plano Free tem um teto
 * GLOBAL de 50 MB por arquivo, acima do de cada bucket — 100 MB não é
 * possível sem plano Pro, e pôr 50 não deixaria margem: um arquivo de
 * 50,2 MB passaria por esta conferência e levaria 413 do servidor, sem
 * explicação na tela. Com 40, quem estourar lê a mensagem daqui.
 *
 * E 40 MB cobrem ~90 segundos em 1080p com H.264 numa taxa sensata, que
 * é mais do que a tela pede. Acima disso o problema não é o limite, é a
 * exportação: vale recomprimir em vez de subir o arquivo da câmera cru.
 *
 * O que pesa mais não é o espaço, é a saída: 5 GB/mês dão ~125 exibições
 * de um vídeo de 40 MB, contra ~200 de um de 25 MB.
 *
 * Os valores precisam acompanhar o `file_size_limit` dos buckets
 * (migração 0011). Aqui é só para dar aviso imediato e mensagem legível;
 * a trava que vale é a do servidor, porque o app pode estar desatualizado
 * e o PostgREST aceita upload de qualquer cliente com a anon key.
 */
export const TETO_MB: Record<StorageBucket, number> = {
  Videos: 40,
  // 2 MB em tudo que é imagem, e não menos, por um motivo medido: o
  // expo-image-picker comprime com quality 0.8 mas NÃO redimensiona, então a
  // saída dele depende da câmera do aparelho, não de nós. Os logos que já
  // subiram pelo app têm 929.375, 1.003.806 e 1.048.596 bytes — o último
  // passa de 1 MB por 20 bytes. Um teto de 1 MB cairia no meio dessa
  // distribuição e recusaria upload de forma que, para quem está do outro
  // lado, não tem explicação: a mesma foto passa num celular e falha noutro.
  //
  // 2 MB é o dobro do que se mediu, com folga para câmera melhor. Custa
  // pouco: 20 marcas com logo e uma dúzia de produtos cada, nos 2 MB
  // cheios, dariam 520 MB — e na prática a média observada é ~1 MB, metade
  // disso. O que de fato pesa é vídeo, 25 MB por marca.
  //
  // O conserto de verdade é redimensionar antes de subir (expo-image-
  // manipulator, ~1440 px no lado maior), e aí o arquivo fica em ~300 KB
  // sem perda visível. É pacote nativo, então entra no próximo build, não
  // por OTA. Até lá, o teto é este.
  Logos: 2,
  avatars: 2,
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
