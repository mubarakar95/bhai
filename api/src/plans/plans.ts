/**
 * Server-side plan catalogue. Prices live here (never trusted from the client),
 * and must match lib/core/models/subscription_plan.dart in the Flutter app.
 */
export interface Plan {
  id: string;
  name: string;
  priceInr: number;
  durationYears: number;
}

export const PLANS: readonly Plan[] = [
  { id: 'plan_699', name: 'Pro Plan (1 Year)', priceInr: 699, durationYears: 1 },
  { id: 'plan_1299', name: 'Pro Plan (2 Years)', priceInr: 1299, durationYears: 2 },
  { id: 'plan_1899', name: 'Pro Plan (3 Years)', priceInr: 1899, durationYears: 3 },
];

export function findPlan(planId: string): Plan | undefined {
  return PLANS.find((p) => p.id === planId);
}
