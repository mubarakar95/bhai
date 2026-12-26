// Runs the function against a pretend Supabase and purchases signed by a pretend Apple.
import 'reflect-metadata';
import * as x509 from '@peculiar/x509';

type Call = Record<string, unknown>;
const recorded: Call[] = [];
let answer: () => Response = () => Response.json('on');
const OWNER = '00000000-0000-0000-0000-00000000000b';
const fake = Deno.serve({ port: 0, onListen: () => {} }, async (req) => {
  const path = new URL(req.url).pathname;
  const token = req.headers.get('Authorization');
  if (path === '/auth/v1/user') {
    return token === 'Bearer owner'
      ? Response.json({ id: OWNER, aud: 'authenticated' })
      : Response.json({ code: 403, error_code: 'bad_jwt', msg: 'bad' }, { status: 403 });
  }
  if (path === '/rest/v1/rpc/record_apple_purchase' && token === 'Bearer secret') {
    recorded.push(await req.json());
    return answer();
  }
  return Response.json({ message: 'unexpected call' }, { status: 500 });
});

const day = 24 * 60 * 60 * 1000;
const P384 = { name: 'ECDSA', namedCurve: 'P-384', hash: 'SHA-384' };
const P256 = { name: 'ECDSA', namedCurve: 'P-256', hash: 'SHA-256' };
const mark = (oid: string) => new x509.Extension(oid, false, new Uint8Array([5, 0]));

async function pretendApple(marks = true) {
  const make = (a: typeof P384) => crypto.subtle.generateKey(a, true, ['sign', 'verify']) as Promise<CryptoKeyPair>;
  const [root, issuer, signer] = [await make(P384), await make(P384), await make(P256)];
  const dates = { notBefore: new Date(Date.now() - 100 * day), notAfter: new Date(Date.now() - day) };
  const signingAlgorithm = { name: 'ECDSA', hash: 'SHA-384' };
  const top = await x509.X509CertificateGenerator.createSelfSigned(
    { name: 'CN=Root', keys: root, signingAlgorithm, ...dates });
  const middle = await x509.X509CertificateGenerator.create({
    subject: 'CN=Issuer', issuer: 'CN=Root', publicKey: issuer.publicKey, signingKey: root.privateKey,
    signingAlgorithm, ...dates, extensions: marks ? [mark('1.2.840.113635.100.6.2.1')] : [],
  });
  const leaf = await x509.X509CertificateGenerator.create({
    subject: 'CN=Signer', issuer: 'CN=Issuer', publicKey: signer.publicKey, signingKey: issuer.privateKey,
    signingAlgorithm, ...dates, extensions: marks ? [mark('1.2.840.113635.100.6.11.1')] : [],
  });
  const base64 = (d: Uint8Array | ArrayBuffer) => btoa(String.fromCharCode(...new Uint8Array(d as ArrayBuffer)));
  const url = (s: string) => s.replace(/\+/g, '-').replace(/\//g, '_').replace(/=/g, '');
  const text = (o: unknown) => url(base64(new TextEncoder().encode(JSON.stringify(o))));
  const x5c = [leaf, middle, top].map((c) => base64(c.rawData));
  return {
    x5c,
    root: [...new Uint8Array(await crypto.subtle.digest('SHA-256', top.rawData))]
      .map((b) => b.toString(16).padStart(2, '0')).join(''),
    async sign(purchase: unknown, chain = x5c) {
      const data = `${text({ alg: 'ES256', x5c: chain })}.${text(purchase)}`;
      const s = await crypto.subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, signer.privateKey, new TextEncoder().encode(data));
      return `${data}.${url(base64(s))}`;
    },
  };
}

const apple = await pretendApple();
Deno.env.set('SUPABASE_URL', `http://localhost:${fake.addr.port}`);
Deno.env.set('SUPABASE_PUBLISHABLE_KEYS', '{"default":"public"}');
Deno.env.set('SUPABASE_SECRET_KEYS', '');
Deno.env.set('SUPABASE_SERVICE_ROLE_KEY', 'secret');
Deno.env.set('APPLE_ROOT_FOR_TESTS', apple.root);

let handler: (req: Request) => Promise<Response>;
const realServe = Deno.serve;
// deno-lint-ignore no-explicit-any
(Deno as any).serve = (h: typeof handler) => { handler = h; };
await import('./index.ts');
Deno.serve = realServe;

