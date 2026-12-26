// Switches Premium on after a purchase in the iPhone app. The app sends the purchase as Apple
// signed it; nothing else the app says is believed.
//
// Answers 200 with {result} when the purchase is dealt with, and the app then closes it:
//   on             Premium is on
//   ended          this purchase was used before and its time is over
//   refunded       Apple gave the money back
//   other_account  it was bought for another Bhai App account, which has the Premium now
// 422 means the purchase is not good. Any other answer means: try again later.
import { createClient } from '@supabase/supabase-js';
import { readPurchase } from './apple.ts';

// The newer keys come as JSON, {"default": "..."}. Older projects have only the second kind.
function key(newer: string, older: string): string {
  const keys = JSON.parse(Deno.env.get(newer) || '{}');
  return keys.default ?? Deno.env.get(older)!;
}

const SERVER = Deno.env.get('SUPABASE_URL')!;
const PUBLIC_KEY = key('SUPABASE_PUBLISHABLE_KEYS', 'SUPABASE_ANON_KEY');
const SECRET_KEY = key('SUPABASE_SECRET_KEYS', 'SUPABASE_SERVICE_ROLE_KEY');
const NO_SESSION = { auth: { persistSession: false, autoRefreshToken: false } };

const BUNDLE_ID = 'com.mubaraktech.bhaiapp';

// The same list is in lib/core/services/apple_purchases.dart.
const PLANS: Record<string, string> = {
  'com.mubaraktech.bhaiapp.premium.1year': 'plan_699',
  'com.mubaraktech.bhaiapp.premium.2years': 'plan_1299',
  'com.mubaraktech.bhaiapp.premium.3years': 'plan_1899',
};

const reply = (status: number, body: Record<string, string>) => Response.json(body, { status });

Deno.serve(async (req) => {
  if (req.method !== 'POST') return reply(405, { error: 'Not allowed.' });

  const token = (req.headers.get('Authorization') ?? '').replace(/^Bearer /, '');
  const { data: { user }, error: userError } =
    await createClient(SERVER, PUBLIC_KEY, NO_SESSION).auth.getUser(token);
  if (!user) return reply(userError?.status === 500 ? 500 : 401, { error: 'Not signed in.' });

  const body = await req.json().catch(() => null);
  const purchase = typeof body?.transaction === 'string'
    // The test certificate can only be set by whoever runs the function.
    ? await readPurchase(body.transaction, Deno.env.get('APPLE_ROOT_FOR_TESTS'))
    : null;
  const plan = purchase && PLANS[purchase.productId];
  if (!plan || purchase.bundleId !== BUNDLE_ID || (purchase.quantity ?? 1) !== 1 ||
      !['Production', 'Sandbox'].includes(purchase.environment)) {
    console.error('Purchase refused', purchase?.transactionId, purchase?.productId, purchase?.environment);
    return reply(422, { error: 'This purchase could not be checked.' });
  }
  if (purchase.revocationDate) return reply(200, { result: 'refunded' });

  // The app puts the buyer's account into the purchase before Apple signs it. That account gets
  // the plan, whoever is signed in on the phone now.
  const owner = purchase.appAccountToken?.toLowerCase() ?? user.id;
  const rupees = (purchase.currency ?? 'INR') === 'INR';
  const { data, error } = await createClient(SERVER, SECRET_KEY, NO_SESSION).rpc('record_apple_purchase', {
    p_owner_id: owner,
    p_plan_id: plan,
    p_transaction_id: purchase.transactionId,
    p_paid_at: new Date(purchase.purchaseDate).toISOString(),
    // Apple's reviewers and TestFlight buy without paying.
    p_test: purchase.environment === 'Sandbox',
    // Bills are in rupees. What was paid in other money is noted on them.
    p_amount: rupees && purchase.price ? purchase.price / 1000 : null,
    p_note: rupees ? null : `${purchase.currency} ${(purchase.price ?? 0) / 1000}`,
  });
  if (error) {
    console.error('Purchase not recorded', purchase.transactionId, error.code, error.message);
    return error.code === 'P0002'
      ? reply(422, { error: 'The account this was bought for no longer exists.' })
      : reply(500, { error: 'Something went wrong. Please try again.' });
  }
  return reply(200, { result: owner === user.id ? data : 'other_account' });
});
