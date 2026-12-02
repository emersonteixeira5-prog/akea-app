import { Modal, View, Text, Pressable, StyleSheet } from 'react-native';
import { Feather } from '@expo/vector-icons';
import { colors, radius } from '@/constants/theme';
import { useLanguage } from '@/i18n';

export type OrigemDaFoto = 'camera' | 'galeria';

type Props = {
  visivel: boolean;
  onEscolher: (origem: OrigemDaFoto) => void;
  onFechar: () => void;
};

/**
 * Menu de "de onde vem a foto": tirar agora na câmera, ou escolher da galeria.
 *
 * É um modal e não um showAlert de três botões DE PROPÓSITO. Na web o
 * showAlert cai no window.confirm, que só tem dois botões — a opção do meio
 * desaparece, e seria justamente a câmera (está escrito em utils/alert.ts).
 */
export function EscolherFotoModal({ visivel, onEscolher, onFechar }: Props) {
  const { t } = useLanguage();

  function escolher(origem: OrigemDaFoto) {
    // Fecha o modal primeiro e só chama o seletor no quadro seguinte. No iOS
    // o sistema recusa apresentar a câmera ou a galeria enquanto este modal
    // ainda está na tela, e o toque simplesmente não faz nada — sem erro,
    // sem aviso, o que é difícil de diagnosticar depois.
    onFechar();
    setTimeout(() => onEscolher(origem), 150);
  }

  return (
    <Modal visible={visivel} transparent animationType="fade" onRequestClose={onFechar}>
      {/* Toque fora da folha fecha, como num action sheet nativo. */}
      <Pressable style={styles.backdrop} onPress={onFechar}>
        {/* Este Pressable não navega: existe para o toque na folha não
            atravessar até o fundo e fechar o menu sem querer. */}
        <Pressable style={styles.sheet} onPress={() => {}}>
          <Text style={styles.title}>{t('photoSourceTitle')}</Text>

          <Pressable style={styles.option} onPress={() => escolher('camera')}>
            <Feather name="camera" size={18} color={colors.secondary} />
            <Text style={styles.optionText}>{t('takePhoto')}</Text>
          </Pressable>

          <View style={styles.divider} />

          <Pressable style={styles.option} onPress={() => escolher('galeria')}>
            <Feather name="image" size={18} color={colors.secondary} />
            <Text style={styles.optionText}>{t('chooseFromGallery')}</Text>
          </Pressable>

          <Pressable style={styles.cancel} onPress={onFechar}>
            <Text style={styles.cancelText}>{t('cancel')}</Text>
          </Pressable>
        </Pressable>
      </Pressable>
    </Modal>
  );
}

const styles = StyleSheet.create({
  backdrop: {
    flex: 1,
    backgroundColor: 'rgba(45, 43, 143, 0.35)',
    justifyContent: 'flex-end',
    padding: 16,
  },
  sheet: {
    backgroundColor: colors.white,
    borderRadius: radius.xl,
    paddingVertical: 8,
    paddingHorizontal: 4,
  },
  title: {
    fontSize: 12,
    fontWeight: '600',
    color: colors.textMuted,
    textAlign: 'center',
    paddingVertical: 10,
  },
  option: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 12,
    height: 52,
    paddingHorizontal: 18,
  },
  optionText: { fontSize: 15, color: colors.secondary, fontWeight: '500' },
  divider: { height: 0.5, backgroundColor: colors.borderLight, marginHorizontal: 18 },
  cancel: {
    height: 48,
    alignItems: 'center',
    justifyContent: 'center',
    marginTop: 6,
    borderTopWidth: 0.5,
    borderTopColor: colors.borderLight,
  },
  cancelText: { fontSize: 14, color: colors.secondary, opacity: 0.6 },
});
