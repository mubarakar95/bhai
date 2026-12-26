// Checks a purchase that Apple signed (StoreKit 2, "JWS").
// https://developer.apple.com/documentation/appstoreserverapi/jwstransaction
import 'reflect-metadata'; // Needed by @peculiar/x509, and must come first.
import { X509Certificate } from '@peculiar/x509';

// SHA-256 of the certificate "Apple Root CA - G3" from https://www.apple.com/certificateauthority/
export const APPLE_ROOT = '63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179';

// Marks that Apple puts on the certificates it signs purchases with, and on nothing else.
const SIGNER_MARK = '1.2.840.113635.100.6.11.1';
const ISSUER_MARK = '1.2.840.113635.100.6.2.1';

export type Purchase = {
  transactionId: string;
  productId: string;
  bundleId: string;
  environment: string;
  purchaseDate: number;
  signedDate: number;
  revocationDate?: number;
  appAccountToken?: string;
  price?: number;
  currency?: string;
  quantity?: number;
};

const bytes = (base64: string) =>
  Uint8Array.from(atob(base64.replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0));
const json = (base64: string) => JSON.parse(new TextDecoder().decode(bytes(base64)));
const hex = (data: ArrayBuffer) =>
  [...new Uint8Array(data)].map((b) => b.toString(16).padStart(2, '0')).join('');

/** The purchase, or null when Apple did not sign it. */
export async function readPurchase(signed: string, root = APPLE_ROOT): Promise<Purchase | null> {
  try {
    const parts = signed.split('.');
    if (parts.length !== 3) return null;
    const [head, body, signature] = parts;
    const { alg, x5c } = json(head);
    if (alg !== 'ES256' || !Array.isArray(x5c) || x5c.length !== 3) return null;

    const [signer, issuer, top] = x5c.map((c: string) => new X509Certificate(bytes(c)));
    if (hex(await crypto.subtle.digest('SHA-256', top.rawData)) !== root) return null;
    if (!signer.getExtension(SIGNER_MARK) || !issuer.getExtension(ISSUER_MARK)) return null;

    // Old purchases are restored years later, so the certificates count on the day of signing.
    const purchase: Purchase = json(body);
    const date = new Date(purchase.signedDate);
    if (!(await issuer.verify({ publicKey: top.publicKey, date }))) return null;
    if (!(await signer.verify({ publicKey: issuer.publicKey, date }))) return null;

    const key = await crypto.subtle.importKey(
      'spki', signer.publicKey.rawData, { name: 'ECDSA', namedCurve: 'P-256' }, false, ['verify']);
    const good = await crypto.subtle.verify(
      { name: 'ECDSA', hash: 'SHA-256' }, key, bytes(signature), new TextEncoder().encode(`${head}.${body}`));
    return good ? purchase : null;
  } catch (e) {
    console.error('Purchase not readable', e instanceof Error ? e.message : e);
    return null;
  }
}
