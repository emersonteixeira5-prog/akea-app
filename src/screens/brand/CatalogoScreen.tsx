import { useEffect, useRef, useState } from 'react';
import { View, Text, StyleSheet, Pressable, ScrollView, TextInput, ActivityIndicator, Image } from 'react-native';
import { Feather } from '@expo/vector-icons';
import { colors, radius } from '@/constants/theme';
import { supabase, type Product } from '@/services/supabase';
import { useImageUpload } from '@/hooks/useImageUpload';
import { EscolherFotoModal, type OrigemDaFoto } from '@/components/EscolherFotoModal';
import { buscarMarcaAtual } from '@/services/marcaAtual';
import { useLanguage } from '@/i18n';
import type { BottomTabScreenProps } from '@react-navigation/bottom-tabs';
import type { BrandTabsParamList } from '@/navigation/BrandTabs';
import { showAlert } from '@/utils/alert';
import { faixaDaPagina, juntarSemDuplicar, podeTerMais } from '@/services/paginacao';
import { apagarMidiaPelaUrl } from '@/services/midia';

type Props = BottomTabScreenProps<BrandTabsParamList, 'CatalogoTab'>;
type FilterTab = 'active' | 'sold';

/** A qual foto o menu de câmera/galeria se aplica quando a escolha voltar. */
type AlvoFoto = { tipo: 'novo' } | { tipo: 'troca'; product: Product };

function formatReais(cents: number) {
  return `R$ ${(cents / 100).toFixed(2)}`;
}

/** Centavos no formato que o campo de preço aceita de volta (vírgula). */
function centsParaCampo(cents: number) {
  return (cents / 100).toFixed(2).replace('.', ',');
}

