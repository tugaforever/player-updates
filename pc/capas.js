// Capas para o Discord: vão para um canal do próprio utilizador, por um webhook dele, e o Discord mostra-as a partir daí.
// O endereço do webhook dá para escrever nesse canal, por isso fica cifrado neste PC e nunca volta à página.
const R = /^https:\/\/(?:(?:ptb|canary)\.)?discord(?:app)?\.com\/api\/(?:v\d+\/)?webhooks\/(\d{17,20})\/([\w-]{40,120})\/?$/;
class Capas {
  constructor({ def, cofre, buscar, encolher, avisar, base }) { Object.assign(this, { imagens: base || 'https://cdn.discordapp.com', def, cofre, buscar, encolher, avisar, base: base || 'https://discord.com/api/v10', mau: false, fila: new Map(), depois: null, actual: '', seguinte: '', ultima: null, semAdiantar: 0, aEnviar: false, pausa: 0, falhas: new Map() }); }
  get gancho() { try { const g = this.def.ler('discord-canal', ''); return g ? this.cofre.abre(g) : ''; } catch { return ''; } }
  get estado() { return !this.def.ler('discord-canal', '') ? 'sem' : this.mau ? 'mau' : 'ok'; }
  get mapa() { return this.def.ler('discord-imagens', {}); }
  guarda(id, v) { const m = { ...this.mapa }; if (v) m[id] = v; else delete m[id]; const K = Object.keys(m); while (K.length > 600) delete m[K.shift()]; this.def.guardar({ 'discord-imagens': m }); }
  async poe(t) {
    t = String(t || '').trim(); if (!t) { this.def.guardar({ 'discord-canal': '', 'discord-imagens': {} }); this.mau = false; this.fila.clear(); return 'sem'; }
    const x = R.exec(t); if (!x) return 'endereco'; const c = `${x[1]}/${x[2]}`; let r;
    try { r = await this.buscar(`${this.base}/webhooks/${c}`); } catch { return 'rede'; }
    if (!r.ok) return r.status === 401 || r.status === 404 ? 'recusado' : 'rede';
    this.def.guardar({ 'discord-canal': this.cofre.fecha(c), 'discord-imagens': {}, 'discord-ficam': null, 'discord-agora': '' }); this.ultima = this.depois = null; this.mau = false; this.falhas.clear(); return 'ok';
  }
  // Se o Discord deitar fora a imagem anterior quando se põe outra, só vale o endereço da que lá está agora.
  get ficam() { return this.def.ler('discord-ficam', null); }
  vale(id) { const v = this.mapa[id]; return v && (this.ficam !== false || v.u === this.def.ler('discord-agora', '')) ? v : null; }
  url(id) { const v = this.vale(id); if (!v) return ''; if (Date.now() - v.q > 6 * 36e5 && this.estado === 'ok') this.poeFila(id, { confirma: v.u }); return v.u; }
  // A da música a tocar, e a da seguinte para já estar pronta quando ela começar.
  aTocar(id, seg) { this.actual = id; this.seguinte = seg; }
  falta(id, vem) { if (this.estado !== 'ok' || this.vale(id) || (!vem && this.fila.has(id)) || (this.falhas.get(id) || 0) >= 2) return false; return id === this.actual || (id === this.seguinte && this.ficam !== false && this.depois?.id !== id && Date.now() > this.semAdiantar); }
  junta(id, b64) { if (!this.falta(id)) return; const b = Buffer.from(String(b64).replace(/^data:[^,]*,/, ''), 'base64'); if (b.length < 100 || b.length > 2e7) return; if (id === this.actual) this.poeFila(id, { b }); else { this.depois = { id, b }; this.anda(); } }
  // Só interessa a música que está a tocar: se já há outra à espera, fica a mais recente.
  poeFila(id, o) { this.fila.clear(); this.fila.set(id, o); this.anda(); }
  async serve(u) { try { const r = await this.buscar(u); return r.ok && /^image\//.test(r.headers.get('content-type') || ''); } catch { return null; } }
  falhou(id) { this.falhas.set(id, (this.falhas.get(id) || 0) + 1); }
  async troca(c, b) {
    let r; try { r = await this.buscar(`${this.base}/webhooks/${c}`, { method: 'PATCH', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ avatar: 'data:image/jpeg;base64,' + this.encolher(b).toString('base64') }) }); } catch { return { e: 'rede' }; }
    if (r.status === 429) { const j = await r.json().catch(() => ({})); this.pausa = Date.now() + Math.max(1, +j.retry_after || 5) * 1000; this.semAdiantar = Date.now() + 6e5; return { e: 'espera' }; }
    if (r.status === 401 || r.status === 404) return { e: 'mau' }; if (!r.ok) return { e: 'recusada' };
    const j = await r.json().catch(() => ({})), u = j.avatar && /^\w{8,80}$/.test(j.avatar) ? `${this.imagens}/avatars/${c.split('/')[0]}/${j.avatar}.png?size=512` : '';
    for (let k = 0; u && k < 3; k++) { if (k) await new Promise(r => setTimeout(r, 700)); if (await this.serve(u)) { this.def.guardar({ 'discord-agora': u }); return { u }; } }
    return { e: 'recusada' };
  }
  // A capa vai para a imagem do webhook, que tem um endereço curto e que não caduca. Os anexos de mensagens não servem: o endereço é comprido demais para o estado do Discord.
  async anda() {
    if (this.aEnviar) return; this.aEnviar = true; const esp = t => new Promise(r => setTimeout(r, t));
    try {
      while (this.fila.size || this.depois) {
        const espera = this.pausa - Date.now(); if (espera > 0) { await esp(Math.min(espera, 6e4)); continue; }
        const c = this.gancho; if (!c || this.mau) { this.fila.clear(); this.depois = null; break; }
        if (!this.fila.size) { await this.adianta(c, esp); continue; }
        const [id, o] = [...this.fila][0], tira = () => { if (this.fila.get(id) === o) this.fila.delete(id); };
        if (o.confirma) { const v = await this.serve(o.confirma); tira(); if (v === false) { this.guarda(id, null); this.avisar(id); } else if (v) this.guarda(id, { u: o.confirma, q: Date.now() }); continue; }
        const x = await this.troca(c, o.b); if (x.e === 'espera') continue; tira();
        if (x.u) { this.ultima = { id, b: o.b, u: x.u }; this.guarda(id, { u: x.u, q: Date.now() }); this.avisar(id); }
        else if (x.e === 'mau') { this.mau = true; this.avisar(null); } else this.falhou(id);
      }
    } finally { this.aEnviar = false; }
  }
  // Prepara a capa seguinte com a música ainda a tocar. A primeira vez serve também para ver se a anterior continua a ser servida.
  async adianta(c, esp) {
    for (let k = 0; k < 12 && !this.fila.size; k++) await esp(250); if (this.fila.size) return;
    const d = this.depois; this.depois = null; if (!d || d.id !== this.seguinte || this.vale(d.id) || this.ficam === false) return;
    const antes = this.ultima && this.ultima.id === this.actual ? this.ultima : null; if (this.ficam === null && !antes) return;
    const x = await this.troca(c, d.b); if (!x.u) { if (x.e !== 'espera') this.falhou(d.id); return; }
    this.guarda(d.id, { u: x.u, q: Date.now() });
    if (this.ficam === null && antes && antes.u !== x.u) {
      await esp(1500); const v = await this.serve(antes.u.replace('size=512', 'size=128')); if (v === null) return;
      this.def.guardar({ 'discord-ficam': v }); if (!v && this.actual === antes.id) this.poeFila(antes.id, { b: antes.b });
    }
  }
}

