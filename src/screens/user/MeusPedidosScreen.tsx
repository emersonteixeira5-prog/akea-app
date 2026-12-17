import { useEffect, useState } from 'react';
import { View, Text, StyleSheet, Pressable, ScrollView, ActivityIndicator } from 'react-native';
import { Feather } from '@expo/vector-icons';
import { colors, radius } from '@/constants/theme';
import { supabase } from '@/services/supabase';
import { faixaDaPagina, juntarSemDuplicar, podeTerMais } from '@/services/paginacao';
import { useLanguage } from '@/i18n';
import type { TranslationKey } from '@/i18n';
import type { NativeStackScreenProps } from '@react-navigation/native-stack';
import type { UserRootStackParamList } from '@/navigation/UserRootStack';

type Props = NativeStackScreenProps<UserRootStackParamList, 'MeusPedidos'>;

type OrderRow = {
  id: string;
  total_cents: number;
  delivery_method: 'pickup' | 'shipping';
  status: 'pending_payment' | 'paid' | 'ready' | 'completed' | 'cancelled';
  created_at: string;
  brands: {
    name: string;
    payment_method: string | null;
    payment_key: string | null;
    payment_holder: string | null;
  } | null;
};

const STATUS_LABEL_KEYS: Record<OrderRow['status'], TranslationKey> = {
  pending_payment: 'statusPendingPayment',
  paid: 'statusPaid',
  ready: 'statusReady',
  completed: 'statusCompleted',
  cancelled: 'statusCancelled',
};

function formatReais(cents: number) {
  return `R$ ${(cents / 100).toFixed(2)}`;
}

