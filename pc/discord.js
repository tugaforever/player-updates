// Mostra no Discord o que está a tocar. Fala só com o Discord aberto neste PC; não envia capas nem ficheiros.
const { connect } = require('net'), path = require('path');
const ID = /^\d{17,20}$/, tubo = n => process.platform === 'win32' ? `\\\\?\\pipe\\discord-ipc-${n}` : path.join(process.env.XDG_RUNTIME_DIR || process.env.TMPDIR || '/tmp', `discord-ipc-${n}`);
// O Discord recusa textos com menos de 2 ou mais de 128 caracteres.
const txt = s => { s = String(s || '').trim(); if (!s) return undefined; const c = [...s]; return c.length > 127 ? c.slice(0, 126).join('') + '…' : s.length < 2 ? s + '\u200b' : s; };

class Discord {
  constructor(def, avisar, capas) { Object.assign(this, { def, avisar, capas, s: null, pronto: false, x: { nada: true }, ultimo: '', quando: 0, n: 0, mau: false }); }
  get modo() { return this.def.ler('discord-modo', 'song'); }
  get id() { return this.def.ler('discord-id', ''); }
  get estado() { return { modo: this.modo, id: this.id, capa: this.capas.estado, r: this.modo === 'off' ? 'off' : !this.id ? 'semid' : this.mau ? 'mau' : this.pronto ? 'ligado' : 'procura' }; }
  diz() { this.avisar(this.estado); }
  poe({ modo, id }) {
    if (['song', 'app', 'off'].includes(modo)) this.def.guardar({ 'discord-modo': modo });
    if (id !== undefined) { const v = String(id).replace(/\s/g, ''); if (v && !ID.test(v)) return { ...this.estado, erro: 'id' }; if (v !== this.id) { this.def.guardar({ 'discord-id': v }); this.mau = false; this.fecha(); } }
    if (this.modo === 'off') this.fecha(); else { this.ultimo = ''; this.liga(); this.manda(); }
    return this.estado;
  }
  fecha() { clearTimeout(this.t); clearTimeout(this.tm); this.tm = null; const s = this.s; this.s = null; this.pronto = false; this.ultimo = ''; if (s) s.destroy(); this.diz(); }
  escreve(op, o) { if (!this.s) return; const b = Buffer.from(JSON.stringify(o)), h = Buffer.alloc(8); h.writeInt32LE(op, 0); h.writeInt32LE(b.length, 4); this.s.write(Buffer.concat([h, b])); }
  depois() { clearTimeout(this.t); if (this.modo !== 'off' && this.id && !this.mau) this.t = setTimeout(() => this.liga(), 15000); }
  liga(n = 0) {
    if (this.s || this.modo === 'off' || !this.id || this.mau) return; clearTimeout(this.t);
    if (n > 9) return this.depois();
    const s = this.s = connect(tubo(n)); let b = Buffer.alloc(0), aberto = false;
    s.on('connect', () => { aberto = true; this.escreve(0, { v: 1, client_id: this.id }); });
    s.on('data', d => { b = Buffer.concat([b, d]); while (b.length >= 8) { const op = b.readInt32LE(0), t = b.readInt32LE(4); if (t < 0 || t > 1e7) return s.destroy(); if (b.length < 8 + t) break; let o = {}; try { o = JSON.parse(b.toString('utf8', 8, 8 + t)); } catch {} b = b.subarray(8 + t); if (s === this.s) this.recebe(op, o); } });
    s.on('error', () => {});
    s.on('close', () => { if (s !== this.s) return; this.s = null; const antes = this.pronto; this.pronto = false; this.ultimo = ''; if (!aberto) return this.liga(n + 1); if (antes || this.mau) this.diz(); this.depois(); });
  }
  recebe(op, o) {
    if (op === 3) return this.escreve(4, o);
    if (op === 2) { if (o.code === 4000) this.mau = true; return this.s?.destroy(); }
    if (o.evt === 'READY') { this.pronto = true; this.ultimo = ''; this.quando = 0; this.diz(); this.manda(); }
  }
  // A página pergunta que capa falta: só a da música a tocar, e só se for para mostrar.
  falta(c) { return this.modo === 'song' && !!this.id && !this.mau && this.capas.falta(c); }
  // x: { ti, ar, al, t, d, p } ou { nada: true }
  agora(x) { this.x = { ...x, q: Date.now() }; this.manda(); }
  atividade() {
    const x = this.x; if (this.modo === 'app') return { type: 2, details: x.p ? 'Listening to music' : 'Browsing the library' };
    if (x.nada || !x.ti) return { type: 2, details: 'Browsing the library' };
    const u = x.c ? this.capas.url(x.c) : '', img = u ? { assets: { large_image: u, large_text: txt(x.al) || txt(x.ti) } } : {};
    if (!x.p) return { type: 2, status_display_type: 2, details: txt(x.ti), state: txt('Paused · ' + (x.ar || '')), ...img };
    const i = Math.round(x.q - x.t * 1000);
    return { type: 2, status_display_type: 2, details: txt(x.ti), state: txt(x.ar), ...img, timestamps: { start: i, ...(x.d > 0 ? { end: Math.round(i + x.d * 1000) } : {}) } };
  }
  // O Discord aceita poucas mudanças seguidas: manda-se a última, no máximo de 4 em 4 segundos.
  manda() {
    if (!this.pronto || this.tm) return; const f = this.quando + 4000 - Date.now(); if (f > 0) { this.tm = setTimeout(() => { this.tm = null; this.manda(); }, f); return; }
    const a = this.atividade(), k = JSON.stringify({ ...a, timestamps: a.timestamps && Math.round(a.timestamps.start / 3000) }); if (k === this.ultimo) return;
    this.ultimo = k; this.quando = Date.now(); this.escreve(1, { cmd: 'SET_ACTIVITY', args: { pid: process.pid, activity: a }, nonce: String(++this.n) });
  }
}
module.exports = { Discord };
