import { createHmac } from 'crypto';
import { AppConfig } from '../src/config';
import {
  ActivationResult,
  BillingRepository,
  OrderRow,
  OwnerRow,
} from '../src/billing/billing.types';
import { CashfreeClient, CashfreeOrder, CreateCashfreeOrderInput } from '../src/billing/cashfree.client';

export const TEST_SECRET = 'test_client_secret';

export const testConfig: AppConfig = {
  port: 3000,
  publicApiUrl: 'https://api.test',
  portalUrl: 'https://portal.test',
  supabaseUrl: 'https://x.supabase.co',
  supabaseServiceRoleKey: 'service',
  cashfreeEnv: 'sandbox',
  cashfreeClientId: 'id',
  cashfreeClientSecret: TEST_SECRET,
  cashfreeApiVersion: '2026-01-01',
  redisUrl: 'redis://localhost:6379',
  corsOrigins: [],
};

export function sign(body: string, timestamp = '1700000000000', secret = TEST_SECRET): string {
  return createHmac('sha256', secret).update(timestamp + body).digest('base64');
}

export function successWebhook(orderId: string, amount: number, cfPaymentId = '9001'): string {
  return JSON.stringify({
    type: 'PAYMENT_SUCCESS_WEBHOOK',
    data: {
      order: { order_id: orderId, order_amount: amount },
      payment: { cf_payment_id: cfPaymentId, payment_status: 'SUCCESS', payment_amount: amount },
    },
  });
}

/** In-memory stand-in that mirrors the semantics of billing_activate_order. */
export class FakeBillingRepository implements BillingRepository {
  owners = new Map<string, OwnerRow>();
  orders = new Map<string, OrderRow>();

  constructor(private readonly now: () => Date = () => new Date()) {
    this.owners.set('owner-1', {
      id: 'owner-1',
      full_name: 'Test Owner',
      email: 'owner@test.dev',
      mobile_no: '9999999999',
      subscription_plan: 'free',
      plan_expires_at: null,
    });
  }

  async getOwner(id: string) {
    return this.owners.get(id) ?? null;
  }
  async insertOrder(o: Omit<OrderRow, 'created_at' | 'paid_at' | 'cf_payment_id'>) {
    this.orders.set(o.id, { ...o, cf_payment_id: null, created_at: this.now().toISOString(), paid_at: null });
  }
  async getOrder(id: string) {
    return this.orders.get(id) ?? null;
  }
  async listOrders(ownerId: string) {
    return [...this.orders.values()].filter((o) => o.owner_id === ownerId);
  }
  async activateOrder(a: { orderId: string; cfPaymentId: string; paidAmount: number }): Promise<ActivationResult> {
    const order = this.orders.get(a.orderId);
    if (!order) throw new Error('Unknown order');
    const owner = this.owners.get(order.owner_id)!;
    if (order.status === 'paid') return { activated: false, planExpiresAt: owner.plan_expires_at };
    if (order.status !== 'created') throw new Error('cannot activate');
    if (Number(order.amount_inr) !== a.paidAmount) throw new Error('Amount mismatch');
    order.status = 'paid';
    order.cf_payment_id = a.cfPaymentId;
    order.paid_at = this.now().toISOString();
    const base = Math.max(owner.plan_expires_at ? Date.parse(owner.plan_expires_at) : 0, this.now().getTime());
    const expiry = new Date(base);
    expiry.setUTCFullYear(expiry.getUTCFullYear() + order.duration_years);
    owner.subscription_plan = order.plan_id;
    owner.plan_expires_at = expiry.toISOString();
    return { activated: true, planExpiresAt: owner.plan_expires_at };
  }
  async markOrderFailed(id: string) {
    const o = this.orders.get(id);
    if (o && o.status === 'created') o.status = 'failed';
  }
  async listOwnersExpiringIn(days: number, now: Date) {
    const start = Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() + days);
    return [...this.owners.values()].filter((o) => {
      if (o.subscription_plan === 'free' || !o.plan_expires_at) return false;
      const t = Date.parse(o.plan_expires_at);
      return t >= start && t < start + 86_400_000;
    });
  }
  async downgradeExpired(now: Date) {
    let n = 0;
    for (const o of this.owners.values()) {
      if (o.subscription_plan !== 'free' && o.plan_expires_at && Date.parse(o.plan_expires_at) < now.getTime()) {
        o.subscription_plan = 'free';
        n += 1;
      }
    }
    return n;
  }
}

/**
 * Real CashfreeClient (so signature verification is the production code) with the
 * two network calls replaced by scriptable stubs.
 */
export class StubCashfree extends CashfreeClient {
  createCalls: CreateCashfreeOrderInput[] = [];
  failCreate = false;
  orderStatus: CashfreeOrder['order_status'] = 'PAID';
  amountOverride?: number;

  constructor(private readonly repo: FakeBillingRepository) {
    super(testConfig);
  }

  async createOrder(input: CreateCashfreeOrderInput): Promise<CashfreeOrder> {
    if (this.failCreate) throw new Error('Cashfree down');
    this.createCalls.push(input);
    return {
      order_id: input.orderId,
      order_status: 'ACTIVE',
      order_amount: input.amountInr,
      order_currency: 'INR',
      payment_session_id: 'session_abc',
    };
  }

  async getOrder(orderId: string): Promise<CashfreeOrder> {
    const stored = await this.repo.getOrder(orderId);
    return {
      order_id: orderId,
      order_status: this.orderStatus,
      order_amount: this.amountOverride ?? Number(stored?.amount_inr ?? 0),
      order_currency: 'INR',
    };
  }
}
