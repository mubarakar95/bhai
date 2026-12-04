import {
  Body,
  Controller,
  Get,
  Headers,
  HttpCode,
  Param,
  Post,
  Req,
  UseGuards,
  RawBodyRequest,
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { IsString } from 'class-validator';
import { Request } from 'express';
import { SupabaseAuthGuard } from '../auth/supabase-auth.guard';
import { BillingService } from './billing.service';

class CreateOrderDto {
  @IsString()
  planId: string;
}

@ApiTags('billing')
@Controller('billing')
export class BillingController {
  constructor(private readonly billing: BillingService) {}

  @Get('plans')
  plans() {
    return this.billing.listPlans();
  }

  @ApiBearerAuth()
  @UseGuards(SupabaseAuthGuard)
  @Post('orders')
  createOrder(@Req() req: Request & { user: { id: string } }, @Body() dto: CreateOrderDto) {
    return this.billing.createOrder(req.user.id, dto.planId);
  }

  @ApiBearerAuth()
  @UseGuards(SupabaseAuthGuard)
  @Get('orders')
  listOrders(@Req() req: Request & { user: { id: string } }) {
    return this.billing.listOrders(req.user.id);
  }

  @ApiBearerAuth()
  @UseGuards(SupabaseAuthGuard)
  @Get('orders/:id')
  getOrder(@Req() req: Request & { user: { id: string } }, @Param('id') id: string) {
    return this.billing.getOrderForOwner(req.user.id, id);
  }

  /** Called by Cashfree, not by the app. Authenticated by signature, not by JWT. */
  @Post('webhooks/cashfree')
  @HttpCode(200)
  async cashfreeWebhook(
    @Req() req: RawBodyRequest<Request>,
    @Headers('x-webhook-signature') signature?: string,
    @Headers('x-webhook-timestamp') timestamp?: string,
  ) {
    const outcome = await this.billing.handleCashfreeWebhook(req.rawBody, signature, timestamp);
    return { status: outcome };
  }
}
