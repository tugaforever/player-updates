// Encontra o iPhone na rede de casa e fala com ele. A ligação sai sempre do PC, por isso não é preciso abrir nada na firewall.
const net = require('net'), os = require('os'), C = require('crypto');
const PORTA = 47615, MAX = 64 * 1048576;
const hkdf = (k, sal, info) => Buffer.from(C.hkdfSync('sha256', k, sal, Buffer.from(info), 32)), hmac = (k, ...p) => C.createHmac('sha256', k).update(Buffer.concat(p.map(x => Buffer.from(x)))).digest();
// As chaves X25519 viajam só com os 32 bytes; o cabeçalho é sempre o mesmo.
const CAB = Buffer.from('302a300506032b656e032100', 'hex');

class Fio {
  constructor(s) { this.s = s; this.b = []; this.n = 0; this.espera = null; this.entra = 0n; this.sai = 0n; s.on('data', d => { this.b.push(d); this.n += d.length; this.ve(); }); s.on('close', () => this.cai()); s.on('error', () => this.cai()); }
  cai() { this.morto = true; const e = this.espera; this.espera = null; e?.no(new Error('caiu')); }
  ve() { if (!this.espera || this.n < 4) return; if (this.b.length > 1 && this.b[0].length < 4) this.b = [Buffer.concat(this.b)]; const t = this.b[0].readUInt32BE(0); if (t > MAX) return this.s.destroy(); if (this.n < 4 + t) return; const x = Buffer.concat(this.b), r = x.subarray(4, 4 + t), f = x.subarray(4 + t); this.b = f.length ? [f] : []; this.n = f.length; const e = this.espera; this.espera = null; e.ok(r); }
  troca(b, ms = 45000) { return new Promise((ok, no) => { if (this.morto) return no(new Error('caiu')); const t = setTimeout(() => { this.espera = null; this.s.destroy(); no(new Error('tempo')); }, ms); this.espera = { ok: r => { clearTimeout(t); ok(r); }, no: e => { clearTimeout(t); no(e); } }; const h = Buffer.alloc(4); h.writeUInt32BE(b.length); this.s.write(h); this.s.write(b); this.ve(); }); }
  async json(o, ms) { return JSON.parse((await this.troca(Buffer.from(JSON.stringify(o)), ms)).toString('utf8')); }
  junto(l, n) { const b = Buffer.alloc(9); b[0] = l; b.writeBigUInt64BE(n, 1); return b; }
  async cifra(texto) {
    const iv = C.randomBytes(12), c = C.createCipheriv('aes-256-gcm', this.k, iv); c.setAAD(this.junto(1, this.sai++)); const x = Buffer.concat([iv, c.update(texto, 'utf8'), c.final()]);
    const r = await this.troca(Buffer.concat([x, c.getAuthTag()])), d = C.createDecipheriv('aes-256-gcm', this.k, r.subarray(0, 12)); d.setAAD(this.junto(2, this.entra++)); d.setAuthTag(r.subarray(-16)); return Buffer.concat([d.update(r.subarray(12, -16)), d.final()]).toString('utf8');
  }
}
const liga = (ip, porta, ms) => new Promise((ok, no) => { const s = net.connect({ host: ip, port: porta }), t = setTimeout(() => { s.destroy(); no(new Error('tempo')); }, ms); s.on('error', e => { clearTimeout(t); no(e); }); s.on('connect', () => { clearTimeout(t); s.setNoDelay(true); s.setKeepAlive(true, 10000); ok(new Fio(s)); }); });

