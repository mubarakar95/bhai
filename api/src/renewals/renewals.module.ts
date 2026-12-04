import { Module } from '@nestjs/common';
import { BullModule } from '@nestjs/bullmq';
import { BillingModule } from '../billing/billing.module';
import { RenewalsProcessor, RENEWALS_QUEUE } from './renewals.processor';
import { LogRenewalNotifier, RENEWAL_NOTIFIER, RenewalsService } from './renewals.service';

@Module({
  imports: [BillingModule, BullModule.registerQueue({ name: RENEWALS_QUEUE })],
  providers: [RenewalsService, RenewalsProcessor, { provide: RENEWAL_NOTIFIER, useClass: LogRenewalNotifier }],
})
export class RenewalsModule {}
