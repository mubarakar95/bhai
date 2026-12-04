import { Injectable } from '@nestjs/common';
import { ActivationResult, BillingRepository, OrderRow, OwnerRow } from '../billing/billing.types';
import { SupabaseService } from './supabase.service';

const OWNER_COLUMNS = 'id, full_name, email, mobile_no, subscription_plan, plan_expires_at';

function dayBoundsUtc(now: Date, daysAhead: number): { from: string; to: string } {
  const start = Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() + daysAhead);
  return { from: new Date(start).toISOString(), to: new Date(start + 86_400_000).toISOString() };
}

@Injectable()
export class SupabaseBillingRepository implements BillingRepository {
  constructor(private readonly supabase: SupabaseService) {}

  private get db() {
    return this.supabase.client;
  }

  async getOwner(ownerId: string): Promise<OwnerRow | null> {
    const { data, error } = await this.db.from('owners').select(OWNER_COLUMNS).eq('id', ownerId).maybeSingle();
    if (error) throw error;
    return data as OwnerRow | null;
  }

  async insertOrder(order: Omit<OrderRow, 'created_at' | 'paid_at' | 'cf_payment_id'>): Promise<void> {
    const { error } = await this.db.from('billing_orders').insert(order);
    if (error) throw error;
  }

  async getOrder(orderId: string): Promise<OrderRow | null> {
    const { data, error } = await this.db.from('billing_orders').select('*').eq('id', orderId).maybeSingle();
    if (error) throw error;
    return data as OrderRow | null;
  }

  async listOrders(ownerId: string): Promise<OrderRow[]> {
    const { data, error } = await this.db
      .from('billing_orders')
      .select('*')
      .eq('owner_id', ownerId)
      .order('created_at', { ascending: false });
    if (error) throw error;
    return (data ?? []) as OrderRow[];
  }

  async activateOrder(args: { orderId: string; cfPaymentId: string; paidAmount: number }): Promise<ActivationResult> {
    const { data, error } = await this.db.rpc('billing_activate_order', {
      p_order_id: args.orderId,
      p_cf_payment_id: args.cfPaymentId,
      p_paid_amount: args.paidAmount,
    });
    if (error) throw error;
    const row = (Array.isArray(data) ? data[0] : data) as { activated: boolean; plan_expires_at: string | null };
    return { activated: row.activated, planExpiresAt: row.plan_expires_at };
  }

  async markOrderFailed(orderId: string): Promise<void> {
    const { error } = await this.db
      .from('billing_orders')
      .update({ status: 'failed' })
      .eq('id', orderId)
      .eq('status', 'created'); // never overwrite a paid order
    if (error) throw error;
  }

  async listOwnersExpiringIn(days: number, now: Date): Promise<OwnerRow[]> {
    const { from, to } = dayBoundsUtc(now, days);
    const { data, error } = await this.db
      .from('owners')
      .select(OWNER_COLUMNS)
      .neq('subscription_plan', 'free')
      .gte('plan_expires_at', from)
      .lt('plan_expires_at', to);
    if (error) throw error;
    return (data ?? []) as OwnerRow[];
  }

  async downgradeExpired(now: Date): Promise<number> {
    const { data, error } = await this.db
      .from('owners')
      .update({ subscription_plan: 'free' })
      .neq('subscription_plan', 'free')
      .lt('plan_expires_at', now.toISOString())
      .select('id');
    if (error) throw error;
    return data?.length ?? 0;
  }
}
