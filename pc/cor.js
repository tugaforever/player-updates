// Cor do nome no Discord: um bot do próprio utilizador muda a cor de um cargo, num servidor dele. Nunca mexe na conta pessoal.
// O token do bot fica cifrado neste PC e nunca volta à página.
const T = /^[\w-]{20,40}\.[\w-]{5,10}\.[\w-]{25,80}$/, N = /^\d{17,20}$/, num = h => /^[\da-f]{6}$/i.test(h) ? parseInt(h, 16) || 1 : null;
const NORMAL = ['d3d5d8', '9299a3'], COR = r => r.colors?.primary_color || r.color || 0;
// O Discord recusa bots que se apresentem como browser (403, código 40333), e o Electron apresenta-se assim se nada for dito.
const AGENTE = 'DiscordBot (https://github.com/tugaforever/player-updates, 1.0)';
class Cor {
  constructor({ def, cofre, buscar, avisar, quem, base }) { Object.assign(this, { def, cofre, buscar, avisar, quem, base: base || 'https://discord.com/api/v10', r: '', quer: null, posta: '', anda: null, livre: 0 }); }
  get token() { try { const t = this.def.ler('cor-bot', ''); return t ? this.cofre.abre(t) : ''; } catch { return ''; } }
  get g() { return this.def.ler('cor-servidor', null); }
  get estado() { return { tem: !!this.def.ler('cor-bot', ''), servidor: this.g?.nome || '', r: this.r, lista: this.lista || [] }; }
  diz(r) { this.r = r; this.avisar(this.estado); return this.estado; }
  async pede(m, c, corpo, t = this.token) {
    for (let k = 0; k < 4; k++) {
      let r; try { r = await this.buscar(this.base + c, { method: m, headers: { Authorization: 'Bot ' + t, 'User-Agent': AGENTE, ...(corpo ? { 'Content-Type': 'application/json' } : {}) }, ...(corpo ? { body: JSON.stringify(corpo) } : {}) }); } catch { throw new Error('rede'); }
      if (r.status === 429) { const j = await r.json().catch(() => ({})), s = Math.max(1, +j.retry_after || 5); if (s > 60) { this.livre = Date.now() + s * 1000; throw new Error('espera'); } await new Promise(f => setTimeout(f, s * 1000)); continue; }
      if (r.status === 204) return null; if (r.ok) return r.json();
      throw new Error({ 401: 'mau', 403: 'perm', 404: 'falta' }[r.status] || 'rede');
    }
    throw new Error('espera');
  }
  async poeToken(t) {
    t = String(t || '').trim().replace(/^Bot\s+/i, ''); if (!t) return this.desliga(); if (!T.test(t)) return { ...this.estado, erro: 'forma' };
    let a; try { a = await this.pede('GET', '/applications/@me', null, t); } catch (e) { return { ...this.estado, erro: e.message === 'mau' ? 'mau' : 'rede' }; }
    this.def.guardar({ 'cor-bot': this.cofre.fecha(t), 'cor-app': String(a.id), 'cor-servidor': null }); this.r = ''; return this.servidores();
  }
  // Só pede a permissão de gerir cargos, a única de que precisa.
  get convite() { const i = this.def.ler('cor-app', ''); return N.test(i) ? `https://discord.com/oauth2/authorize?client_id=${i}&scope=bot&permissions=268435456` : ''; }
  async servidores() {
    try { this.lista = (await this.pede('GET', '/users/@me/guilds')).map(x => ({ id: String(x.id), nome: String(x.name).slice(0, 100) })); } catch (e) { return this.diz(e.message); }
    return this.lista.length === 1 ? this.escolhe(this.lista[0].id) : this.diz('');
  }
  async escolhe(id) { const x = (this.lista || []).find(s => s.id === id); if (!x) return this.estado; const v = this.g; if (v?.id === id) return this.prepara(); if (v?.cargo) await this.pede('DELETE', `/guilds/${v.id}/roles/${v.cargo}`).catch(() => {}); this.def.guardar({ 'cor-servidor': { id, nome: x.nome, cargo: '' } }); this.posta = ''; return this.prepara(); }
  async prepara() {
    const g = this.g, eu = this.quem(); if (!g || !this.token) return this.estado; if (!N.test(eu || '')) return this.diz('quem');
    try {
      const c = '/guilds/' + g.id, [bot, S, M] = [await this.pede('GET', '/users/@me'), await this.pede('GET', c), await this.pede('GET', `${c}/members/${eu}`).catch(e => { throw e.message === 'falta' ? new Error('fora') : e; })], B = await this.pede('GET', `${c}/members/${bot.id}`);
      this.dois = (S.features || []).includes('ENHANCED_ROLE_COLORS'); let R = S.roles, meu = R.find(r => r.id === g.cargo);
      if (!meu) { meu = await this.pede('POST', c + '/roles', { name: 'Now playing', permissions: '0', hoist: false, mentionable: false, colors: this.cores(NORMAL) }); this.def.guardar({ 'cor-servidor': { ...g, cargo: meu.id } }); this.posta = NORMAL.join(); R = [...R, meu]; }
      if (!M.roles.includes(meu.id)) await this.pede('PUT', `${c}/members/${eu}/roles/${meu.id}`);
      const topo = Math.max(0, ...R.filter(r => B.roles.includes(r.id)).map(r => r.position)); if (meu.position < topo - 1) R = await this.pede('PATCH', c + '/roles', [{ id: meu.id, position: topo - 1 }]);
      // O Discord mostra a cor do cargo com cor que estiver mais acima.
      meu = R.find(r => r.id === meu.id) || meu; const tapa = R.some(r => M.roles.includes(r.id) && r.id !== meu.id && COR(r) && r.position > meu.position);
      this.diz(tapa ? 'baixo' : 'ok'); this.corre(); return this.estado;
    } catch (e) { return this.diz(e.message); }
  }
  cores([a, b]) { const p = num(a) ?? num(NORMAL[0]); return { primary_color: p, secondary_color: this.dois ? num(b) ?? p : null, tertiary_color: null }; }
  // c: duas cores, ou null para voltar ao normal
  poe(c) { this.quer = Array.isArray(c) && num(c[0]) !== null ? c.slice(0, 2).map(String) : NORMAL; return this.corre(); }
  corre() { return this.anda || (this.anda = this.vai().finally(() => { this.anda = null; })); }
  async vai() {
    while (this.quer && this.quer.join() !== this.posta && this.g?.cargo && this.token && ['ok', 'baixo'].includes(this.r)) {
      const f = this.livre - Date.now(); if (f > 0) await new Promise(r => { this.acorda = r; setTimeout(r, Math.min(f, 60000)); }); if (this.livre > Date.now() && !this.fim) continue;
      const q = this.quer; try { await this.pede('PATCH', `/guilds/${this.g.id}/roles/${this.g.cargo}`, { colors: this.cores(q) }); this.posta = q.join(); } catch (e) { if (e.message === 'falta') { this.def.guardar({ 'cor-servidor': { ...this.g, cargo: '' } }); this.diz('falta'); } else if (['mau', 'perm'].includes(e.message)) this.diz(e.message); else if (this.fim) return; else this.livre = Math.max(this.livre, Date.now() + 15000); }
      // Quem salta muitas músicas seguidas não enche o Discord de pedidos: fica a última.
      this.livre = Math.max(this.livre, Date.now() + 2500); if (this.fim) return;
    }
  }
  // Ao fechar a app o nome volta ao normal.
  async fecha() { if (!this.g?.cargo || !['ok', 'baixo'].includes(this.r) || this.posta === NORMAL.join()) return; this.fim = true; this.quer = NORMAL; this.acorda?.(); await this.anda; if (this.posta !== NORMAL.join()) { this.livre = 0; await this.vai(); } }
  async desliga() { const g = this.g; if (g?.cargo) await this.pede('DELETE', `/guilds/${g.id}/roles/${g.cargo}`).catch(() => {}); this.def.guardar({ 'cor-bot': '', 'cor-app': '', 'cor-servidor': null }); this.lista = []; this.posta = ''; this.r = ''; return this.estado; }
}
module.exports = { Cor };
