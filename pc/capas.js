// Capas para o Discord: vão para um canal do próprio utilizador, por um webhook dele, e o Discord mostra-as a partir daí.
// O endereço do webhook dá para escrever nesse canal, por isso fica cifrado neste PC e nunca volta à página.
const R = /^https:\/\/(?:(?:ptb|canary)\.)?discord(?:app)?\.com\/api\/(?:v\d+\/)?webhooks\/(\d{17,20})\/([\w-]{40,120})\/?$/;
class Capas {
  constructor({ def, cofre, buscar, encolher, avisar, base }) { Object.assign(this, { def, cofre, buscar, encolher, avisar, base: base || 'https://discord.com/api/v10', mau: false, fila: new Map(), aEnviar: false, pausa: 0, falhas: new Map() }); }
  get gancho() { try { const g = this.def.ler('discord-canal', ''); return g ? this.cofre.abre(g) : ''; } catch { return ''; } }
  get estado() { return !this.def.ler('discord-canal', '') ? 'sem' : this.mau ? 'mau' : 'ok'; }
  get mapa() { return this.def.ler('discord-capas', {}); }
  guarda(id, v) { const m = { ...this.mapa }; if (v) m[id] = v; else delete m[id]; const K = Object.keys(m); while (K.length > 600) delete m[K.shift()]; this.def.guardar({ 'discord-capas': m }); }
  async poe(t) {
    t = String(t || '').trim(); if (!t) { this.def.guardar({ 'discord-canal': '', 'discord-capas': {} }); this.mau = false; this.fila.clear(); return 'sem'; }
    const x = R.exec(t); if (!x) return 'endereco'; const c = `${x[1]}/${x[2]}`; let r;
    try { r = await this.buscar(`${this.base}/webhooks/${c}`); } catch { return 'rede'; }
    if (!r.ok) return r.status === 401 || r.status === 404 ? 'recusado' : 'rede';
    this.def.guardar({ 'discord-canal': this.cofre.fecha(c), 'discord-capas': {} }); this.mau = false; this.falhas.clear(); return 'ok';
  }
  valido(v) { return v && v.ex > Date.now() + 36e5; }
  // Endereço pronto a usar, ou nada. Se já lá está mas caducou, pede um novo ao Discord.
  url(id) { const v = this.mapa[id]; if (this.valido(v)) return v.u; if (v && this.estado === 'ok') this.poeFila(id, { renova: v.m }); return ''; }
  falta(id) { return this.estado === 'ok' && !this.mapa[id] && !this.fila.has(id) && (this.falhas.get(id) || 0) < 2; }
  junta(id, b64) { if (!this.falta(id)) return; const b = Buffer.from(String(b64).replace(/^data:[^,]*,/, ''), 'base64'); if (b.length > 100 && b.length < 2e7) this.poeFila(id, { b }); }
  poeFila(id, o) { if (this.fila.has(id)) return; this.fila.set(id, o); while (this.fila.size > 4) this.fila.delete(this.fila.keys().next().value); this.anda(); }
  le(msg) { const a = msg?.attachments?.[0]; if (!a?.url || !/^https:\/\//.test(a.url) || a.url.length > 256) return null; const ex = parseInt(new URL(a.url).searchParams.get('ex') || '', 16) * 1000; return { m: String(msg.id), u: a.url, ex: ex > 0 ? ex : Date.now() + 6e7 }; }
  async anda() {
    if (this.aEnviar) return; this.aEnviar = true;
    try {
      while (this.fila.size) {
        const [id, o] = [...this.fila].pop(), espera = this.pausa - Date.now(); if (espera > 0) await new Promise(r => setTimeout(r, Math.min(espera, 6e4)));
        const c = this.gancho; if (!c) { this.fila.clear(); break; } let r;
        try {
          if (o.renova) r = await this.buscar(`${this.base}/webhooks/${c}/messages/${o.renova}`);
          else { const f = new FormData(); f.append('payload_json', JSON.stringify({ username: 'Player', allowed_mentions: { parse: [] }, flags: 4096, attachments: [{ id: 0, filename: 'cover.jpg' }] })); f.append('files[0]', new Blob([this.encolher(o.b)], { type: 'image/jpeg' }), 'cover.jpg'); r = await this.buscar(`${this.base}/webhooks/${c}?wait=true`, { method: 'POST', body: f }); }
        } catch { this.fila.delete(id); this.falhas.set(id, (this.falhas.get(id) || 0) + 1); continue; }
        if (r.status === 429) { const j = await r.json().catch(() => ({})); this.pausa = Date.now() + Math.max(1, +j.retry_after || 5) * 1000; continue; }
        this.fila.delete(id);
        if (r.ok) { const v = this.le(await r.json().catch(() => null)); if (v) { this.guarda(id, v); this.avisar(id); } else this.falhas.set(id, 9); }
        else if (o.renova && r.status === 404) { const j = await r.json().catch(() => ({})); if (j.code === 10015) { this.mau = true; this.fila.clear(); this.avisar(null); } else { this.guarda(id, null); this.avisar(id); } }
        else if (r.status === 401 || r.status === 404) { this.mau = true; this.fila.clear(); this.avisar(null); }
        else this.falhas.set(id, (this.falhas.get(id) || 0) + 1);
        await new Promise(r => setTimeout(r, 1200));
      }
    } finally { this.aEnviar = false; }
  }
}
module.exports = { Capas };
