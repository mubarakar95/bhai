// Makes a sign-in account for a customer, for the payments and bills panel (admin/).
//
// Only the server may make accounts for other people, so the panel cannot do it by itself.
// Nobody but a panel admin gets past step 1. Works while sign-ups are closed in the app,
// and sends no email.
import { createClient } from '@supabase/supabase-js';
import { corsHeaders } from '@supabase/supabase-js/cors';

// The newer keys come as JSON, {"default": "..."}. Older projects have only the second kind.
function key(newer: string, older: string): string {
  const keys = JSON.parse(Deno.env.get(newer) || '{}');
  return keys.default ?? Deno.env.get(older)!;
}

const SERVER = Deno.env.get('SUPABASE_URL')!;
const PUBLIC_KEY = key('SUPABASE_PUBLISHABLE_KEYS', 'SUPABASE_ANON_KEY');
const SECRET_KEY = key('SUPABASE_SECRET_KEYS', 'SUPABASE_SERVICE_ROLE_KEY');
const NO_SESSION = { auth: { persistSession: false, autoRefreshToken: false } };

const reply = (status: number, body: Record<string, string>) =>
  Response.json(body, { status, headers: corsHeaders });

const text = (value: unknown) => (typeof value === 'string' ? value.trim() : '');

// The app keeps ten digits, without +91 or a leading 0.
const tenDigits = (value: unknown) =>
  text(value).replace(/\D/g, '').replace(/^(?:91|0)(?=\d{10}$)/, '');

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return reply(405, { error: 'Not allowed.' });

  // 1. The database checks who is asking, with their own sign-in.
  const authorization = req.headers.get('Authorization') ?? '';
  const caller = createClient(SERVER, PUBLIC_KEY, { ...NO_SESSION, global: { headers: { Authorization: authorization } } });
  const { data: isAdmin, error: checkError, status } = await caller.rpc('is_panel_admin');
  if (checkError && status !== 401 && status !== 403) {
    console.error('Admin check failed', checkError.code);
    return reply(500, { error: 'Something went wrong. No account was made. Please try again.' });
  }
  if (checkError) return reply(401, { error: 'You have been signed out. Please sign in again.' });
  if (isAdmin !== true) return reply(403, { error: 'This account cannot use the panel.' });

  // 2. The details.
  const body = await req.json().catch(() => null);
  const name = text(body?.name);
  const business = text(body?.business);
  const mobile = tenDigits(body?.mobile);
  const email = text(body?.email).toLowerCase();
  const password = typeof body?.password === 'string' ? body.password : '';
  if (!name || name.length > 100) return reply(400, { error: 'Please type their name.' });
  if (business.length > 100) return reply(400, { error: 'The business name is too long.' });
  if (!/^[6-9]\d{9}$/.test(mobile)) return reply(400, { error: 'Please check the phone number. It should have 10 digits.' });
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return reply(400, { error: 'Please check the email address.' });
  if (password.length < 8 || password.length > 72) return reply(400, { error: 'The password needs at least 8 letters or numbers.' });

  // 3. The account. The database makes their owner row from these details, on the free plan.
  const admin = createClient(SERVER, SECRET_KEY, NO_SESSION);
  const { data, error } = await admin.auth.admin.createUser({
    email,
    password,
    email_confirm: true,
    user_metadata: { full_name: name, business_name: business, mobile_no: mobile },
  });
  if (error) {
    if (error.code === 'email_exists') return reply(409, { error: 'There is already an account with this email. Look for them in People.' });
    if (error.code === 'weak_password') return reply(400, { error: 'This password is too easy to guess. Please use another one.' });
    if (error.code === 'email_address_invalid' || error.code === 'validation_failed') return reply(400, { error: 'Please check the email address.' });
    console.error('Account not made', error.code, error.status);
    return reply(500, { error: 'Something went wrong. Look for them in People before you try again.' });
  }
  return reply(200, { id: data.user.id });
});
