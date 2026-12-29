export type Service = {
  id: string;
  month?: string;
  tax?: number | null;
  kind: 'one_time' | 'extra';
  label: string;
  day: string | null;
  visit: string | null;
  amount: number | null;
  paid: string | null;
  done: boolean;
  closed: boolean;
  removed: boolean;
  timePending: boolean;
  quote: string;
  version: string;
  staff: string | null;
  labor: number | null;
  expenses: { id: string; label: string; amount: number; linked: boolean }[] | null;
  candidates: { id: string; time: string; approved: boolean }[] | null;
};
export type ServiceList = {
  services: Service[];
  today: string;
  site: string | null;
  lead: string | null;
  commercial: boolean;
  walked: boolean;
};
export function serviceState(
  s: Pick<Service, 'day' | 'visit' | 'done' | 'paid' | 'amount' | 'removed'>,
  today: string,
) {
  if (!s.visit || !s.day || s.removed) return 'review';
  if (s.done) return s.amount === null ? 'done' : s.paid ? 'closed' : 'pending';
  return s.day > today ? 'scheduled' : 'due';
}
export function serviceMargin(s: Service) {
  if (s.amount === null || s.labor === null || !s.expenses) return null;
  const costs = s.expenses.reduce((sum, e) => sum + (e.linked ? e.amount : 0), 0);
  return { costs, margin: s.amount - (s.tax ?? 0) - s.labor - costs };
}

export function servicePercentages({
  profit,
  staff,
  expenses,
}: {
  profit: number;
  staff: number;
  expenses: number;
}) {
  const net = profit + staff + expenses;
  return net > 0
    ? { margin: Math.round((100 * profit) / net), staffShare: Math.round((100 * staff) / net) }
    : null;
}
