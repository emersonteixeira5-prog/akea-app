import { View, Text, StyleSheet, Platform } from 'react-native';
import { ambiente, rotuloDoAmbiente } from '@/services/ambiente';

/**
 * Faixa no topo quando o app NÃO está falando com o projeto de produção.
 *
 * Em produção não renderiza nada — nem a View, para não deslocar um
 * pixel do que já existe.
 *
 * Sem `position: absolute` de propósito: a faixa EMPURRA o conteúdo para
 * baixo em vez de cobrir. Uma faixa flutuante some atrás de modal e de
 * tela cheia, que é exatamente quando se escreve no banco sem querer.
 */
export function AvisoAmbiente() {
  if (!rotuloDoAmbiente) return null;

  return (
    <View
      style={[styles.faixa, ambiente === 'desconhecido' && styles.faixaAlerta]}
      // Leitor de tela anuncia junto, não depois.
      accessibilityRole="alert"
      accessibilityLabel={rotuloDoAmbiente}
    >
      <Text style={styles.texto} numberOfLines={1}>
        {rotuloDoAmbiente}
      </Text>
    </View>
  );
}

const styles = StyleSheet.create({
  faixa: {
    // Cobre a barra de status no nativo; na web não há o que cobrir.
    paddingTop: Platform.OS === 'web' ? 6 : 34,
    paddingBottom: 6,
    paddingHorizontal: 12,
    backgroundColor: '#B45309', // âmbar escuro: não é cor de nenhuma tela do app
    alignItems: 'center',
  },
  faixaAlerta: {
    backgroundColor: '#991B1B', // vermelho: nem sei contra o que estou falando
  },
  texto: {
    color: '#FFFFFF',
    fontSize: 11,
    fontWeight: '700',
    letterSpacing: 0.5,
  },
});
