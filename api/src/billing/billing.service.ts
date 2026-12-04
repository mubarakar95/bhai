import { randomUUID } from 'crypto';
import {
  BadRequestException,
  ForbiddenException,
  Inject,
  Injectable,
  Logger,
  NotFoundException,
  UnauthorizedException,
} from '@nestjs/common';
import { APP_CONFIG, AppConfig } from '../config';
import { PLANS, findPlan } from '../plans/plans';
import { BILLING_REPOSITORY, BillingRepository, OrderRow } from './billing.types';
import { CashfreeClient } from './cashfree.client';

export interface CreatedOrder {
  orderId: string;
  paymentSessionId: string;
  amountInr: number;
  planId: string;
}

export type WebhookOutcome = 'activated' | 'duplicate' | 'ignored';

interface CashfreeWebhookBody {
  type?: string;
  data?: {
    order?: { order_id?: string; order_amount?: number };
    payment?: { cf_payment_id?: string | number; payment_status?: string; payment_amount?: number };
  };
}

@Injectable()
export class BillingService {
  private readonly logger = new Logger(BillingService.name);

  constructor(
    @Inject(BILLING_REPOSITORY) private readonly repo: BillingRepository,
    private readonly cashfree: CashfreeClient,
    @Inject(APP_CONFIG) private readonly config: AppConfig,
  ) {}

  listPlans() {
    return PLANS;
  }

  /** The price always comes from the server-side catalogue, never from the caller. */
  async createOrder(ownerId: string, planId: string): Promise<CreatedOrder> {
    const plan = findPlan(planId);
    if (!plan) throw new BadRequestException(`Unknown plan "${planId}"`);

    const owner = await this.repo.getOwner(ownerId);
    if (!owner) throw new NotFoundException('Owner profile not found');

    const orderId = `bhai_${randomUUID().replace(/-/g, '').slice(0, 24)}`;
    // Persist first, so a webhook can never arrive for an order we do not know.
    await this.repo.insertOrder({
      id: orderId,
      owner_id: ownerId,
      plan_id: plan.id,
      amount_inr: plan.priceInr,
      duration_years: plan.durationYears,
      status: 'created',
    });

    try {
      const cf = await this.cashfree.createOrder({
        orderId,
        amountInr: plan.priceInr,
        customerId: ownerId,
        customerPhone: owner.mobile_no,
        customerEmail: owner.email,
        customerName: owner.full_name,
        returnUrl: `${this.config.portalUrl}/billing/return?order_id={order_id}`,
        notifyUrl: `${this.config.publicApiUrl}/billing/webhooks/cashfree`,
      });
      if (!cf.payment_session_id) throw new Error('Cashfree returned no payment_session_id');
      return { orderId, paymentSessionId: cf.payment_session_id, amountInr: plan.priceInr, planId: plan.id };
    } catch (err) {
      await this.repo.markOrderFailed(orderId);
      this.logger.error(`Order ${orderId} could not be created at Cashfree: ${(err as Error).message}`);
      throw err;
    }
  }

  listOrders(ownerId: string): Promise<OrderRow[]> {
    return this.repo.listOrders(ownerId);
  }

  async getOrderForOwner(ownerId: string, orderId: string): Promise<OrderRow> {
    const order = await this.repo.getOrder(orderId);
    if (!order) throw new NotFoundException('Order not found');
    if (order.owner_id !== ownerId) throw new ForbiddenException();
    return order;
  }

  async handleCashfreeWebhook(
    rawBody: Buffer | undefined,
    signature: string | undefined,
    timestamp: string | undefined,
  ): Promise<WebhookOutcome> {
    if (!rawBody || !this.cashfree.verifyWebhookSignature(rawBody, signature, timestamp)) {
      throw new UnauthorizedException('Invalid webhook signature');
    }

    const body = JSON.parse(rawBody.toString('utf8')) as CashfreeWebhookBody;
    const orderId = body.data?.order?.order_id;
    if (!orderId) return 'ignored';

    if (body.type === 'PAYMENT_FAILED_WEBHOOK') {
      await this.repo.markOrderFailed(orderId);
      return 'ignored';
    }
    if (body.type !== 'PAYMENT_SUCCESS_WEBHOOK' || body.data?.payment?.payment_status !== 'SUCCESS') {
      return 'ignored';
    }

    const order = await this.repo.getOrder(orderId);
    if (!order) {
      this.logger.warn(`Signed webhook for unknown order ${orderId}`);
      return 'ignored';
    }
    if (order.status === 'paid') return 'duplicate';

    // Do not trust the webhook body alone: confirm with Cashfree directly and
    // check the amount against what we stored when the order was created.
    const confirmed = await this.cashfree.getOrder(orderId);
    const webhookAmount = body.data?.payment?.payment_amount;
    if (
      confirmed.order_status !== 'PAID' ||
      Number(confirmed.order_amount) !== Number(order.amount_inr) ||
      (webhookAmount !== undefined && Number(webhookAmount) !== Number(order.amount_inr))
    ) {
      this.logger.error(`Order ${orderId} failed confirmation (status=${confirmed.order_status}); not activating`);
      return 'ignored';
    }

    const cfPaymentId = String(body.data?.payment?.cf_payment_id ?? '');
    if (!cfPaymentId) return 'ignored';

    const result = await this.repo.activateOrder({
      orderId,
      cfPaymentId,
      paidAmount: Number(order.amount_inr),
    });
    return result.activated ? 'activated' : 'duplicate';
  }
}