const good = {
  transactionId: '2000001', productId: 'com.mubaraktech.bhaiapp.premium.2years',
  bundleId: 'com.mubaraktech.bhaiapp', environment: 'Production', type: 'Non-Renewing Subscription',
  purchaseDate: Date.UTC(2027, 0, 5), signedDate: Date.now() - 2 * day, quantity: 1,
  appAccountToken: OWNER.toUpperCase(), price: 2049000, currency: 'INR',
};

async function send(transaction: unknown, token = 'owner') {
  const res = await handler(new Request('http://x/', {
    method: 'POST', headers: { Authorization: `Bearer ${token}` }, body: JSON.stringify({ transaction }),
  }));
  return [res.status, (await res.json()).result];
}

function equal(actual: unknown, expected: unknown) {
  if (JSON.stringify(actual) !== JSON.stringify(expected)) {
    throw new Error(`got ${JSON.stringify(actual)}, expected ${JSON.stringify(expected)}`);
  }
}

Deno.test({ name: 'apple-purchase', sanitizeOps: false, sanitizeResources: false }, async (t) => {
  await t.step('only signed-in owners get in', async () => equal(await send(await apple.sign(good), 'x'), [401, undefined]));
  await t.step('anything Apple did not sign is refused', async () => {
    const signed = await apple.sign(good);
    const [head, , signature] = signed.split('.');
    const richer = btoa(JSON.stringify({ ...good, productId: 'com.mubaraktech.bhaiapp.premium.3years' })).replace(/=/g, '');
    const other = await pretendApple();
    const unmarked = await pretendApple(false);
    Deno.env.set('APPLE_ROOT_FOR_TESTS', unmarked.root);
    equal(await send(await unmarked.sign(good)), [422, undefined]);
    Deno.env.set('APPLE_ROOT_FOR_TESTS', apple.root);
    for (const bad of [
      null, '', 'a.b.c', `${head}.${richer}.${signature}`,
      await other.sign(good), await other.sign(good, apple.x5c),
      // Apple's real root at the end of somebody else's chain.
      await other.sign(good, [other.x5c[0], other.x5c[1], apple.x5c[2]]),
      await other.sign(good, [other.x5c[0], apple.x5c[1], apple.x5c[2]]),
      await apple.sign({ ...good, signedDate: Date.now() }), // after the certificates ended
    ]) equal(await send(bad), [422, undefined]);
  });
  await t.step('other apps, unknown plans and test purchases made in Xcode are refused', async () => {
    for (const bad of [{ bundleId: 'com.other' }, { productId: 'x' }, { environment: 'Xcode' }, { quantity: 2 }]) {
      equal(await send(await apple.sign({ ...good, ...bad })), [422, undefined]);
    }
    equal(recorded, []);
  });
  await t.step('a refunded purchase gives nothing', async () => {
    equal(await send(await apple.sign({ ...good, revocationDate: Date.now() })), [200, 'refunded']);
    equal(recorded, []);
  });
  await t.step('a good purchase is recorded for its buyer', async () => {
    equal(await send(await apple.sign(good)), [200, 'on']);
    equal(recorded.pop(), {
      p_owner_id: OWNER, p_plan_id: 'plan_1299', p_transaction_id: '2000001',
      p_paid_at: '2027-01-05T00:00:00.000Z', p_test: false, p_amount: 2049, p_note: null,
    });
  });
  await t.step('test purchases and other money are marked', async () => {
    equal(await send(await apple.sign({ ...good, environment: 'Sandbox', price: 9990, currency: 'USD', appAccountToken: undefined })), [200, 'on']);
    const call = recorded.pop()!;
    equal([call.p_owner_id, call.p_test, call.p_amount, call.p_note], [OWNER, true, null, 'USD 9.99']);
  });
  await t.step('a purchase made for another account goes to that account', async () => {
    const other = '00000000-0000-0000-0000-00000000000c';
    equal(await send(await apple.sign({ ...good, appAccountToken: other })), [200, 'other_account']);
    equal(recorded.pop()!.p_owner_id, other);
  });
  await t.step('problems on the server are told apart', async () => {
    answer = () => Response.json({ code: '57014', message: 'timeout' }, { status: 500 });
    equal(await send(await apple.sign(good)), [500, undefined]);
    answer = () => Response.json({ code: 'P0002', message: 'gone' }, { status: 400 });
    equal(await send(await apple.sign(good)), [422, undefined]);
  });
  await fake.shutdown();
});
