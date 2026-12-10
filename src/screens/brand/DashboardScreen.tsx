import { useEffect, useState } from 'react';
import { View, Text, StyleSheet, Pressable, ScrollView, ActivityIndicator } from 'react-native';
import { Feather } from '@expo/vector-icons';
import { colors, radius } from '@/constants/theme';
import { useLanguage, type TranslationKey } from '@/i18n';
import { supabase, type Brand } from '@/services/supabase';
import { buscarMarcaAtual } from '@/services/marcaAtual';
import { useVendasPendentes } from '@/hooks/useVendasPendentes';
import type { BottomTabScreenProps } from '@react-navigation/bottom-tabs';
import type { BrandTabsParamList } from '@/navigation/BrandTabs';

type Props = BottomTabScreenProps<BrandTabsParamList, 'DashboardTab'>;

const COMMISSION_RATE = 0.1;

type ActivityItem = {
  id: string;
  label: string;
  subtitle: string;
  amountCents?: number;
  createdAt: string;
};

function formatReais(cents: number) {
  return `R$ ${(cents / 100).toFixed(2)}`;
}

function timeAgo(dateString: string, t: (key: TranslationKey, params?: Record<string, string | number>) => string) {
  const diffMs = Date.now() - new Date(dateString).getTime();
  const hours = Math.floor(diffMs / 3_600_000);
  if (hours < 1) return t('justNow');
  if (hours < 24) return t('hoursAgo', { count: hours });
  const days = Math.floor(hours / 24);
  return t('daysAgo', { count: days });
}

export function DashboardScreen({ navigation }: Props) {
  const { quantidade: pedidosAguardando } = useVendasPendentes();
  const { t } = useLanguage();
  const [brand, setBrand] = useState<Brand | null>(null);
  const [salesCents, setSalesCents] = useState(0);
  const [activeProducts, setActiveProducts] = useState(0);
  const [followers, setFollowers] = useState(0);
  const [activity, setActivity] = useState<ActivityItem[]>([]);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    const unsubscribe = navigation.addListener('focus', loadData);
    return unsubscribe;
  }, [navigation]);

  async function loadData() {
    setLoading(true);
    const { data: userData } = await supabase.auth.getUser();
    if (!userData.user) return;

    const { marca } = await buscarMarcaAtual();
    if (!marca) {
      setLoading(false);
      return;
    }
    setBrand(marca);
    const brandId = marca.id;

    const firstDayOfMonth = new Date(new Date().getFullYear(), new Date().getMonth(), 1).toISOString();

    const [ordersRes, productsRes, followersRes, recentOrdersRes] = await Promise.all([
      supabase.from('orders').select('total_cents').eq('brand_id', brandId).gte('created_at', firstDayOfMonth).in('status', ['paid', 'ready', 'completed']),
      supabase.from('products').select('id', { count: 'exact', head: true }).eq('brand_id', brandId).eq('status', 'active'),
      supabase.from('brand_followers').select('id', { count: 'exact', head: true }).eq('brand_id', brandId),
      supabase.from('orders').select('id, total_cents, created_at').eq('brand_id', brandId).order('created_at', { ascending: false }).limit(5),
    ]);

    const monthSales = (ordersRes.data ?? []).reduce((sum, o: any) => sum + o.total_cents, 0);
    setSalesCents(monthSales);
    setActiveProducts(productsRes.count ?? 0);
    setFollowers(followersRes.count ?? 0);

    // Antes isto misturava pedidos e doações e cortava em 5 no fim. Sem as
    // doações, o próprio limit(5) da consulta já dá a lista certa.
    setActivity(
      (recentOrdersRes.data ?? []).map((o: any) => ({
        id: `order-${o.id}`,
        label: t('newOrderLabel'),
        subtitle: timeAgo(o.created_at, t),
        amountCents: o.total_cents,
        createdAt: o.created_at,
      })),
    );

    setLoading(false);
  }

  if (loading) {
    return (
      <View style={styles.loadingScreen}>
        <ActivityIndicator color={colors.secondary} size="large" />
      </View>
    );
  }

  return (
    <View style={styles.screen}>
      <View style={styles.header}>
        <View>
          <Text style={styles.headerSubtitle}>{t('brandModeLabel')}</Text>
          <Text style={styles.headerTitle}>{brand?.name ?? t('yourBrand')}</Text>
        </View>
        {/* Era um sino desenhado, sem toque e sem significado nenhum. Agora
            conta quantos pedidos esperam a marca e leva direto até eles. */}
        <Pressable
          onPress={() => navigation.navigate('PedidosTab')}
          accessibilityLabel={pedidosAguardando > 0 ? t('pendingOrdersAria', { n: pedidosAguardando }) : t('orders')}
          hitSlop={10}
        >
          <Feather name="bell" size={20} color={colors.secondary} />
          {pedidosAguardando > 0 && (
            <View style={styles.bellBadge}>
              <Text style={styles.bellBadgeText}>{pedidosAguardando > 9 ? '9+' : pedidosAguardando}</Text>
            </View>
          )}
        </Pressable>
      </View>

      {pedidosAguardando > 0 && (
        <Pressable style={styles.aviso} onPress={() => navigation.navigate('PedidosTab')}>
          <Feather name="alert-circle" size={15} color={colors.danger} />
          <Text style={styles.avisoTexto}>{t('pendingOrdersBanner', { n: pedidosAguardando })}</Text>
          <Feather name="chevron-right" size={15} color={colors.danger} />
        </Pressable>
      )}

      <ScrollView style={styles.scroll} contentContainerStyle={{ padding: 20 }}>
        <View style={styles.metricsGrid}>
          <View style={styles.metricCard}>
            <Text style={styles.metricLabel}>{t('monthlySales')}</Text>
            <Text style={styles.metricValue}>{formatReais(salesCents)}</Text>
          </View>
          <View style={styles.metricCard}>
            <Text style={styles.metricLabel}>{t('commission')}</Text>
            <Text style={styles.metricValue}>{formatReais(Math.round(salesCents * COMMISSION_RATE))}</Text>
          </View>
          <View style={styles.metricCard}>
            <Text style={styles.metricLabel}>{t('activeProducts')}</Text>
            <Text style={styles.metricValue}>{activeProducts}</Text>
          </View>
          <View style={styles.metricCard}>
            <Text style={styles.metricLabel}>{t('followers')}</Text>
            <Text style={styles.metricValue}>{followers}</Text>
          </View>
        </View>

        <View style={styles.actionsRow}>
          <Pressable style={styles.actionPrimary} onPress={() => navigation.navigate('EstatisticasTab')}>
            <Text style={styles.actionPrimaryText}>{t('viewStatistics')}</Text>
          </Pressable>
          <Pressable style={styles.actionSecondary} onPress={() => navigation.navigate('CatalogoTab')}>
            <Text style={styles.actionSecondaryText}>{t('addProductButton')}</Text>
          </Pressable>
        </View>

        <Text style={styles.sectionTitle}>{t('recentActivity')}</Text>

        {activity.length === 0 ? (
          <Text style={styles.emptyText}>{t('noActivity')}</Text>
        ) : (
          activity.map((item) => (
            <View key={item.id} style={styles.activityCard}>
              <View style={[styles.activityIcon, styles.activityIconOrder]}>
                <Feather name="shopping-bag" size={15} color={colors.secondary} />
              </View>
              <View style={{ flex: 1 }}>
                <Text style={styles.activityLabel}>{item.label}</Text>
                <Text style={styles.activitySubtitle}>{item.subtitle}</Text>
              </View>
              {item.amountCents != null && <Text style={styles.activityAmount}>{formatReais(item.amountCents)}</Text>}
            </View>
          ))
        )}
      </ScrollView>
    </View>
  );
}

