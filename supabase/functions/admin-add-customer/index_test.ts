// Runs the function against a pretend Supabase that knows one admin and one existing email.
const created: Record<string, unknown>[] = [];
const fake = Deno.serve({ port: 0, onListen: () => {} }, async (req) => {
  const path = new URL(req.url).pathname;
  const token = req.headers.get('Authorization');
  if (path === '/rest/v1/rpc/is_panel_admin') {
    if (token === 'Bearer admin') return Response.json(true);
    if (token === 'Bearer owner') return Response.json(false);
    if (token === 'Bearer broken') return Response.json({ code: 'XX000', message: 'down' }, { status: 500 });
    return Response.json({ code: 'PGRST301', message: 'JWT expired' }, { status: 401 });
  }
  if (path === '/auth/v1/admin/users' && token === 'Bearer secret') {
    const user = await req.json();
    if (user.email === 'taken@example.com') {
      return Response.json({ code: 422, error_code: 'email_exists', msg: 'exists' }, { status: 422 });
    }
    created.push(user);
    return Response.json({ id: 'new-id', email: user.email });
  }
  return Response.json({ message: 'unexpected call' }, { status: 500 });
});

Deno.env.set('SUPABASE_URL', `http://localhost:${fake.addr.port}`);
Deno.env.set('SUPABASE_PUBLISHABLE_KEYS', '{"default":"public"}');
Deno.env.set('SUPABASE_SECRET_KEYS', '');
Deno.env.set('SUPABASE_SERVICE_ROLE_KEY', 'secret');

let handler: (req: Request) => Promise<Response>;
const realServe = Deno.serve;
// deno-lint-ignore no-explicit-any
(Deno as any).serve = (h: typeof handler) => { handler = h; };
await import('./index.ts');
Deno.serve = realServe;

const good = { name: ' Test Owner ', mobile: '+91 98765 43210', email: 'New@Example.com', business: 'Test PG', password: 'bhai12345678' };

async function send(token: string | null, body: unknown = good, method = 'POST') {
  const res = await handler(new Request('http://x/', {
    method,
    headers: token ? { Authorization: `Bearer ${token}` } : {},
    body: method === 'POST' ? JSON.stringify(body) : undefined,
  }));
  return { status: res.status, cors: res.headers.get('Access-Control-Allow-Origin'), body: method === 'POST' ? await res.json() : await res.text() };
}

function equal(actual: unknown, expected: unknown) {
  if (JSON.stringify(actual) !== JSON.stringify(expected)) {
    throw new Error(`got ${JSON.stringify(actual)}, expected ${JSON.stringify(expected)}`);
  }
}

Deno.test({ name: 'admin-add-customer', sanitizeOps: false, sanitizeResources: false }, async (t) => {
  await t.step('only a panel admin gets in', async () => {
    equal((await send(null)).status, 401);
    equal((await send('expired')).status, 401);
    equal((await send('owner')).status, 403);
    equal((await send('broken')).status, 500);
    equal(created.length, 0);
  });
  await t.step('bad details are refused', async () => {
    for (const bad of [{ name: ' ' }, { mobile: '12345' }, { mobile: '1234567890' }, { email: 'nope' }, { password: 'short' }, { name: 5 }]) {
      equal((await send('admin', { ...good, ...bad })).status, 400);
    }
    equal((await send('admin', null)).status, 400);
    equal(created.length, 0);
  });
  await t.step('an email that is already used is explained', async () => {
    const res = await send('admin', { ...good, email: 'taken@example.com' });
    equal([res.status, res.body.error.includes('already an account')], [409, true]);
  });
  await t.step('the account is made with tidy details', async () => {
    const res = await send('admin');
    equal([res.status, res.cors, res.body], [200, '*', { id: 'new-id' }]);
    equal(created, [{
      email: 'new@example.com', password: 'bhai12345678', email_confirm: true,
      user_metadata: { full_name: 'Test Owner', business_name: 'Test PG', mobile_no: '9876543210' },
    }]);
  });
  await t.step('browsers may call it', async () => equal((await send(null, null, 'OPTIONS')).cors, '*'));
  await fake.shutdown();
});
