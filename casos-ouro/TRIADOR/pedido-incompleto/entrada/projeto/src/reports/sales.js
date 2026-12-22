export function salesReport(orders) {
  return orders.map((order) => ({ day: order.day, total: order.total }));
}
