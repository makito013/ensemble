export function stockReport(products) {
  return products.map((product) => ({ name: product.name, left: product.stock, total: product.stock * product.cost }));
}
