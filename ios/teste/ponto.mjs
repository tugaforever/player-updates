import { createHash } from 'node:crypto';
// Ponto de encontro do Player: guarda, para cada aparelho, o último estado cifrado. O servidor não tem a chave.
const CORS = { 'access-control-allow-origin': '*', 'cache-control': 'no-store' };
const diz = (c, o) => new Response(o ? JSON.stringify(o) : '', { status: c, headers: { ...CORS, 'content-type': 'application/json' } });
export async function trata(pedido, guarda, permitida) {
  if (pedido.method === 'OPTIONS') return new Response(null, { status: 204, headers: { ...CORS, 'access-control-allow-methods': 'POST', 'access-control-allow-headers': 'content-type', 'access-control-max-age': '86400' } });
  if (pedido.method !== 'POST') return diz(405);
  const texto = await pedido.text(); if (texto.length > 40000) return diz(413);
  let o; try { o = JSON.parse(texto); } catch { return diz(400); }
  if (!/^[0-9a-f]{32}$/.test(o?.s || '') || !permitida || createHash('sha256').update(o.s).digest('hex') !== permitida) return diz(403);
  if (o.de !== 'pc' && o.de !== 'ios') return diz(400);
  const outro = o.de === 'pc' ? 'ios' : 'pc', q = Date.now();
  if (o.d !== undefined && (typeof o.d !== 'string' || !/^[A-Za-z0-9+/=]{20,36000}$/.test(o.d))) return diz(400);
  const [, x] = await Promise.all([o.d ? guarda.poe(o.de, { d: o.d, q }) : null, guarda.le(outro)]);
  return diz(200, { t: Date.now(), q: o.d ? q : undefined, o: x || null });
}
