import { createHmac, timingSafeEqual } from 'crypto';
import { Inject, Injectable } from '@nestjs/common';
import { APP_CONFIG, AppConfig } from '../config';

export interface CashfreeOrder {
  order_id: string;
  order_status: 'ACTIVE' | 'PAID' | 'EXPIRED' | 'TERMINATED' | 'TERMINATION_REQUESTED';
  order_amount: number;
  order_currency: string;
  payment_session_id?: string;
}

export interface CreateCashfreeOrderInput {
  orderId: string;
  amountInr: number;
  customerId: string;
  customerPhone: string;
  customerEmail?: string;
  customerName?: string;
  returnUrl: string;
  notifyUrl: string;
}

/** Thin wrapper over Cashfree's REST API (no SDK, so it is easy to mock). */
@Injectable()
export class CashfreeClient {
  constructor(@Inject(APP_CONFIG) private readonly config: AppConfig) {}

  private get baseUrl(): string {
    return this.config.cashfreeEnv === 'production'
      ? 'https://api.cashfree.com/pg'
      : 'https://sandbox.cashfree.com/pg';
  }

  private headers(idempotencyKey?: string): Record<string, string> {
    return {
      'content-type': 'application/json',
      'x-api-version': this.config.cashfreeApiVersion,
      'x-client-id': this.config.cashfreeClientId,
      'x-client-secret': this.config.cashfreeClientSecret,
      ...(idempotencyKey ? { 'x-idempotency-key': idempotencyKey } : {}),
    };
  }

  async createOrder(input: CreateCashfreeOrderInput): Promise<CashfreeOrder> {
    const res = await fetch(`${this.baseUrl}/orders`, {
      method: 'POST',
      headers: this.headers(input.orderId),
      body: JSON.stringify({
        order_id: input.orderId,
        order_amount: input.amountInr,
        order_currency: 'INR',
        customer_details: {
          customer_id: input.customerId,
          customer_phone: input.customerPhone,
          ...(input.customerEmail ? { customer_email: input.customerEmail } : {}),
          ...(input.customerName ? { customer_name: input.customerName } : {}),
        },
        order_meta: { return_url: input.returnUrl, notify_url: input.notifyUrl },
      }),
    });
    if (!res.ok) throw new Error(`Cashfree create order failed: HTTP ${res.status}`);
    return (await res.json()) as CashfreeOrder;
  }

  async getOrder(orderId: string): Promise<CashfreeOrder> {
    const res = await fetch(`${this.baseUrl}/orders/${encodeURIComponent(orderId)}`, {
      headers: this.headers(),
    });
    if (!res.ok) throw new Error(`Cashfree get order failed: HTTP ${res.status}`);
    return (await res.json()) as CashfreeOrder;
  }

  /**
   * Cashfree signs `timestamp + rawBody` with HMAC-SHA256 using the client
   * secret and sends the Base64 digest in x-webhook-signature. The raw bytes
   * must be used: re-serialising parsed JSON changes the signature.
   */
  verifyWebhookSignature(rawBody: Buffer | string, signature: string | undefined, timestamp: string | undefined): boolean {
    if (!signature || !timestamp) return false;
    const expected = createHmac('sha256', this.config.cashfreeClientSecret)
      .update(timestamp)
      .update(rawBody)
      .digest('base64');
    const a = Buffer.from(expected);
    const b = Buffer.from(signature);
    return a.length === b.length && timingSafeEqual(a, b);
  }
}