export function MeusPedidosScreen({ navigation }: Props) {
  const { t } = useLanguage();
  const [orders, setOrders] = useState<OrderRow[]>([]);
  const [loading, setLoading] = useState(true);
  const [carregandoMais, setCarregandoMais] = useState(false);
  const [pagina, setPagina] = useState(0);
  const [temMais, setTemMais] = useState(false);

  useEffect(() => {
    loadOrders(0);
  }, []);

  async function loadOrders(alvo: number) {
    const primeira = alvo === 0;
    if (primeira) setLoading(true);
    else setCarregandoMais(true);

    const { data: userData } = await supabase.auth.getUser();
    // setLoading(false) antes de sair: sem isto, uma falha de rede no
    // getUser deixava a tela girando para sempre, sem erro e sem lista.
    if (!userData.user) {
      setLoading(false);
      setCarregandoMais(false);
      return;
    }

    const [de, ate] = faixaDaPagina(alvo);
    const { data } = await supabase
      .from('orders')
      .select('id, total_cents, delivery_method, status, created_at, brands(name, payment_method, payment_key, payment_holder)')
      .eq('user_id', userData.user.id)
      // Dois campos, nao um: `created_at` sozinho empata, e com empate a
      // ordem muda entre consultas — a mesma linha cairia em duas paginas
      // e outra em nenhuma. O `id` desempata e torna a ordem total.
      .order('created_at', { ascending: false })
      .order('id', { ascending: false })
      .range(de, ate);

    const recebidos = (data ?? []) as unknown as OrderRow[];
    setOrders((prev) => (primeira ? recebidos : juntarSemDuplicar(prev, recebidos)));
    setTemMais(podeTerMais(recebidos.length));
    setPagina(alvo);
    setLoading(false);
    setCarregandoMais(false);
  }

  return (
    <View style={styles.screen}>
      <View style={styles.header}>
        <Pressable onPress={() => navigation.goBack()}>
          <Feather name="arrow-left" size={20} color={colors.secondary} />
        </Pressable>
        <Text style={styles.headerTitle}>{t('myOrders')}</Text>
        <View style={{ width: 20 }} />
      </View>

      <ScrollView style={styles.scroll} contentContainerStyle={{ padding: 20 }}>
        {loading ? (
          <ActivityIndicator color={colors.secondary} style={{ marginTop: 16 }} />
        ) : orders.length === 0 ? (
          <Text style={styles.emptyText}>{t('noOrders')}</Text>
        ) : (
          orders.map((order) => (
            <View key={order.id} style={styles.card}>
              <View style={styles.cardTop}>
                <Text style={styles.brandName}>{order.brands?.name ?? t('brandFallback')}</Text>
                <View style={[styles.statusBadge, order.status === 'completed' && styles.statusBadgeDone]}>
                  <Text style={[styles.statusText, order.status === 'completed' && styles.statusTextDone]}>
                    {t(STATUS_LABEL_KEYS[order.status])}
                  </Text>
                </View>
              </View>
              <Text style={styles.date}>{new Date(order.created_at).toLocaleDateString('pt-BR')}</Text>
              <View style={styles.cardBottom}>
                <View style={styles.deliveryRow}>
                  <Feather name={order.delivery_method === 'pickup' ? 'map-pin' : 'truck'} size={12} color={colors.textMuted} />
                  <Text style={styles.deliveryText}>{order.delivery_method === 'pickup' ? t('deliveryPickupLabel') : t('deliveryHomeLabel')}</Text>
                </View>
                <Text style={styles.total}>{formatReais(order.total_cents)}</Text>
              </View>
              {/* Só enquanto o pagamento não entrou. Depois de pago, estes
                  dados viram ruído — e repetir a chave num pedido já quitado
                  é convite para a pessoa pagar duas vezes. */}
              {order.status === 'pending_payment' && (
                <View style={styles.pagarBox}>
                  <Text style={styles.pagarTitulo}>{t('payPendingLabel')}</Text>
                  {order.brands?.payment_key ? (
                    <>
                      {!!order.brands.payment_method && (
                        <Text style={styles.pagarMetodo}>{order.brands.payment_method}</Text>
                      )}
                      <Text selectable style={styles.pagarChave}>{order.brands.payment_key}</Text>
                      {!!order.brands.payment_holder && (
                        <Text style={styles.pagarDono}>
                          {t('payHolderLabel')}: {order.brands.payment_holder}
                        </Text>
                      )}
                      <Text style={styles.pagarDica}>{t('payCopyHint')}</Text>
                    </>
                  ) : (
                    <Text style={styles.pagarDica}>
                      {t('payNoDataBody', { marca: order.brands?.name ?? t('brandFallback') })}
                    </Text>
                  )}
                </View>
              )}

              {order.status !== 'cancelled' && (
                <Pressable
                  style={styles.trackButton}
                  onPress={() => navigation.navigate('AcompanharProducao', { orderId: order.id })}
                >
                  <Feather name="activity" size={13} color={colors.secondary} />
                  <Text style={styles.trackButtonText}>{t('trackProduction')}</Text>
                </Pressable>
              )}
            </View>
          ))
        )}

        {/* So aparece quando a ultima pagina veio cheia. Pagina incompleta
            e garantia de fim, e ai o botao sumiria sozinho. */}
        {!loading && temMais && (
          <Pressable
            style={styles.loadMore}
            onPress={() => loadOrders(pagina + 1)}
            disabled={carregandoMais}
          >
            {carregandoMais ? (
              <ActivityIndicator color={colors.secondary} />
            ) : (
              <Text style={styles.loadMoreText}>{t('loadMore')}</Text>
            )}
          </Pressable>
        )}
      </ScrollView>
    </View>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: colors.primary },
  header: {
    backgroundColor: colors.white,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    paddingHorizontal: 16,
    paddingVertical: 14,
  },
  headerTitle: { fontSize: 14, fontWeight: '600', color: colors.secondary },
  scroll: { flex: 1 },
  loadMore: { marginTop: 8, paddingVertical: 12, alignItems: 'center', borderRadius: radius.pill, backgroundColor: colors.white },
  loadMoreText: { fontSize: 13, color: colors.secondary, fontWeight: '500' },
  emptyText: { fontSize: 12, color: colors.secondary, opacity: 0.6, textAlign: 'center', marginTop: 20 },
  card: { backgroundColor: colors.white, borderRadius: radius.lg, padding: 14, marginBottom: 12 },
  cardTop: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', marginBottom: 4 },
  brandName: { fontSize: 13, fontWeight: '500', color: colors.secondary },
  statusBadge: { backgroundColor: colors.surfaceMuted, borderRadius: 8, paddingHorizontal: 8, paddingVertical: 3 },
  statusBadgeDone: { backgroundColor: colors.successBg },
  statusText: { fontSize: 10, fontWeight: '600', color: colors.textMuted },
  statusTextDone: { color: colors.success },
  date: { fontSize: 10, color: colors.textMuted, marginBottom: 10 },
  cardBottom: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', paddingTop: 8, borderTopWidth: 0.5, borderTopColor: colors.surfaceMuted },
  deliveryRow: { flexDirection: 'row', alignItems: 'center', gap: 6 },
  deliveryText: { fontSize: 11, color: colors.textMuted },
  total: { fontSize: 14, fontWeight: '700', color: colors.secondary },
  pagarBox: {
    backgroundColor: colors.surfaceMuted, borderRadius: radius.md, padding: 12, marginTop: 10,
    borderLeftWidth: 3, borderLeftColor: colors.danger,
  },
  pagarTitulo: { fontSize: 11, fontWeight: '700', color: colors.danger, textTransform: 'uppercase', letterSpacing: 0.4 },
  pagarMetodo: { fontSize: 10, color: colors.textLabel, marginTop: 6, textTransform: 'uppercase', letterSpacing: 0.4 },
  pagarChave: { fontSize: 14, fontWeight: '600', color: colors.secondary, marginTop: 2 },
  pagarDono: { fontSize: 11, color: colors.secondary, marginTop: 4 },
  pagarDica: { fontSize: 10, color: colors.textMuted, marginTop: 6, lineHeight: 14 },
  trackButton: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 6,
    marginTop: 10,
    paddingTop: 10,
    borderTopWidth: 0.5,
    borderTopColor: colors.surfaceMuted,
  },
  trackButtonText: { fontSize: 12, fontWeight: '500', color: colors.secondary },
});