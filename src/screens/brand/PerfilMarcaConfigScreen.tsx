import { useEffect, useState } from 'react';
import { View, Text, StyleSheet, Pressable, ScrollView, Image, ActivityIndicator, TextInput } from 'react-native';
import { Feather } from '@expo/vector-icons';
import { VideoView, useVideoPlayer } from 'expo-video';
import { useEvent } from 'expo';
import { colors, radius } from '@/constants/theme';
import { supabase, type Brand } from '@/services/supabase';
import { useImageUpload } from '@/hooks/useImageUpload';
import { useVideoUpload } from '@/hooks/useVideoUpload';
import { EscolherFotoModal, type OrigemDaFoto } from '@/components/EscolherFotoModal';
import { buscarMarcaAtual } from '@/services/marcaAtual';
import { CATEGORY_OPTIONS, CATEGORY_LABEL_KEYS } from '@/constants/categories';
import { useLanguage, type TranslationKey } from '@/i18n';
import type { BottomTabScreenProps } from '@react-navigation/bottom-tabs';
import type { BrandTabsParamList } from '@/navigation/BrandTabs';
import { showAlert } from '@/utils/alert';
import { apagarMidiaPelaUrl } from '@/services/midia';
import type { BrandRootNavigation } from '@/navigation/BrandRootStack';

type Props = BottomTabScreenProps<BrandTabsParamList, 'PerfilTab'>;

const MENU_ITEMS: { icon: keyof typeof Feather.glyphMap; labelKey: TranslationKey; rota: 'Termos' | 'Ajuda' }[] = [
  { icon: 'file-text', labelKey: 'termsPrivacy', rota: 'Termos' },
  { icon: 'help-circle', labelKey: 'helpSupport', rota: 'Ajuda' },
];

