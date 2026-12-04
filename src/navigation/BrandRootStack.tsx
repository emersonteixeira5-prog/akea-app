import { createNativeStackNavigator } from '@react-navigation/native-stack';
import type { NativeStackNavigationProp } from '@react-navigation/native-stack';
import { BrandTabs } from '@/navigation/BrandTabs';
import { GerenciarProducaoScreen } from '@/screens/brand/GerenciarProducaoScreen';

export type BrandRootStackParamList = {
  BrandTabs: undefined;
  GerenciarProducao: { orderId: string };
};

/** Ver a nota em UserRootNavigation. */
export type BrandRootNavigation = NativeStackNavigationProp<BrandRootStackParamList>;

const Stack = createNativeStackNavigator<BrandRootStackParamList>();

export function BrandRootStack() {
  return (
    <Stack.Navigator screenOptions={{ headerShown: false }}>
      <Stack.Screen name="BrandTabs" component={BrandTabs} />
      <Stack.Screen name="GerenciarProducao" component={GerenciarProducaoScreen} />
    </Stack.Navigator>
  );
}
