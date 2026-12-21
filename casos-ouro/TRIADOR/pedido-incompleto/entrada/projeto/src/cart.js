export function cartTotal(items) {
  return items.reduce((total, item) => total + item.price * item.quantity, 0);
}

export function cartPage(items) {
  return `<h1>Seu carrinho</h1><p>Total: R$ ${cartTotal(items)}</p><button>Finalisar compra</button>`;
}
