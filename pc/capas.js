// Capas para o Discord: vão para um canal do próprio utilizador, por um webhook dele, e o Discord mostra-as a partir daí.
// O endereço do webhook dá para escrever nesse canal, por isso fica cifrado neste PC e nunca volta à página.
const R = /^https:\/\/(?:(?:ptb|canary)\.)?discord(?:app)?\.com\/api\/(?:v\d+\/)?webhooks\/(\d{17,20})\/([\w-]{40,120})\/?$/;
class Capas {
  constructor({ def, cofre, buscar, encolher, avisar, base }) { Object.assign(this, { imagens: base || 'https://cdn.discordapp.com', def, cofre, buscar, encolher, avisar, base: base || 'https://discord.com/api/v10', mau: false, fila: new Map(), aEnviar: false, pausa: 0, falhas: new Map() }); }
  get gancho() { try { const g = this.def.ler('discord-canal', ''); return g ? this.cofre.abre(g) : ''; } catch { return ''; } }
  get estado() { return !this.def.ler('discord-canal', '') ? 'sem' : this.mau ? 'mau' : 'ok'; }
  get mapa() { return this.def.ler('discord-imagens', {}); }
  guarda(id, v) { const m = { ...this.mapa }; if (v) m[id] = v; else delete m[id]; const K = Object.keys(m); while (K.length > 600) delete m[K.shift()]; this.def.guardar({ 'discord-imagens': m }); }
  async poe(t) {
    t = String(t || '').trim(); if (!t) { this.def.guardar({ 'discord-canal': '', 'discord-imagens': {} }); this.mau = false; this.fila.clear(); return 'sem'; }
    const x = R.exec(t); if (!x) return 'endereco'; const c = `${x[1]}/${x[2]}`; let r;
    try { r = await this.buscar(`${this.base}/webhooks/${c}`); } catch { return 'rede'; }
    if (!r.ok) return r.status === 401 || r.status === 404 ? 'recusado' : 'rede';
    this.def.guardar({ 'discord-canal': this.cofre.fecha(c), 'discord-imagens': {} }); this.mau = false; this.falhas.clear(); return 'ok';
  }
  // Endereço pronto a usar, ou nada. Ao fim de umas horas confirma-se outra vez se o Discord ainda o serve.
  url(id) { const v = this.mapa[id]; if (!v) return ''; if (Date.now() - v.q > 6 * 36e5 && this.estado === 'ok') this.poeFila(id, { confirma: v.u }); return v.u; }
  falta(id) { return this.estado === 'ok' && !this.mapa[id] && !this.fila.has(id) && (this.falhas.get(id) || 0) < 2; }
  junta(id, b64) { if (!this.falta(id)) return; const b = Buffer.from(String(b64).replace(/^data:[^,]*,/, ''), 'base64'); if (b.length > 100 && b.length < 2e7) this.poeFila(id, { b }); }
  // Só interessa a música que está a tocar: se já há outra à espera, fica a mais recente.
  poeFila(id, o) { this.fila.clear(); this.fila.set(id, o); this.anda(); }
  async serve(u) { try { const r = await this.buscar(u); return r.ok && /^image\//.test(r.headers.get('content-type') || ''); } catch { return null; } }
  falhou(id) { this.falhas.set(id, (this.falhas.get(id) || 0) + 1); }
  // A capa vai para a imagem do webhook, que tem um endereço curto e que não caduca. Os anexos de mensagens não servem: o endereço é comprido demais para o estado do Discord.
  async anda() {
    if (this.aEnviar) return; this.aEnviar = true; const esp = t => new Promise(r => setTimeout(r, t));
    try {
      while (this.fila.size) {
        const espera = this.pausa - Date.now(); if (espera > 0) { await esp(Math.min(espera, 6e4)); continue; }
        const [id, o] = [...this.fila][0], c = this.gancho; if (!c) { this.fila.clear(); break; }
        if (o.confirma) { const v = await this.serve(o.confirma); if (this.fila.get(id) === o) this.fila.delete(id); if (v === false) { this.guarda(id, null); this.avisar(id); } else if (v) this.guarda(id, { u: o.confirma, q: Date.now() }); continue; }
        let r; try { r = await this.buscar(`${this.base}/webhooks/${c}`, { method: 'PATCH', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ avatar: 'data:image/jpeg;base64,' + this.encolher(o.b).toString('base64') }) }); } catch { r = null; }
        if (r?.status === 429) { const j = await r.json().catch(() => ({})); this.pausa = Date.now() + Math.max(1, +j.retry_after || 5) * 1000; continue; }
        if (this.fila.get(id) === o) this.fila.delete(id);
        if (r?.ok) {
          const j = await r.json().catch(() => ({})), u = j.avatar && /^\w{8,80}$/.test(j.avatar) ? `${this.imagens}/avatars/${c.split('/')[0]}/${j.avatar}.png?size=512` : '';
          let v = false; for (let k = 0; u && !v && k < 3; k++) { if (k) await esp(1500); v = await this.serve(u); }
          if (v) { this.guarda(id, { u, q: Date.now() }); this.avisar(id); } else this.falhou(id);
        } else if (r && (r.status === 401 || r.status === 404)) { this.mau = true; this.fila.clear(); this.avisar(null); }
        else this.falhou(id);
        await esp(2000);
      }
    } finally { this.aEnviar = false; }
  }
}
module.exports = { Capas };
