import { createNativeStackNavigator } from '@react-navigation/native-stack';
import type { NativeStackNavigationProp } from '@react-navigation/native-stack';
import { BrandTabs } from '@/navigation/BrandTabs';
import { GerenciarProducaoScreen } from '@/screens/brand/GerenciarProducaoScreen';
import { TermosScreen } from '@/screens/user/TermosScreen';
import { AjudaScreen } from '@/screens/user/AjudaScreen';

export type BrandRootStackParamList = {
  BrandTabs: undefined;
  GerenciarProducao: { orderId: string };
  Termos: undefined;
  Ajuda: undefined;
};

/** Ver a nota em UserRootNavigation. */
export type BrandRootNavigation = NativeStackNavigationProp<BrandRootStackParamList>;

const Stack = createNativeStackNavigator<BrandRootStackParamList>();

export function BrandRootStack() {
  return (
    <Stack.Navigator screenOptions={{ headerShown: false }}>
      <Stack.Screen name="BrandTabs" component={BrandTabs} />
      <Stack.Screen name="GerenciarProducao" component={GerenciarProducaoScreen} />
      <Stack.Screen name="Termos" component={TermosScreen} />
      <Stack.Screen name="Ajuda" component={AjudaScreen} />
    </Stack.Navigator>
  );
}