export function CatalogoScreen({ navigation }: Props) {
  const { t } = useLanguage();
  const [brandId, setBrandId] = useState<string | null>(null);
  const [products, setProducts] = useState<Product[]>([]);
  const [filter, setFilter] = useState<FilterTab>('active');
  const [loading, setLoading] = useState(true);
  const [showAddForm, setShowAddForm] = useState(false);
  const [newName, setNewName] = useState('');
  const [newDescription, setNewDescription] = useState('');
  const [newPrice, setNewPrice] = useState('');
  const [newPhotoUrl, setNewPhotoUrl] = useState<string | null>(null);
  const [saving, setSaving] = useState(false);
  const [trocandoFotoId, setTrocandoFotoId] = useState<string | null>(null);
  const [apagandoId, setApagandoId] = useState<string | null>(null);
  // Duas fotos na mesma tela usam o mesmo menu, então o alvo fica separado do
  // "está aberto": o modal fecha antes de chamar de volta (ver
  // EscolherFotoModal), e se o alvo morresse junto com o fechamento a escolha
  // chegaria sem saber a qual foto se aplica.
  const [menuFotoAberto, setMenuFotoAberto] = useState(false);
  const [alvoFoto, setAlvoFoto] = useState<AlvoFoto | null>(null);

  // Só o id. O produto em si sai sempre de `products`, logo abaixo: guardar o
  // objeto aqui deixaria a foto velha no formulário depois de trocá-la, porque
  // a troca atualiza a lista e não teria como atualizar esta cópia.
  const [editandoId, setEditandoId] = useState<string | null>(null);
  const [carregandoMais, setCarregandoMais] = useState(false);
  const [pagina, setPagina] = useState(0);
  const [temMais, setTemMais] = useState(false);
  // Contagem por consulta, nao pela lista: com paginacao a lista tem so
  // uma pagina de UMA aba, e contar o que esta na tela daria numero
  // errado nas duas.
  const [counts, setCounts] = useState<Record<FilterTab, number>>({ active: 0, sold: 0 });
  const editando = products.find((p) => p.id === editandoId) ?? null;

  const scrollRef = useRef<ScrollView>(null);
  const { pickAndUpload, takeAndUpload, uploading: uploadingPhoto } = useImageUpload('product-photos');

  useEffect(() => {
    const unsubscribe = navigation.addListener('focus', loadData);
    return unsubscribe;
  }, [navigation]);

  async function loadData() {
    setLoading(true);

    // Sem getUser() aqui: buscarMarcaAtual já faz essa mesma chamada. A
    // duplicata era uma ida à rede a mais que, ao falhar, saía da função
    // com `loading` ligado — e a tela ficava girando para sempre. Foi o que
    // aconteceu no teste, quando a conexão caiu no meio ("Failed to fetch"
    // dentro de getUser, vindo de loadData).
    const { marca } = await buscarMarcaAtual('id');
    if (!marca) {
      setLoading(false);
      return;
    }
    setBrandId(marca.id);

    setCounts(await contarPorStatus(marca.id));
    await carregarPagina(0, filter, marca.id);
    setLoading(false);
  }

  /** `head: true` traz so o total, nenhuma linha. */
  async function contarPorStatus(id: string): Promise<Record<FilterTab, number>> {
    const tabs: FilterTab[] = ['active', 'sold'];
    const r = await Promise.all(
      tabs.map((tab) =>
        supabase.from('products').select('id', { count: 'exact', head: true })
          .eq('brand_id', id).eq('status', tab)
      )
    );
    return { active: r[0].count ?? 0, sold: r[1].count ?? 0 };
  }

  async function carregarPagina(alvo: number, status: FilterTab, id: string) {
    const primeira = alvo === 0;
    if (!primeira) setCarregandoMais(true);

    const [de, ate] = faixaDaPagina(alvo);
    const { data } = await supabase
      .from('products')
      .select('*')
      .eq('brand_id', id)
      .eq('status', status)
      // `id` desempata: pecas cadastradas no mesmo instante tem o mesmo
      // created_at, e sem desempate a ordem varia entre consultas — a
      // mesma peca cairia em duas paginas.
      .order('created_at', { ascending: false })
      .order('id', { ascending: false })
      .range(de, ate);

    setCarregandoMais(false);
    const recebidos = (data ?? []) as Product[];
    setProducts((prev) => (primeira ? recebidos : juntarSemDuplicar(prev, recebidos)));
    setTemMais(podeTerMais(recebidos.length));
    setPagina(alvo);
  }

  function trocarFiltro(tab: FilterTab) {
    if (tab === filter || !brandId) return;
    setFilter(tab);
    setProducts([]);
    setTemMais(false);
    void carregarPagina(0, tab, brandId);
  }

  function limparFormulario() {
    setNewName('');
    setNewDescription('');
    setNewPrice('');
    setNewPhotoUrl(null);
    setEditandoId(null);
    setShowAddForm(false);
  }

  function abrirEdicao(product: Product) {
    setEditandoId(product.id);
    setNewName(product.name);
    setNewDescription(product.description ?? '');
    setNewPrice(centsParaCampo(product.price_cents));
    setShowAddForm(true);
    // O formulário fica no topo da rolagem. Sem isto, tocar em editar num
    // produto lá embaixo parece não fazer nada: o formulário abre fora da
    // tela e a pessoa continua olhando para a lista.
    scrollRef.current?.scrollTo({ y: 0, animated: true });
  }

  // Criar e editar usam o mesmo formulário de propósito: são os mesmos quatro
  // campos, e uma segunda tela só para editar significaria manter as regras de
  // validação em dois lugares.
  async function handleSalvarProduto() {
    if (!brandId) return;
    const priceNumber = Number(newPrice.replace(',', '.'));
    if (!newName.trim() || !priceNumber || priceNumber <= 0) {
      showAlert(t('fillNameAndPrice'), t('priceMustBePositive'));
      return;
    }

    const campos = {
      name: newName.trim(),
      description: newDescription.trim() || null,
      price_cents: Math.round(priceNumber * 100),
    };

    setSaving(true);
    try {
      if (editandoId) {
        const { error } = await supabase.from('products').update(campos).eq('id', editandoId);
        if (error) throw new Error(error.message);
        showAlert(t('success'), t('productUpdated'));
      } else {
        const { error } = await supabase.from('products').insert({
          ...campos,
          brand_id: brandId,
          status: 'active',
          is_unique_piece: true,
          photo_url: newPhotoUrl,
        });
        if (error) throw new Error(error.message);
      }

      limparFormulario();
      loadData();
    } catch (err: any) {
      showAlert(t('saveFailedTitle'), String(err?.message ?? err));
    } finally {
      setSaving(false);
    }
  }

  function confirmarApagar(product: Product) {
    showAlert(t('deleteProductTitle'), t('deleteProductMsg', { nome: product.name }), [
      { text: t('cancel'), style: 'cancel' },
      { text: t('delete'), style: 'destructive', onPress: () => void apagarProduto(product) },
    ]);
  }

  async function apagarProduto(product: Product) {
    if (apagandoId) return;
    setApagandoId(product.id);
    try {
      const { error } = await supabase.from('products').delete().eq('id', product.id);

      // 23503 = violação de chave estrangeira. `order_items.product_id` aponta
      // para products SEM cascade, então peça que já entrou num pedido não
      // pode sair — e isso está certo: apagar deixaria o histórico de quem
      // comprou apontando para o nada. Vira mensagem, não erro cru.
      if (error?.code === '23503') {
        showAlert(t('cannotDeleteTitle'), t('cannotDeleteMsg'));
        return;
      }
      if (error) {
        showAlert(t('saveFailedTitle'), error.message);
        return;
      }

      // Depois do apagamento confirmado, nunca antes: se a linha não saísse,
      // o produto ficaria na vitrine apontando para uma foto que já não existe.
      void apagarMidiaPelaUrl('product-photos', product.photo_url);

      if (editandoId === product.id) limparFormulario();
      setProducts((prev) => prev.filter((p) => p.id !== product.id));
      setCounts((prev) => ({ ...prev, [product.status]: Math.max(0, prev[product.status as FilterTab] - 1) }));
      showAlert(t('success'), t('productDeleted'));
    } finally {
      setApagandoId(null);
    }
  }

  function abrirMenuFoto(alvo: AlvoFoto) {
    setAlvoFoto(alvo);
    setMenuFotoAberto(true);
  }

  async function enviarFoto(origem: OrigemDaFoto): Promise<string | null> {
    const pasta = brandId ?? 'products';
    return origem === 'camera' ? takeAndUpload(pasta) : pickAndUpload(pasta);
  }

  // A foto do produto pode vir de dois lugares: o formulário do produto novo
  // e a troca da foto de um produto já publicado. A segunda faltava — uma
  // foto ruim, ou que subiu cortada, ficava para sempre na vitrine do
  // usuário, sem conserto pelo app.
  async function handleEscolherFoto(origem: OrigemDaFoto) {
    const alvo = alvoFoto;
    if (!alvo) return;

    if (alvo.tipo === 'novo') {
      // Trocar de ideia antes de salvar o produto também deixa lixo: a foto
      // descartada já subiu e nenhum registro vai apontar para ela.
      const fotoDescartada = newPhotoUrl;
      const url = await enviarFoto(origem);
      if (url) {
        setNewPhotoUrl(url);
        void apagarMidiaPelaUrl('product-photos', fotoDescartada, url);
      }
      return;
    }

    if (trocandoFotoId) return;
    setTrocandoFotoId(alvo.product.id);
    try {
      const url = await enviarFoto(origem);
      if (!url) return;

      const { error } = await supabase.from('products').update({ photo_url: url }).eq('id', alvo.product.id);
      if (error) {
        showAlert(t('saveFailedTitle'), error.message);
        return;
      }
      setProducts((prev) => prev.map((p) => (p.id === alvo.product.id ? { ...p, photo_url: url } : p)));
      showAlert(t('success'), t('productPhotoUpdated'));

      void apagarMidiaPelaUrl('product-photos', alvo.product.photo_url, url);
    } finally {
      setTrocandoFotoId(null);
    }
  }

  // Sem filtro no cliente: o servidor devolveu so o que e desta aba.
  const filtered = products;
  const activeCount = counts.active;
  const soldCount = counts.sold;

  return (
    <View style={styles.screen}>
      <View style={styles.header}>
        <Text style={styles.headerTitle}>{t('catalog')}</Text>
        <Pressable
          style={styles.addButton}
          onPress={() => (showAddForm ? limparFormulario() : setShowAddForm(true))}
        >
          <Feather name={showAddForm ? 'x' : 'plus'} size={18} color={colors.primary} />
        </Pressable>
      </View>

      <ScrollView ref={scrollRef} style={styles.scroll} contentContainerStyle={{ padding: 20 }}>
        {showAddForm && (
          <View style={styles.addForm}>
            <Text style={styles.addFormTitle}>{editando ? t('editProduct') : t('newProduct')}</Text>

            {/* Na edição a caixa mostra a foto que o produto já tem e leva ao
                mesmo menu de troca da lista — em vez de um seletor vazio que
                daria a impressão de que a peça está sem foto. */}
            <Pressable
              style={styles.photoPickerBox}
              onPress={() => abrirMenuFoto(editando ? { tipo: 'troca', product: editando } : { tipo: 'novo' })}
              disabled={uploadingPhoto || trocandoFotoId !== null}
            >
              {uploadingPhoto || (editando && trocandoFotoId === editando.id) ? (
                <ActivityIndicator color={colors.secondary} />
              ) : (editando?.photo_url ?? newPhotoUrl) ? (
                <Image source={{ uri: (editando?.photo_url ?? newPhotoUrl) as string }} style={styles.photoPickerPreview} />
              ) : (
                <>
                  <Feather name="camera" size={22} color={colors.secondary} style={{ opacity: 0.6 }} />
                  <Text style={styles.photoPickerText}>{t('addProductPhoto')}</Text>
                </>
              )}
            </Pressable>

            <Text style={styles.label}>{t('name')}</Text>
            <TextInput style={styles.input} placeholder={t('productNamePlaceholder')} value={newName} onChangeText={setNewName} />
            <Text style={styles.label}>{t('description')}</Text>
            <TextInput
              style={[styles.input, styles.textarea]}
              placeholder={t('describeThisPiecePlaceholder')}
              value={newDescription}
              onChangeText={setNewDescription}
              multiline
            />
            <Text style={styles.label}>{t('priceInReais')}</Text>
            <TextInput style={styles.input} placeholder={t('priceExamplePlaceholder')} value={newPrice} onChangeText={setNewPrice} keyboardType="decimal-pad" />
            <Pressable style={styles.saveButton} onPress={handleSalvarProduto} disabled={saving}>
              {saving ? <ActivityIndicator color={colors.primary} /> : <Text style={styles.saveButtonText}>{editando ? t('saveChanges') : t('saveProduct')}</Text>}
            </Pressable>
            {editando && (
              <Pressable style={styles.cancelButton} onPress={limparFormulario} disabled={saving}>
                <Text style={styles.cancelButtonText}>{t('cancelEditing')}</Text>
              </Pressable>
            )}
          </View>
        )}

        <View style={styles.filterRow}>
          <Pressable style={[styles.filterChip, filter === 'active' && styles.filterChipActive]} onPress={() => trocarFiltro('active')}>
            <Text style={[styles.filterText, filter === 'active' && styles.filterTextActive]}>{t('activeFilterLabel')} ({activeCount})</Text>
          </Pressable>
          <Pressable style={[styles.filterChip, filter === 'sold' && styles.filterChipActive]} onPress={() => trocarFiltro('sold')}>
            <Text style={[styles.filterText, filter === 'sold' && styles.filterTextActive]}>{t('soldFilterLabel')} ({soldCount})</Text>
          </Pressable>
        </View>

        {loading ? (
          <ActivityIndicator color={colors.secondary} style={{ marginTop: 16 }} />
        ) : filtered.length === 0 ? (
          <Text style={styles.emptyText}>{filter === 'active' ? t('noActiveProductsYet') : t('noSoldProductsYet')}</Text>
        ) : (
          filtered.map((product) => (
            <View key={product.id} style={[styles.productCard, editandoId === product.id && styles.productCardEditing]}>
              <Pressable
                style={styles.productImage}
                onPress={() => abrirMenuFoto({ tipo: 'troca', product })}
                disabled={trocandoFotoId !== null}
                accessibilityLabel={t('changePhoto')}
              >
                {trocandoFotoId === product.id ? (
                  <ActivityIndicator color={colors.secondary} size="small" />
                ) : product.photo_url ? (
                  <Image source={{ uri: product.photo_url }} style={{ width: 54, height: 54, borderRadius: radius.md }} />
                ) : (
                  <Feather name="image" size={22} color={colors.border} />
                )}
              </Pressable>

              {/* O texto inteiro abre a edição: é onde a pessoa toca quando
                  vê o nome errado, antes de procurar um botão. */}
              <Pressable style={{ flex: 1 }} onPress={() => abrirEdicao(product)} accessibilityLabel={t('editProduct')}>
                <Text style={styles.productName}>{product.name}</Text>
                <Text style={styles.productPrice}>{formatReais(product.price_cents)}</Text>
                <Text style={styles.productPhotoHint}>{t('tapToEdit')} · {t('tapPhotoToChange')}</Text>
              </Pressable>

              <View style={styles.cardRight}>
                <View style={[styles.statusBadge, product.status === 'sold' && styles.statusBadgeSold]}>
                  <Text style={[styles.statusText, product.status === 'sold' && styles.statusTextSold]}>
                    {product.status === 'active' ? t('activeStatusLabel') : t('soldStatusLabel')}
                  </Text>
                </View>
                <View style={styles.cardActions}>
                  <Pressable
                    style={styles.iconButton}
                    onPress={() => abrirEdicao(product)}
                    accessibilityLabel={t('editProduct')}
                  >
                    <Feather name="edit-2" size={15} color={colors.secondary} />
                  </Pressable>
                  <Pressable
                    style={styles.iconButton}
                    onPress={() => confirmarApagar(product)}
                    disabled={apagandoId !== null}
                    accessibilityLabel={t('deleteProductTitle')}
                  >
                    {apagandoId === product.id ? (
                      <ActivityIndicator color={colors.danger} size="small" />
                    ) : (
                      <Feather name="trash-2" size={15} color={colors.danger} />
                    )}
                  </Pressable>
                </View>
              </View>
            </View>
          ))
        )}

        {!loading && temMais && brandId && (
          <Pressable
            style={styles.loadMore}
            onPress={() => carregarPagina(pagina + 1, filter, brandId)}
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

      <EscolherFotoModal
        visivel={menuFotoAberto}
        onEscolher={handleEscolherFoto}
        onFechar={() => setMenuFotoAberto(false)}
      />
    </View>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: colors.primary },
  header: { backgroundColor: colors.white, flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', paddingHorizontal: 20, paddingVertical: 14 },
  headerTitle: { fontSize: 16, fontWeight: '600', color: colors.secondary },
  addButton: { width: 32, height: 32, borderRadius: 8, backgroundColor: colors.secondary, alignItems: 'center', justifyContent: 'center' },
  scroll: { flex: 1 },
  addForm: { backgroundColor: colors.white, borderRadius: radius.lg, padding: 16, marginBottom: 16 },
  addFormTitle: { fontSize: 13, fontWeight: '600', color: colors.secondary, marginBottom: 12 },
  label: { fontSize: 11, color: colors.textLabel, marginBottom: 4 },
  input: { height: 40, borderRadius: radius.md, borderWidth: 0.5, borderColor: colors.border, paddingHorizontal: 12, fontSize: 13, color: colors.secondary, marginBottom: 10 },
  textarea: { height: 56, paddingTop: 8, textAlignVertical: 'top' },
  saveButton: { height: 42, backgroundColor: colors.secondary, borderRadius: radius.md, alignItems: 'center', justifyContent: 'center', marginTop: 4 },
  saveButtonText: { color: colors.primary, fontSize: 13, fontWeight: '500' },
  cancelButton: { height: 38, alignItems: 'center', justifyContent: 'center', marginTop: 6 },
  cancelButtonText: { color: colors.secondary, fontSize: 12, opacity: 0.7 },
  loadMore: { marginTop: 4, paddingVertical: 12, alignItems: 'center', borderRadius: radius.pill, backgroundColor: colors.white },
  loadMoreText: { fontSize: 13, color: colors.secondary, fontWeight: '500' },
  filterRow: { flexDirection: 'row', gap: 8, marginBottom: 16 },
  filterChip: { paddingVertical: 7, paddingHorizontal: 14, borderRadius: radius.pill, backgroundColor: colors.white },
  filterChipActive: { backgroundColor: colors.secondary },
  filterText: { fontSize: 12, color: colors.secondary },
  filterTextActive: { color: colors.primary, fontWeight: '500' },
  emptyText: { fontSize: 12, color: colors.secondary, opacity: 0.6 },
  productCard: { flexDirection: 'row', alignItems: 'center', gap: 12, backgroundColor: colors.white, borderRadius: radius.lg, padding: 12, marginBottom: 10 },
  productCardEditing: { borderWidth: 1.5, borderColor: colors.secondary },
  productImage: { width: 54, height: 54, borderRadius: radius.md, backgroundColor: colors.surfaceMuted, alignItems: 'center', justifyContent: 'center', overflow: 'hidden' },
  photoPickerBox: { height: 80, borderRadius: radius.md, borderWidth: 1.5, borderColor: colors.secondary, borderStyle: 'dashed', alignItems: 'center', justifyContent: 'center', gap: 6, marginBottom: 12, flexDirection: 'row', overflow: 'hidden' },
  photoPickerPreview: { width: '100%', height: '100%', borderRadius: radius.md },
  photoPickerText: { fontSize: 12, color: colors.secondary, opacity: 0.7 },
  productName: { fontSize: 13, fontWeight: '500', color: colors.secondary },
  productPrice: { fontSize: 13, fontWeight: '600', color: colors.secondary, marginTop: 2 },
  productPhotoHint: { fontSize: 10, color: colors.secondary, opacity: 0.5, marginTop: 2 },
  cardRight: { alignItems: 'flex-end', gap: 6 },
  cardActions: { flexDirection: 'row', gap: 4 },
  iconButton: { width: 30, height: 30, borderRadius: radius.md, alignItems: 'center', justifyContent: 'center', backgroundColor: colors.surfaceMuted },
  statusBadge: { backgroundColor: colors.successBg, borderRadius: 8, paddingHorizontal: 10, paddingVertical: 4 },
  statusBadgeSold: { backgroundColor: colors.surfaceMuted },
  statusText: { fontSize: 10, fontWeight: '600', color: colors.success },
  statusTextSold: { color: colors.textMuted },
});