// Capas que mexem: o estado do Discord aceita GIFs por endereço, mas a imagem de um webhook fica sempre parada.
// O bot do utilizador guarda uma versão pequena como emoji da própria app, que tem um endereço curto e não caduca.
class Gifs {
  constructor({ def, cor, avisar, base }) { Object.assign(this, { def, cor, avisar, imagens: base || 'https://cdn.discordapp.com', falhas: new Map(), vai: new Set(), maus: new Set() }); }
  get mapa() { return this.def.ler('discord-gifs', {}); }
  get app() { return this.cor().token ? this.def.ler('cor-app', '') : ''; }
  url(id) { const e = id && !this.maus.has(id) && this.mapa[id]; return /^\d{17,20}$/.test(e || '') ? `${this.imagens}/emojis/${e}.gif?size=128` : ''; }
  falta(id) { return !!id && !!this.app && !this.mapa[id] && !this.vai.has(id) && (this.falhas.get(id) || 0) < 2; }
  async junta(id, b64) {
    if (!this.falta(id) || typeof b64 !== 'string' || !/^R0lGOD[\w+/=]+$/.test(b64) || b64.length > 349000) return; this.vai.add(id);
    try {
      const r = await this.cor().pede('POST', `/applications/${this.app}/emojis`, { name: ('gif_' + id).replace(/\W/g, '_').slice(0, 32), image: 'data:image/gif;base64,' + b64 }), m = { ...this.mapa, [id]: String(r.id) }, K = Object.keys(m);
      while (K.length > 1500) delete m[K.shift()]; this.def.guardar({ 'discord-gifs': m }); this.avisar();
    } catch { this.falhas.set(id, (this.falhas.get(id) || 0) + 1); } finally { this.vai.delete(id); }
  }
}
module.exports = { Capas, Gifs };
