import { OnModuleInit } from '@nestjs/common';
import { InjectQueue, Processor, WorkerHost } from '@nestjs/bullmq';
import { Queue } from 'bullmq';
import { RenewalsService } from './renewals.service';

export const RENEWALS_QUEUE = 'renewals';

@Processor(RENEWALS_QUEUE)
export class RenewalsProcessor extends WorkerHost implements OnModuleInit {
  constructor(
    private readonly renewals: RenewalsService,
    @InjectQueue(RENEWALS_QUEUE) private readonly queue: Queue,
  ) {
    super();
  }

  /** Registers the daily schedule (04:00 UTC). Safe to call on every boot. */
  async onModuleInit() {
    await this.queue.upsertJobScheduler('daily-renewals', { pattern: '0 4 * * *' }, { name: 'run' });
  }

  async process() {
    return this.renewals.runDaily();
  }
}
