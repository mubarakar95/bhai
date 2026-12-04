import { BadRequestException, UnauthorizedException } from '@nestjs/common';
import { FakeBillingRepository, StubCashfree, sign, successWebhook, testConfig } from '../../test/fakes';
import { BillingService } from './billing.service';

function setup(now = new Date('2026-12-04T10:00:00Z')) {
  const repo = new FakeBillingRepository(() => now);
  const cashfree = new StubCashfree(repo);
  const service = new BillingService(repo, cashfree, testConfig);
  return { repo, cashfree, service };
}

async function webhook(service: BillingService, body: string, opts: { signature?: string; timestamp?: string } = {}) {
  const timestamp = opts.timestamp ?? '1700000000000';
  return service.handleCashfreeWebhook(Buffer.from(body), opts.signature ?? sign(body, timestamp), timestamp);
}

describe('BillingService.createOrder', () => {
  it('prices the order from the server catalogue and returns the payment session', async () => {
    const { service, repo, cashfree } = setup();
    const created = await service.createOrder('owner-1', 'plan_1299');

    expect(created.amountInr).toBe(1299);
    expect(created.paymentSessionId).toBe('session_abc');
    expect(cashfree.createCalls[0].amountInr).toBe(1299);
    expect(cashfree.createCalls[0].customerPhone).toBe('9999999999');
    expect(cashfree.createCalls[0].notifyUrl).toBe('https://api.test/billing/webhooks/cashfree');
    expect(cashfree.createCalls[0].returnUrl).toContain('{order_id}');
    expect((await repo.getOrder(created.orderId))?.status).toBe('created');
  });

  it('rejects unknown plans, including the free plan', async () => {
    const { service } = setup();
    await expect(service.createOrder('owner-1', 'free')).rejects.toBeInstanceOf(BadRequestException);
    await expect(service.createOrder('owner-1', 'plan_1')).rejects.toBeInstanceOf(BadRequestException);
  });

  it('marks the order failed when Cashfree is unavailable', async () => {
    const { service, repo, cashfree } = setup();
    cashfree.failCreate = true;
    await expect(service.createOrder('owner-1', 'plan_699')).rejects.toThrow('Cashfree down');
    const [order] = [...repo.orders.values()];
    expect(order.status).toBe('failed');
  });
});

describe('BillingService.handleCashfreeWebhook', () => {
  it('rejects a webhook with a bad signature and changes nothing', async () => {
    const { service, repo } = setup();
    const { orderId } = await service.createOrder('owner-1', 'plan_699');
    const body = successWebhook(orderId, 699);

    await expect(webhook(service, body, { signature: 'forged' })).rejects.toBeInstanceOf(UnauthorizedException);
    expect((await repo.getOrder(orderId))?.status).toBe('created');
    expect(repo.owners.get('owner-1')?.subscription_plan).toBe('free');
  });

  it('rejects a body that was altered after signing', async () => {
    const { service } = setup();
    const { orderId } = await service.createOrder('owner-1', 'plan_699');
    const signed = successWebhook(orderId, 699);
    const tampered = successWebhook(orderId, 1);
    await expect(
      service.handleCashfreeWebhook(Buffer.from(tampered), sign(signed), '1700000000000'),
    ).rejects.toBeInstanceOf(UnauthorizedException);
  });

  it('activates the plan on a verified success webhook', async () => {
    const { service, repo } = setup();
    const { orderId } = await service.createOrder('owner-1', 'plan_1299');

    expect(await webhook(service, successWebhook(orderId, 1299))).toBe('activated');

    const owner = repo.owners.get('owner-1')!;
    expect(owner.subscription_plan).toBe('plan_1299');
    expect(owner.plan_expires_at).toBe('2028-12-04T10:00:00.000Z');
    expect((await repo.getOrder(orderId))?.status).toBe('paid');
  });

  it('is idempotent: a duplicate delivery does not extend the plan again', async () => {
    const { service, repo } = setup();
    const { orderId } = await service.createOrder('owner-1', 'plan_699');
    const body = successWebhook(orderId, 699);

    expect(await webhook(service, body)).toBe('activated');
    const expiryAfterFirst = repo.owners.get('owner-1')!.plan_expires_at;
    expect(await webhook(service, body)).toBe('duplicate');
    expect(repo.owners.get('owner-1')!.plan_expires_at).toBe(expiryAfterFirst);
  });

  it('stacks a renewal on top of the remaining time', async () => {
    const { service, repo } = setup();
    const first = await service.createOrder('owner-1', 'plan_699');
    await webhook(service, successWebhook(first.orderId, 699, '1'));
    const second = await service.createOrder('owner-1', 'plan_699');
    await webhook(service, successWebhook(second.orderId, 699, '2'));

    expect(repo.owners.get('owner-1')!.plan_expires_at).toBe('2028-12-04T10:00:00.000Z');
  });

  it('does not activate when Cashfree says the order is not PAID', async () => {
    const { service, repo, cashfree } = setup();
    const { orderId } = await service.createOrder('owner-1', 'plan_699');
    cashfree.orderStatus = 'ACTIVE';

    expect(await webhook(service, successWebhook(orderId, 699))).toBe('ignored');
    expect(repo.owners.get('owner-1')?.subscription_plan).toBe('free');
  });

  it('does not activate when the confirmed amount differs from the stored price', async () => {
    const { service, repo, cashfree } = setup();
    const { orderId } = await service.createOrder('owner-1', 'plan_1899');
    cashfree.amountOverride = 1;

    expect(await webhook(service, successWebhook(orderId, 1899))).toBe('ignored');
    expect(repo.owners.get('owner-1')?.subscription_plan).toBe('free');
  });

  it('does not activate when the webhook amount differs from the stored price', async () => {
    const { service, repo } = setup();
    const { orderId } = await service.createOrder('owner-1', 'plan_1899');

    expect(await webhook(service, successWebhook(orderId, 1))).toBe('ignored');
    expect(repo.owners.get('owner-1')?.subscription_plan).toBe('free');
  });

  it('ignores a signed webhook for an order it never created', async () => {
    const { service } = setup();
    expect(await webhook(service, successWebhook('bhai_unknown', 699))).toBe('ignored');
  });

  it('marks the order failed on a failed-payment webhook but never a paid order', async () => {
    const { service, repo } = setup();
    const failedOrder = await service.createOrder('owner-1', 'plan_699');
    const failedBody = JSON.stringify({
      type: 'PAYMENT_FAILED_WEBHOOK',
      data: { order: { order_id: failedOrder.orderId }, payment: { payment_status: 'FAILED' } },
    });
    await webhook(service, failedBody);
    expect((await repo.getOrder(failedOrder.orderId))?.status).toBe('failed');

    const paidOrder = await service.createOrder('owner-1', 'plan_699');
    await webhook(service, successWebhook(paidOrder.orderId, 699));
    await webhook(
      service,
      JSON.stringify({
        type: 'PAYMENT_FAILED_WEBHOOK',
        data: { order: { order_id: paidOrder.orderId }, payment: { payment_status: 'FAILED' } },
      }),
    );
    expect((await repo.getOrder(paidOrder.orderId))?.status).toBe('paid');
  });
});