const styles = StyleSheet.create({
  bellBadge: {
    position: 'absolute', top: -5, right: -7, minWidth: 16, height: 16, borderRadius: 8,
    backgroundColor: colors.danger, alignItems: 'center', justifyContent: 'center', paddingHorizontal: 3,
  },
  bellBadgeText: { color: colors.white, fontSize: 9, fontWeight: '700' },
  aviso: {
    flexDirection: 'row', alignItems: 'center', gap: 8,
    backgroundColor: colors.white, marginHorizontal: 20, marginTop: 12,
    paddingVertical: 10, paddingHorizontal: 12, borderRadius: radius.md,
    borderLeftWidth: 3, borderLeftColor: colors.danger,
  },
  avisoTexto: { flex: 1, fontSize: 12, color: colors.secondary },
  loadingScreen: { flex: 1, backgroundColor: colors.primary, alignItems: 'center', justifyContent: 'center' },
  screen: { flex: 1, backgroundColor: colors.primary },
  header: {
    backgroundColor: colors.white,
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    paddingHorizontal: 20,
    paddingVertical: 14,
  },
  headerSubtitle: { fontSize: 11, color: colors.textMuted },
  headerTitle: { fontSize: 16, fontWeight: '600', color: colors.secondary },
  scroll: { flex: 1 },
  metricsGrid: { flexDirection: 'row', flexWrap: 'wrap', gap: 12, marginBottom: 18 },
  metricCard: { width: '47%', backgroundColor: colors.white, borderRadius: radius.lg, padding: 14 },
  metricLabel: { fontSize: 10, color: colors.textMuted, marginBottom: 4 },
  metricValue: { fontSize: 18, fontWeight: '700', color: colors.secondary },
  actionsRow: { flexDirection: 'row', gap: 10, marginBottom: 22 },
  actionPrimary: { flex: 1, height: 42, backgroundColor: colors.secondary, borderRadius: radius.md, alignItems: 'center', justifyContent: 'center' },
  actionPrimaryText: { fontSize: 12, fontWeight: '500', color: colors.primary },
  actionSecondary: { flex: 1, height: 42, backgroundColor: colors.white, borderWidth: 1.5, borderColor: colors.secondary, borderRadius: radius.md, alignItems: 'center', justifyContent: 'center' },
  actionSecondaryText: { fontSize: 12, fontWeight: '500', color: colors.secondary },
  sectionTitle: { fontSize: 13, fontWeight: '600', color: colors.secondary, marginBottom: 12 },
  emptyText: { fontSize: 12, color: colors.secondary, opacity: 0.6 },
  activityCard: { flexDirection: 'row', alignItems: 'center', gap: 10, backgroundColor: colors.white, borderRadius: radius.md, padding: 12, marginBottom: 8 },
  activityIcon: { width: 32, height: 32, borderRadius: 16, backgroundColor: colors.surfaceMuted, alignItems: 'center', justifyContent: 'center' },
  activityIconOrder: { backgroundColor: colors.primary },
  activityLabel: { fontSize: 12, fontWeight: '500', color: colors.secondary },
  activitySubtitle: { fontSize: 10, color: colors.textMuted, marginTop: 2 },
  activityAmount: { fontSize: 12, fontWeight: '600', color: colors.secondary },
});