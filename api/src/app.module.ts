import { Global, Module } from '@nestjs/common';
import { BullModule } from '@nestjs/bullmq';
import { BillingModule } from './billing/billing.module';
import { APP_CONFIG, loadConfig } from './config';
import { HealthController } from './health.controller';
import { RenewalsModule } from './renewals/renewals.module';

const config = loadConfig();

@Global()
@Module({
  providers: [{ provide: APP_CONFIG, useValue: config }],
  exports: [APP_CONFIG],
})
class ConfigModule {}

@Module({
  imports: [
    ConfigModule,
    BullModule.forRoot({ connection: { url: config.redisUrl } }),
    BillingModule,
    RenewalsModule,
  ],
  controllers: [HealthController],
})
export class AppModule {}
