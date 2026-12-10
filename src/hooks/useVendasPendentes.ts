import { useCallback, useEffect, useRef, useState } from 'react';
import { AppState } from 'react-native';
import { supabase } from '@/services/supabase';
import { buscarMarcaAtual } from '@/services/marcaAtual';

/** Estados em que o pedido ainda espera uma ação da marca. */
const AGUARDANDO = ['pending_payment', 'paid', 'ready'];

/** De quanto em quanto tempo reconsultar enquanto o app está aberto. */
const INTERVALO_MS = 60_000;

/**
 * Quantos pedidos estão esperando a marca agir.
 *
 * Existe porque hoje a marca só descobre que vendeu se abrir o app e for
 * até a aba de Pedidos por conta própria. Um pedido feito à noite podia
 * ficar parado até alguém lembrar de conferir, enquanto o comprador espera
 * sem resposta.
 *
 * Isto NÃO é notificação push: o app não tem expo-notifications, e push de
 * verdade exige build nativa e um servidor para disparar. É o aviso dentro
 * do app — que é o que dá para entregar por atualização OTA, e que é de
 * qualquer forma o lugar onde o número precisa aparecer depois que o push
 * existir.
 *
 * Reconsulta de um em um minuto e também toda vez que o app volta do
 * segundo plano. Esse segundo caso é o que mais importa no celular: a
 * pessoa larga o telefone, volta meia hora depois, e o número já está
 * certo quando a tela acende.
 */
export function useVendasPendentes() {
  const [quantidade, setQuantidade] = useState(0);
  // Guarda o id da marca para não repetir a busca do dono a cada consulta:
  // ela é a parte cara, e não muda enquanto a sessão for a mesma.
  const marcaIdRef = useRef<string | null>(null);

  const consultar = useCallback(async () => {
    if (!marcaIdRef.current) {
      const { marca } = await buscarMarcaAtual('id');
      if (!marca) return;
      marcaIdRef.current = marca.id;
    }

    // head: true pede só a contagem, sem trazer as linhas — a tela de
    // Pedidos já carrega os dados completos quando é aberta.
    const { count, error } = await supabase
      .from('orders')
      .select('id', { count: 'exact', head: true })
      .eq('brand_id', marcaIdRef.current)
      .in('status', AGUARDANDO);

    // Erro não zera o contador: na queda de rede, zerar faria o aviso
    // sumir e a marca concluir que não há nada esperando por ela.
    if (!error && typeof count === 'number') setQuantidade(count);
  }, []);

  useEffect(() => {
    void consultar();

    const timer = setInterval(() => void consultar(), INTERVALO_MS);
    const sub = AppState.addEventListener('change', (estado) => {
      if (estado === 'active') void consultar();
    });

    return () => {
      clearInterval(timer);
      sub.remove();
    };
  }, [consultar]);

  return { quantidade, recarregar: consultar };
}