class Sinc {
  constructor({ def, cofre, porta, redes }) { Object.assign(this, { def, cofre, porta: porta || PORTA, redesDe: redes, fio: null, vistos: new Map() }); }
  get par() { try { const p = this.def.ler('sinc-par', null); return p && { ...p, chave: Buffer.from(this.cofre.abre(p.chave), 'base64') }; } catch { return null; } }
  get eu() { let i = this.def.ler('sinc-id', ''); if (!i) { i = C.randomUUID(); this.def.guardar({ 'sinc-id': i }); } return i; }
  get estado() { const p = this.def.ler('sinc-par', null); return { nome: p?.nome || '', quando: this.def.ler('sinc-quando', 0) }; }
  // Só redes privadas, e só os 254 endereços mais próximos de cada uma.
  redes() { if (this.redesDe) return this.redesDe; const r = new Set(); for (const L of Object.values(os.networkInterfaces())) for (const i of L) if (i.family === 'IPv4' && !i.internal && /^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)/.test(i.address)) r.add(i.address.replace(/\d+$/, '')); return [...r].slice(0, 6); }
  async ola(ip, ms = 700) { let f; try { f = await liga(ip, this.porta, ms); const o = await f.json({ t: 'ola' }, 2500); if (o.app !== 'player') throw 0; const x = { ip, id: String(o.id), nome: String(o.nome || 'iPhone').slice(0, 60), pk: o.pk || '' }; this.vistos.set(x.id, x); return x; } catch { return null; } finally { f?.s.destroy(); } }
  async procura(id) {
    const A = this.redesDe?.some(r => /\d$/.test(r)) ? this.redesDe.slice() : this.redes().flatMap(r => Array.from({ length: 254 }, (_, i) => r + (i + 1))), O = []; let pronto = false;
    await Promise.all(Array.from({ length: 64 }, async () => { while (A.length && !pronto) { const x = await this.ola(A.shift()); if (x) { O.push(x); if (id && x.id === id) pronto = true; } } })); return O;
  }
  async encontra() { const p = this.def.ler('sinc-par', null); if (!p) return null; const x = p.ip && await this.ola(p.ip, 1200); if (x && x.id === p.id) return x; const t = Date.now(); if (this.ult && t - this.ult < 120000 && !this.forca) return null; this.ult = t; return (await this.procura(p.id)).find(o => o.id === p.id) || null; }
  async emparelha(id, codigo) {
    codigo = String(codigo).replace(/\D/g, ''); let x = this.vistos.get(id); x = x && await this.ola(x.ip, 1500); if (!x || x.id !== id) return 'perdido'; if (!x.pk) return 'fechado'; if (codigo.length !== 6) return 'codigo';
    const f = await liga(x.ip, this.porta, 1500).catch(() => null); if (!f) return 'perdido';
    try {
      const eu = C.generateKeyPairSync('x25519'), pk = eu.publicKey.export({ type: 'spki', format: 'der' }).subarray(-32), s = C.diffieHellman({ privateKey: eu.privateKey, publicKey: C.createPublicKey({ key: Buffer.concat([CAB, Buffer.from(x.pk, 'base64')]), type: 'spki', format: 'der' }) }), k = hkdf(s, codigo, 'player-par');
      const r = await f.json({ t: 'par', pk: pk.toString('base64'), prova: hmac(k, 'pc', pk).toString('base64'), id: this.eu, nome: os.hostname() }, 8000); if (r.erro || !r.prova) return 'codigo';
      const v = hmac(k, 'tel', pk), w = Buffer.from(r.prova, 'base64'); if (v.length !== w.length || !C.timingSafeEqual(v, w)) return 'codigo';
      this.def.guardar({ 'sinc-par': { id: x.id, nome: x.nome, ip: x.ip, chave: this.cofre.fecha(hkdf(s, codigo, 'player-chave').toString('base64')) }, 'sinc-quando': 0 }); return 'ok';
    } catch { return 'perdido'; } finally { f.s.destroy(); }
  }
  async abre() {
    if (this.fio && !this.fio.morto) return 'ok'; const p = this.par; if (!p) return 'sem'; const x = await this.encontra(); if (!x) return 'longe';
    if (x.ip !== p.ip || x.nome !== p.nome) this.def.guardar({ 'sinc-par': { ...this.def.ler('sinc-par'), ip: x.ip, nome: x.nome } });
    try { const f = await liga(x.ip, this.porta, 1500), sal = C.randomBytes(16), r = await f.json({ t: 's', id: this.eu, sal: sal.toString('base64') }, 6000); if (r.erro) { f.s.destroy(); return 'esquecido'; } f.k = hkdf(p.chave, Buffer.concat([sal, Buffer.from(r.sal, 'base64')]), 'player-s'); this.fio = f; return 'ok'; } catch { return 'longe'; }
  }
  async pede(corpo) { try { return await this.fio.cifra(String(corpo)); } catch { this.fecha(); return ''; } }
  fecha() { this.fio?.s.destroy(); this.fio = null; }
  feito() { this.def.guardar({ 'sinc-quando': Date.now() }); return this.estado; }
  esquece() { this.fecha(); this.def.guardar({ 'sinc-par': null, 'sinc-quando': 0 }); return this.estado; }
}
module.exports = { Sinc };
