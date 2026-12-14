import { useEffect } from 'react';
import { StatusBar } from 'expo-status-bar';
import { RootNavigator } from '@/navigation/RootNavigator';
import { CartProvider } from '@/contexts/CartContext';
import { loadLanguage } from '@/i18n';
import { View } from 'react-native';
import { AvisoAmbiente } from '@/components/AvisoAmbiente';

export default function App() {
  useEffect(() => { loadLanguage(); }, []);

  return (
    <CartProvider>
      <StatusBar style="dark" />
      {/* A faixa fica FORA do NavigationContainer para aparecer em toda
          tela, inclusive login e onboarding — e nao sumir numa
          navegacao. Em producao ela nao renderiza nada. */}
      <View style={{ flex: 1 }}>
        <AvisoAmbiente />
        <RootNavigator />
      </View>
    </CartProvider>
  );
}