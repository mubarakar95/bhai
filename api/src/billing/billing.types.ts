export type OrderStatus = 'created' | 'paid' | 'failed';

export interface OwnerRow {
  id: string;
  full_name: string;
  email: string;
  mobile_no: string;
  subscription_plan: string;
  plan_expires_at: string | null;
}

export interface OrderRow {
  id: string; // Cashfree order id
  owner_id: string;
  plan_id: string;
  amount_inr: number;
  duration_years: number;
  status: OrderStatus;
  cf_payment_id: string | null;
  created_at: string;
  paid_at: string | null;
}

export interface ActivationResult {
  /** false when the order was already paid (duplicate webhook) */
  activated: boolean;
  planExpiresAt: string | null;
}

/**
 * Persistence boundary. The Supabase implementation calls the
 * billing_activate_order SQL function so that "mark paid + extend plan"
 * happens in one transaction; tests use an in-memory fake.
 */
export interface BillingRepository {
  getOwner(ownerId: string): Promise<OwnerRow | null>;
  insertOrder(order: Omit<OrderRow, 'created_at' | 'paid_at' | 'cf_payment_id'>): Promise<void>;
  getOrder(orderId: string): Promise<OrderRow | null>;
  listOrders(ownerId: string): Promise<OrderRow[]>;
  activateOrder(args: { orderId: string; cfPaymentId: string; paidAmount: number }): Promise<ActivationResult>;
  markOrderFailed(orderId: string): Promise<void>;
  /** Owners whose plan ends exactly `days` calendar days from `now` (UTC). */
  listOwnersExpiringIn(days: number, now: Date): Promise<OwnerRow[]>;
  /** Moves owners with an elapsed plan back to the free tier. Returns how many. */
  downgradeExpired(now: Date): Promise<number>;
}

export const BILLING_REPOSITORY = Symbol('BILLING_REPOSITORY');
