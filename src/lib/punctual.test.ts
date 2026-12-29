import { servicePercentages, serviceState, serviceMargin, type Service } from './punctual';

const visit = { day: '2026-12-28', visit: 'v', done: false, removed: false, amount: 350, paid: null };
const today = '2026-12-29';
test('D-359: la fecha no archiva. La realización y el pago son independientes', () => {
  expect(serviceState(visit, today)).toBe('due');
  expect(serviceState({ ...visit, day: '2026-12-30', paid: today }, today)).toBe('scheduled');
  expect(serviceState({ ...visit, done: true }, today)).toBe('pending');
  expect(serviceState({ ...visit, done: true, paid: today }, today)).toBe('closed');
  expect(serviceState({ ...visit, done: true, paid: today, removed: true }, today)).toBe('review');
  expect(serviceState({ ...visit, visit: null }, today)).toBe('review');
  expect(serviceState({ ...visit, amount: null, done: true }, today)).toBe('done');
});
test('solo descuenta gastos vinculados y no calcula con permisos insuficientes', () => {
  const s = {
    ...visit,
    labor: 120,
    expenses: [
      { amount: 30, linked: true },
      { amount: 110, linked: false },
    ],
  } as unknown as Service;
  expect(serviceMargin(s)).toEqual({ costs: 30, margin: 200 });
  expect(serviceMargin({ ...s, labor: null })).toBeNull();
  expect(serviceMargin({ ...s, expenses: null })).toBeNull();
});
test('D-360: margen sin impuesto y personal sobre la misma base', () => {
  expect(servicePercentages({ profit: 615.7, staff: 160, expenses: 24.3 })).toEqual({
    margin: 77,
    staffShare: 20,
  });
  expect(servicePercentages({ profit: -100, staff: 100, expenses: 0 })).toBeNull();
  expect(
    serviceMargin({ amount: 848, tax: 48, labor: 160, expenses: [] } as unknown as Service)?.margin,
  ).toBe(640);
});