export function PerfilMarcaConfigScreen({ navigation }: Props) {
  const { t } = useLanguage();
  const [brand, setBrand] = useState<Brand | null>(null);
  const [email, setEmail] = useState('');
  const [instagram, setInstagram] = useState('');
  const [websiteUrl, setWebsiteUrl] = useState('');
  const [bio, setBio] = useState('');
  const [pickupAddress, setPickupAddress] = useState('');
  const [categories, setCategories] = useState<string[]>([]);
  const [paymentMethod, setPaymentMethod] = useState('');
  const [paymentKey, setPaymentKey] = useState('');
  const [paymentHolder, setPaymentHolder] = useState('');
  const [documento, setDocumento] = useState('');
  const [savingInfo, setSavingInfo] = useState(false);
  const [savingDoc, setSavingDoc] = useState(false);
  const [menuFoto, setMenuFoto] = useState(false);
  const { pickAndUpload: pickLogo, takeAndUpload: tirarLogo, uploading: uploadingLogo } = useImageUpload('Logos');
  const { pickAndUpload: pickVideo, uploading: uploadingVideo, progress } = useVideoUpload();
  const player = useVideoPlayer(brand?.video_url ?? null, (p) => {
    p.loop = false;
  });
  const playerStatus = useEvent(player, 'statusChange', { status: player.status });
  const videoFailed = playerStatus?.status === 'error';

  useEffect(() => {
    const unsubscribe = navigation.addListener('focus', loadData);
    return unsubscribe;
  }, [navigation]);

  useEffect(() => {
    if (!brand?.video_url) return;
    // replaceAsync rejeita quando o formato não é suportado ou a URL não
    // carrega. Sem o catch a rejeição vira "Uncaught (in promise)" no console
    // e, no nativo, pode derrubar a tela.
    player.replaceAsync(brand.video_url).catch((err) => {
      console.warn('Falha ao carregar o vídeo da marca:', err);
    });
  }, [brand?.video_url, player]);

  async function loadData() {
    const { data: userData } = await supabase.auth.getUser();
    if (!userData.user) return;
    setEmail(userData.user.email ?? '');

    // Pelo helper: com várias marcas no mesmo dono, a consulta antiga devolvia
    // erro e deixava `brand` null — e os botões de logo e de vídeo, que ambos
    // começam com `if (!brand) return`, não faziam nada, em silêncio.
    const { marca, erro } = await buscarMarcaAtual();

    if (erro) {
      showAlert(t('error'), erro);
      return;
    }
    if (marca) {
      const b = marca;
      setBrand(b);
      setInstagram(b.instagram ?? '');
      setWebsiteUrl(b.website_url ?? '');
      setBio(b.bio ?? '');
      setPickupAddress(b.pickup_address ?? '');
      setCategories(b.categories ?? []);
      setPaymentMethod(b.payment_method ?? '');
      setPaymentKey(b.payment_key ?? '');
      setPaymentHolder(b.payment_holder ?? '');
      void carregarDocumento(b.id);
    }
  }

  /**
   * O documento vive em `brand_private`, nao em `brands`. A RLS de la
   * so devolve a linha para o dono, entao esta consulta nao precisa (e
   * nao deve) filtrar por dono no cliente: quem nao for dono recebe
   * vazio do proprio banco.
   */
  async function carregarDocumento(brandId: string) {
    const { data, error } = await supabase
      .from('brand_private')
      .select('cnpj_cpf')
      .eq('brand_id', brandId)
      .maybeSingle();

    // Sem linha ainda e o caso normal de quem nunca preencheu: campo
    // vazio, sem alarme. Erro de verdade aparece, porque um documento
    // que nao carrega e depois e salvo por cima apaga o que havia.
    if (error) {
      showAlert(t('error'), error.message);
      return;
    }
    setDocumento(data?.cnpj_cpf ?? '');
  }

  async function handleSaveDocumento() {
    if (!brand) return;
    setSavingDoc(true);

    // upsert porque a linha pode nao existir: marca criada antes da
    // 0017, ou cadastrada sem informar o documento.
    const { error } = await supabase
      .from('brand_private')
      .upsert(
        { brand_id: brand.id, cnpj_cpf: documento.trim() || null },
        { onConflict: 'brand_id' }
      );
    setSavingDoc(false);

    if (error) {
      showAlert(t('error'), `${t('documentSaveError')}\n\n${error.message}`);
      return;
    }
    showAlert(t('success'), t('profileUpdateSuccess'));
  }

  function toggleCategory(cat: string) {
    setCategories((prev) => (prev.includes(cat) ? prev.filter((c) => c !== cat) : [...prev, cat]));
  }

  async function handleSaveInfo() {
    if (!brand) return;

    setSavingInfo(true);
    const payload = {
      instagram: instagram.trim() || null,
      website_url: websiteUrl.trim() || null,
      bio: bio.trim() || null,
      pickup_address: pickupAddress.trim(),
      categories,
      // null, e não string vazia: o checkout decide se mostra os dados de
      // pagamento por "está preenchido?", e '' passaria nessa checagem —
      // o comprador veria um campo "Chave:" vazio em vez do aviso de que
      // a marca ainda não informou como recebe.
      payment_method: paymentMethod.trim() || null,
      payment_key: paymentKey.trim() || null,
      payment_holder: paymentHolder.trim() || null,
    };

    const { error } = await supabase.from('brands').update(payload).eq('id', brand.id);
    setSavingInfo(false);

    if (error) {
      // A mensagem do banco vai junto, e não só o texto genérico. Com o
      // genérico sozinho, um "permission denied for table brands" vira
      // "não foi possível salvar" — e nem a marca nem quem for ajudar
      // tem por onde começar. Erro real é informação, não sujeira.
      showAlert(t('error'), `${t('profileSaveError')}

${error.message}`);
      return;
    }
    setBrand((prev) => (prev ? { ...prev, ...payload } : prev));
    showAlert(t('success'), t('profileUpdateSuccess'));
  }

  async function handleChangeLogo(origem: OrigemDaFoto) {
    const { data: userData } = await supabase.auth.getUser();
    if (!userData.user || !brand) return;

    // Guardado antes do upload: o nome do arquivo de imagem é um carimbo de
    // tempo, então o logo novo nunca sobrescreve o antigo.
    const logoAntigo = brand.logo_url;

    const url = origem === 'camera' ? await tirarLogo(brand.id) : await pickLogo(brand.id);
    if (!url) return;
    const { error } = await supabase.from('brands').update({ logo_url: url }).eq('id', brand.id);
    if (error) {
      showAlert(t('error'), t('logoSaveError'));
      return;
    }
    setBrand((prev) => (prev ? { ...prev, logo_url: url } : prev));
    showAlert(t('success'), t('logoUpdateSuccess'));

    void apagarMidiaPelaUrl('Logos', logoAntigo, url);
  }

  async function handleChangeVideo() {
    if (!brand) return;

    // O vídeo vai para caminho fixo e o upsert sobrescreve, então trocar um
    // mp4 por outro mp4 não deixa lixo — e aí apagarMidiaPelaUrl não faz
    // nada, porque reconhece que é o mesmo objeto. O caso que importa é
    // trocar a EXTENSÃO: um .mov depois de um .mp4 são dois arquivos, e sem
    // isto o primeiro ficaria ocupando espaço para sempre.
    const videoAntigo = brand.video_url;

    const url = await pickVideo(brand.id);
    if (!url) return;
    const { error } = await supabase.from('brands').update({ video_url: url }).eq('id', brand.id);
    if (error) {
      showAlert(t('error'), t('videoSaveError'));
      return;
    }
    setBrand((prev) => (prev ? { ...prev, video_url: url } : prev));
    showAlert(t('success'), t('videoUpdateSuccess'));

    void apagarMidiaPelaUrl('Videos', videoAntigo, url);
  }

  async function handleSignOut() {
    await supabase.auth.signOut();
  }

  return (
    <View style={styles.screen}>
      <View style={styles.header}>
        <Text style={styles.headerTitle}>{t('brandProfile')}</Text>
      </View>

      <ScrollView style={styles.scroll} contentContainerStyle={{ padding: 20, paddingBottom: 40 }}>
        <View style={styles.brandCard}>
          <View style={{ alignItems: 'center' }}>
            <Pressable style={styles.logoCircle} onPress={() => setMenuFoto(true)} disabled={uploadingLogo}>
              {uploadingLogo ? (
                <ActivityIndicator color={colors.secondary} />
              ) : brand?.logo_url ? (
                <Image source={{ uri: brand.logo_url }} style={styles.logoImage} />
              ) : (
                <Feather name="scissors" size={22} color={colors.secondary} />
              )}
            </Pressable>
            <Text style={{ fontSize: 11, color: colors.secondary, opacity: 0.6, marginTop: 4 }}>
              {brand?.logo_url ? t('tapToChangeLogo') : t('tapToAddLogo')}
            </Text>
          </View>

          <EscolherFotoModal
            visivel={menuFoto}
            onEscolher={handleChangeLogo}
            onFechar={() => setMenuFoto(false)}
          />
          <View style={{ flex: 1 }}>
            <Text style={styles.brandName}>{brand?.name || t('yourBrand')}</Text>
            <Text style={styles.brandEmail}>{email}</Text>
          </View>
        </View>

        <View style={styles.infoForm}>
          <Text style={styles.sectionLabel}>{t('brandInfoSection')}</Text>

          <Text style={styles.label}>{t('instagramLabel')}</Text>
          <TextInput
            style={styles.input}
            placeholder={t('instagramPlaceholder')}
            value={instagram}
            onChangeText={setInstagram}
            autoCapitalize="none"
          />

          <Text style={styles.label}>{t('websiteLabel')}</Text>
          <TextInput
            style={styles.input}
            placeholder={t('websitePlaceholder')}
            value={websiteUrl}
            onChangeText={setWebsiteUrl}
            autoCapitalize="none"
            keyboardType="url"
          />

          <Text style={styles.label}>{t('description')}</Text>
          <TextInput
            style={[styles.input, styles.textarea]}
            placeholder={t('bioPlaceholder')}
            value={bio}
            onChangeText={setBio}
            multiline
          />

          <Text style={styles.label}>{t('pickupAddressLabel')}</Text>
          <TextInput
            style={styles.input}
            placeholder={t('addressPlaceholder')}
            value={pickupAddress}
            onChangeText={setPickupAddress}
          />

          <Text style={styles.label}>{t('productCategories')}</Text>
          <View style={styles.chipsRow}>
            {CATEGORY_OPTIONS.map((cat) => (
              <Pressable
                key={cat}
                onPress={() => toggleCategory(cat)}
                style={[styles.chip, categories.includes(cat) && styles.chipActive]}
              >
                <Text style={[styles.chipText, categories.includes(cat) && styles.chipTextActive]}>
                  {t(CATEGORY_LABEL_KEYS[cat])}
                </Text>
              </Pressable>
            ))}
          </View>

          <Text style={[styles.sectionLabel, { marginTop: 20 }]}>{t('documentSection')}</Text>
          <Text style={styles.paymentHelp}>{t('documentHelp')}</Text>

          <Text style={styles.label}>{t('documentLabel')}</Text>
          <TextInput
            style={styles.input}
            placeholder={t('documentPlaceholder')}
            value={documento}
            onChangeText={setDocumento}
            autoCapitalize="none"
          />

          {/* Botao proprio, e nao o Salvar da secao de cima: este grava
              em OUTRA tabela, com outra permissao. Se o documento
              falhar, o resto do perfil nao e arrastado junto — e a
              mensagem de erro diz qual dos dois falhou. */}
          <Pressable style={styles.saveButton} onPress={handleSaveDocumento} disabled={savingDoc}>
            {savingDoc ? (
              <ActivityIndicator color={colors.primary} size="small" />
            ) : (
              <Text style={styles.saveButtonText}>{t('save')}</Text>
            )}
          </Pressable>

          <Text style={[styles.sectionLabel, { marginTop: 20 }]}>{t('paymentSection')}</Text>
          <Text style={styles.paymentHelp}>{t('paymentHelpBrand')}</Text>

          <Text style={styles.label}>{t('paymentMethodLabel')}</Text>
          <TextInput
            style={styles.input}
            placeholder={t('paymentMethodPlaceholder')}
            value={paymentMethod}
            onChangeText={setPaymentMethod}
          />
          <Text style={styles.label}>{t('paymentKeyLabel')}</Text>
          <TextInput
            style={styles.input}
            placeholder={t('paymentKeyPlaceholder')}
            value={paymentKey}
            onChangeText={setPaymentKey}
            autoCapitalize="none"
          />
          <Text style={styles.label}>{t('paymentHolderLabel')}</Text>
          <TextInput
            style={styles.input}
            placeholder={t('paymentHolderPlaceholder')}
            value={paymentHolder}
            onChangeText={setPaymentHolder}
          />

          <Pressable style={styles.saveButton} onPress={handleSaveInfo} disabled={savingInfo}>
            {savingInfo ? (
              <ActivityIndicator color={colors.primary} size="small" />
            ) : (
              <Text style={styles.saveButtonText}>{t('save')}</Text>
            )}
          </Pressable>
        </View>

        {/* Seção de vídeo de apresentação */}
        <View style={styles.videoSection}>
          <Text style={styles.sectionLabel}>{t('videoPresentation')}</Text>

          {!brand?.video_url ? (
            <View style={styles.videoPlaceholder}>
              <Feather name="video" size={26} color={colors.textMuted} />
              <Text style={styles.videoPlaceholderText}>{t('noVideoPublished')}</Text>
            </View>
          ) : videoFailed ? (
            <View style={styles.videoPlaceholder}>
              <Feather name="alert-circle" size={26} color={colors.textMuted} />
              <Text style={styles.videoPlaceholderText}>{t('videoLoadError')}</Text>
            </View>
          ) : (
            <VideoView
              player={player}
              style={styles.videoPlayer}
              nativeControls
              contentFit="cover"
            />
          )}

          {uploadingVideo && (
            progress > 0 ? (
              <View style={styles.progressTrack}>
                <View style={[styles.progressFill, { flex: progress }]} />
                <View style={{ flex: 100 - progress }} />
              </View>
            ) : (
              <ActivityIndicator size="small" color={colors.secondary} style={styles.progressSpinner} />
            )
          )}

          <Pressable style={styles.uploadVideoButton} onPress={handleChangeVideo} disabled={uploadingVideo}>
            <Feather name={uploadingVideo ? 'loader' : 'upload'} size={14} color={colors.secondary} />
            <Text style={styles.uploadVideoText}>
              {uploadingVideo
                ? progress > 0
                  ? t('uploadingVideoPercent', { progress })
                  : t('preparingVideo')
                : brand?.video_url
                  ? t('replaceVideo')
                  : t('addVideo')}
            </Text>
          </Pressable>

          <Text style={styles.videoHint}>
            {t('videoUploadHint')}
          </Text>
        </View>

        <View style={styles.menuCard}>
          {MENU_ITEMS.map((item, i) => (
            // Era um View com setinha: parecia clicavel e nao fazia nada.
            <Pressable
              key={item.labelKey}
              style={[styles.menuItem, i < MENU_ITEMS.length - 1 && styles.menuItemBorder]}
              onPress={() => navigation.getParent<BrandRootNavigation>()?.navigate(item.rota)}
            >
              <Feather name={item.icon} size={18} color={colors.secondary} style={{ width: 18 }} />
              <Text style={styles.menuLabel}>{t(item.labelKey)}</Text>
              <Feather name="chevron-right" size={14} color={colors.border} />
            </Pressable>
          ))}
        </View>

        <Pressable style={styles.signOutButton} onPress={handleSignOut}>
          <Text style={styles.signOutText}>{t('signOut')}</Text>
        </Pressable>
      </ScrollView>
    </View>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: colors.primary },
  header: { backgroundColor: colors.white, paddingHorizontal: 20, paddingVertical: 16 },
  headerTitle: { fontSize: 16, fontWeight: '600', color: colors.secondary },
  scroll: { flex: 1 },
  brandCard: { flexDirection: 'row', alignItems: 'center', gap: 14, backgroundColor: colors.white, borderRadius: radius.lg, padding: 16, marginBottom: 14 },
  logoCircle: { width: 52, height: 52, borderRadius: 26, backgroundColor: colors.surfaceMuted, alignItems: 'center', justifyContent: 'center', overflow: 'hidden' },
  logoImage: { width: 52, height: 52, borderRadius: 26 },
  brandName: { fontSize: 15, fontWeight: '600', color: colors.secondary },
  brandEmail: { fontSize: 11, color: colors.textMuted, marginTop: 2 },
  infoForm: { backgroundColor: colors.white, borderRadius: radius.lg, padding: 16, marginBottom: 14 },
  label: { fontSize: 12, color: colors.textLabel, marginBottom: 4 },
  input: {
    height: 42,
    borderRadius: radius.md,
    borderWidth: 0.5,
    borderColor: colors.border,
    paddingHorizontal: 14,
    fontSize: 14,
    color: colors.secondary,
    marginBottom: 12,
  },
  textarea: { height: 80, paddingTop: 12, textAlignVertical: 'top' },
  chipsRow: { flexDirection: 'row', flexWrap: 'wrap', gap: 8, marginBottom: 14 },
  chip: { paddingVertical: 7, paddingHorizontal: 14, borderRadius: radius.pill, borderWidth: 0.5, borderColor: colors.border },
  chipActive: { backgroundColor: colors.secondary, borderColor: colors.secondary },
  chipText: { fontSize: 12, color: colors.secondary },
  chipTextActive: { color: colors.primary, fontWeight: '500' },
  saveButton: {
    height: 42,
    backgroundColor: colors.secondary,
    borderRadius: radius.md,
    alignItems: 'center',
    justifyContent: 'center',
    marginTop: 2,
  },
  saveButtonText: { color: colors.primary, fontSize: 13, fontWeight: '500' },
  videoSection: { backgroundColor: colors.white, borderRadius: radius.lg, padding: 16, marginTop: 8, marginBottom: 14 },
  paymentHelp: { fontSize: 11, color: colors.textMuted, lineHeight: 15, marginBottom: 12 },
  sectionLabel: { fontSize: 11, fontWeight: '600', color: colors.textLabel, textTransform: 'uppercase', letterSpacing: 0.5, marginBottom: 12 },
  videoPlayer: { width: '100%', height: 180, borderRadius: radius.md, backgroundColor: colors.secondary, marginBottom: 12 },
  videoPlaceholder: { height: 110, borderRadius: radius.md, backgroundColor: colors.surfaceMuted, alignItems: 'center', justifyContent: 'center', gap: 8, marginBottom: 12 },
  videoPlaceholderText: { fontSize: 11, color: colors.textMuted },
  progressTrack: { flexDirection: 'row', height: 4, backgroundColor: colors.surfaceMuted, borderRadius: 2, marginBottom: 12, overflow: 'hidden' },
  progressFill: { backgroundColor: colors.secondary, borderRadius: 2 },
  progressSpinner: { marginBottom: 12 },
  uploadVideoButton: { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 8, height: 38, borderWidth: 1.5, borderColor: colors.border, borderRadius: radius.md, marginBottom: 8 },
  uploadVideoText: { fontSize: 13, fontWeight: '500', color: colors.secondary },
  videoHint: { fontSize: 10, color: colors.textMuted, textAlign: 'center' },
  menuCard: { backgroundColor: colors.white, borderRadius: radius.lg, marginTop: 8, marginBottom: 18, overflow: 'hidden' },
  menuItem: { flexDirection: 'row', alignItems: 'center', gap: 12, paddingHorizontal: 16, paddingVertical: 14 },
  menuItemBorder: { borderBottomWidth: 0.5, borderBottomColor: colors.surfaceMuted },
  menuLabel: { flex: 1, fontSize: 13, color: colors.secondary },
  signOutButton: {
    height: 44,
    backgroundColor: colors.white,
    borderWidth: 1.5,
    borderColor: colors.border,
    borderRadius: radius.lg,
    alignItems: 'center',
    justifyContent: 'center',
  },
  signOutText: { fontSize: 13, fontWeight: '500', color: colors.textLabel },
});
