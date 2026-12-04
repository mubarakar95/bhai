import { INestApplication, ValidationPipe } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import request from 'supertest';
import { SupabaseAuthGuard } from '../src/auth/supabase-auth.guard';
import { BillingController } from '../src/billing/billing.controller';
import { BillingService } from '../src/billing/billing.service';
import { BILLING_REPOSITORY } from '../src/billing/billing.types';
import { CashfreeClient } from '../src/billing/cashfree.client';
import { APP_CONFIG } from '../src/config';
import { FakeBillingRepository, StubCashfree, sign, successWebhook, testConfig } from './fakes';

describe('Billing HTTP API', () => {
  let app: INestApplication;
  let repo: FakeBillingRepository;

  beforeEach(async () => {
    repo = new FakeBillingRepository();
    const cashfree = new StubCashfree(repo);
    const moduleRef = await Test.createTestingModule({
      controllers: [BillingController],
      providers: [
        BillingService,
        { provide: BILLING_REPOSITORY, useValue: repo },
        { provide: CashfreeClient, useValue: cashfree },
        { provide: APP_CONFIG, useValue: testConfig },
      ],
    })
      // Auth is tested separately; here the bearer token "owner-1" stands for that user.
      .overrideGuard(SupabaseAuthGuard)
      .useValue({
        canActivate: (ctx: any) => {
          const req = ctx.switchToHttp().getRequest();
          const token = (req.headers.authorization ?? '').replace('Bearer ', '');
          if (!token) return false;
          req.user = { id: token };
          return true;
        },
      })
      .compile();

    app = moduleRef.createNestApplication({ rawBody: true });
    app.useGlobalPipes(new ValidationPipe({ whitelist: true }));
    await app.init();
  });

  afterEach(() => app.close());

  it('GET /billing/plans is public and lists the three paid plans', async () => {
    const res = await request(app.getHttpServer()).get('/billing/plans').expect(200);
    expect(res.body.map((p: any) => p.id)).toEqual(['plan_699', 'plan_1299', 'plan_1899']);
  });

  it('POST /billing/orders needs a token and ignores any price the client sends', async () => {
    await request(app.getHttpServer()).post('/billing/orders').send({ planId: 'plan_699' }).expect(403);

    const res = await request(app.getHttpServer())
      .post('/billing/orders')
      .set('Authorization', 'Bearer owner-1')
      .send({ planId: 'plan_699', amount: 1 })
      .expect(201);
    expect(res.body.amountInr).toBe(699);
    expect(res.body.paymentSessionId).toBe('session_abc');
  });

  it('POST /billing/orders rejects a missing planId', async () => {
    await request(app.getHttpServer()).post('/billing/orders').set('Authorization', 'Bearer owner-1').send({}).expect(400);
  });

  it('webhook: forged signature gets 401 and the plan stays free', async () => {
    const order = await request(app.getHttpServer())
      .post('/billing/orders')
      .set('Authorization', 'Bearer owner-1')
      .send({ planId: 'plan_699' });
    const body = successWebhook(order.body.orderId, 699);

    await request(app.getHttpServer())
      .post('/billing/webhooks/cashfree')
      .set('content-type', 'application/json')
      .set('x-webhook-timestamp', '1700000000000')
      .set('x-webhook-signature', 'forged')
      .send(body)
      .expect(401);
    expect(repo.owners.get('owner-1')?.subscription_plan).toBe('free');
  });

  it('webhook: a correctly signed raw body activates the plan, a replay does not', async () => {
    const order = await request(app.getHttpServer())
      .post('/billing/orders')
      .set('Authorization', 'Bearer owner-1')
      .send({ planId: 'plan_1299' });
    const body = successWebhook(order.body.orderId, 1299);
    const send = () =>
      request(app.getHttpServer())
        .post('/billing/webhooks/cashfree')
        .set('content-type', 'application/json')
        .set('x-webhook-timestamp', '1700000000000')
        .set('x-webhook-signature', sign(body))
        .send(body);

    expect((await send().expect(200)).body).toEqual({ status: 'activated' });
    expect((await send().expect(200)).body).toEqual({ status: 'duplicate' });
    expect(repo.owners.get('owner-1')?.subscription_plan).toBe('plan_1299');
  });

  it("GET /billing/orders/:id will not show another owner's order", async () => {
    const order = await request(app.getHttpServer())
      .post('/billing/orders')
      .set('Authorization', 'Bearer owner-1')
      .send({ planId: 'plan_699' });
    await request(app.getHttpServer())
      .get(`/billing/orders/${order.body.orderId}`)
      .set('Authorization', 'Bearer someone-else')
      .expect(403);
    await request(app.getHttpServer())
      .get(`/billing/orders/${order.body.orderId}`)
      .set('Authorization', 'Bearer owner-1')
      .expect(200);
  });
});
