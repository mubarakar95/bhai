import { OwnerRow } from '../billing/billing.types';
import { FakeBillingRepository } from '../../test/fakes';
import { RenewalNotifier, RenewalsService } from './renewals.service';

class RecordingNotifier implements RenewalNotifier {
  sent: Array<{ id: string; daysLeft: number }> = [];
  async sendExpiryReminder(owner: OwnerRow, daysLeft: number) {
    this.sent.push({ id: owner.id, daysLeft });
  }
}

function owner(id: string, plan: string, expires: string | null): OwnerRow {
  return { id, full_name: id, email: `${id}@t.dev`, mobile_no: '1', subscription_plan: plan, plan_expires_at: expires };
}

describe('RenewalsService.runDaily', () => {
  const now = new Date('2026-12-04T04:00:00Z');

  it('downgrades lapsed plans, reminds at 7 and 1 days, and leaves everyone else alone', async () => {
    const repo = new FakeBillingRepository(() => now);
    repo.owners.clear();
    repo.owners.set('lapsed', owner('lapsed', 'plan_699', '2026-12-03T10:00:00Z'));
    repo.owners.set('in7', owner('in7', 'plan_699', '2026-12-11T10:00:00Z'));
    repo.owners.set('in1', owner('in1', 'plan_1299', '2026-12-05T23:00:00Z'));
    repo.owners.set('in30', owner('in30', 'plan_1899', '2027-01-03T10:00:00Z'));
    repo.owners.set('legacyPaid', owner('legacyPaid', 'plan_699', null)); // paid before expiry tracking existed
    repo.owners.set('free', owner('free', 'free', null));

    const notifier = new RecordingNotifier();
    const result = await new RenewalsService(repo, notifier).runDaily(now);

    expect(result).toEqual({ downgraded: 1, reminded: 2 });
    expect(repo.owners.get('lapsed')!.subscription_plan).toBe('free');
    expect(repo.owners.get('legacyPaid')!.subscription_plan).toBe('plan_699');
    expect(notifier.sent).toEqual([
      { id: 'in7', daysLeft: 7 },
      { id: 'in1', daysLeft: 1 },
    ]);
  });
});
