import { Inject, Injectable, Logger } from '@nestjs/common';
import { BILLING_REPOSITORY, BillingRepository, OwnerRow } from '../billing/billing.types';

/** Delivery channel for reminders. Swap the implementation (email, WhatsApp, push) without touching the logic. */
export interface RenewalNotifier {
  sendExpiryReminder(owner: OwnerRow, daysLeft: number): Promise<void>;
}
export const RENEWAL_NOTIFIER = Symbol('RENEWAL_NOTIFIER');

@Injectable()
export class LogRenewalNotifier implements RenewalNotifier {
  private readonly logger = new Logger('RenewalNotifier');
  async sendExpiryReminder(owner: OwnerRow, daysLeft: number): Promise<void> {
    this.logger.log(`Reminder: owner ${owner.id} plan ends in ${daysLeft} day(s)`);
  }
}

export const REMINDER_DAYS = [7, 1] as const;

@Injectable()
export class RenewalsService {
  constructor(
    @Inject(BILLING_REPOSITORY) private readonly repo: BillingRepository,
    @Inject(RENEWAL_NOTIFIER) private readonly notifier: RenewalNotifier,
  ) {}

  /** Runs once a day: downgrade lapsed plans, remind owners 7 and 1 days before expiry. */
  async runDaily(now: Date = new Date()): Promise<{ downgraded: number; reminded: number }> {
    const downgraded = await this.repo.downgradeExpired(now);
    let reminded = 0;
    for (const days of REMINDER_DAYS) {
      const owners = await this.repo.listOwnersExpiringIn(days, now);
      for (const owner of owners) {
        await this.notifier.sendExpiryReminder(owner, days);
        reminded += 1;
      }
    }
    return { downgraded, reminded };
  }
}
