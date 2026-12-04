import { CanActivate, ExecutionContext, Injectable, UnauthorizedException } from '@nestjs/common';
import { SupabaseService } from '../supabase/supabase.service';

/** Accepts the owner's Supabase access token as `Authorization: Bearer <jwt>`. */
@Injectable()
export class SupabaseAuthGuard implements CanActivate {
  constructor(private readonly supabase: SupabaseService) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const req = context.switchToHttp().getRequest();
    const header: string | undefined = req.headers['authorization'];
    const token = header?.startsWith('Bearer ') ? header.slice(7) : undefined;
    if (!token) throw new UnauthorizedException('Missing bearer token');
    const userId = await this.supabase.verifyAccessToken(token);
    if (!userId) throw new UnauthorizedException('Invalid or expired token');
    req.user = { id: userId };
    return true;
  }
}
