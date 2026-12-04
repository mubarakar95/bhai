import { Module } from '@nestjs/common';
import { SupabaseAuthGuard } from '../auth/supabase-auth.guard';
import { BILLING_REPOSITORY } from './billing.types';
import { SupabaseBillingRepository } from '../supabase/supabase-billing.repository';
import { SupabaseService } from '../supabase/supabase.service';
import { BillingController } from './billing.controller';
import { BillingService } from './billing.service';
import { CashfreeClient } from './cashfree.client';

@Module({
  controllers: [BillingController],
  providers: [
    BillingService,
    CashfreeClient,
    SupabaseService,
    SupabaseAuthGuard,
    { provide: BILLING_REPOSITORY, useClass: SupabaseBillingRepository },
    SupabaseBillingRepository,
  ],
  exports: [BILLING_REPOSITORY],
})
export class BillingModule {}
