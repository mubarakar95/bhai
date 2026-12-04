import { Inject, Injectable } from '@nestjs/common';
import { SupabaseClient, createClient } from '@supabase/supabase-js';
import { APP_CONFIG, AppConfig } from '../config';

@Injectable()
export class SupabaseService {
  readonly client: SupabaseClient;

  constructor(@Inject(APP_CONFIG) config: AppConfig) {
    // Service-role client: bypasses RLS. Only ever used on the server.
    this.client = createClient(config.supabaseUrl, config.supabaseServiceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
  }

  /** Returns the user id for a valid access token, otherwise null. */
  async verifyAccessToken(token: string): Promise<string | null> {
    const { data, error } = await this.client.auth.getUser(token);
    return error || !data.user ? null : data.user.id;
  }
}
