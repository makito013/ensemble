import { cartTotal } from './cart.js';

export async function charge(items, card, gateway) {
  const amount = cartTotal(items);
  return gateway.charge({ amount, card });
}
