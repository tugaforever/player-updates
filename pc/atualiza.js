// A interface troca-se sem reinstalar: procura uma versão mais recente, confirma cada ficheiro e só fica com ela se abrir bem.
const fs = require('fs'), path = require('path'), crypto = require('crypto');
const NIVEL = 3, NOME = /^[A-Za-z0-9_-]+(\/[A-Za-z0-9_-]+)*\.[a-z0-9]+$/;
const soma = b => crypto.createHash('sha256').update(b).digest('hex');
const manifesto = d => { try { const m = JSON.parse(fs.readFileSync(path.join(d, 'versao.json'), 'utf8')); return Number.isInteger(m.n) && m.ficheiros ? m : null; } catch { return null; } };

// Procura uma versão nova desta parte (a que fala com o Windows). Quem a abre, e volta atrás se falhar, é o arranque.
class Nucleo {
  constructor({ buscar, origem, avisar }) { Object.assign(this, { a: global.ARRANQUE, buscarUrl: buscar, origem, avisar, aProcurar: false, ultima: 0 }); }
  async procurar(ja) {
    if (this.aProcurar || (!ja && Date.now() - this.ultima < 6e5)) return this.a.v('pronta') ? 'nova' : 'atual';
    this.aProcurar = true; this.ultima = Date.now(); let r; try { r = await this.buscar(ja); } catch { r = 'erro'; } finally { this.aProcurar = false; }
    if (r === 'nova' || r === 'ipa') this.avisar(r); return r;
  }
  async buscar(ja) {
    const a = this.a, bruto = await this.buscarUrl(this.origem + 'versao.json?t=' + Date.now()), m = JSON.parse(bruto.toString('utf8'));
    if (!Number.isInteger(m.n) || m.n <= Math.max(a.daApp, a.emUso, a.v('provada'))) return 'atual';
    if (m.minimo > a.nivel) return 'ipa'; if (m.n === a.v('pronta')) return 'nova'; if (m.n === a.v('rejeitada') && !ja) return 'atual';
    const F = Object.entries(m.ficheiros || {}); if (!m.ficheiros?.['main.js'] || F.length >= 60) return 'erro';
    const d = path.join(a.raiz, String(m.n)), T = d + '.tmp'; fs.rmSync(T, { recursive: true, force: true });
    for (const [nome, certa] of F) {
      if (!NOME.test(nome)) return 'erro'; let b = null; try { b = fs.readFileSync(path.join(__dirname, nome)); } catch {}
      if (!b || soma(b) !== certa) b = await this.buscarUrl(this.origem + nome + '?t=' + Date.now());
      if (soma(b) !== certa) { fs.rmSync(T, { recursive: true, force: true }); return 'erro'; }
      const u = path.join(T, nome); fs.mkdirSync(path.dirname(u), { recursive: true }); fs.writeFileSync(u, b);
    }
    fs.writeFileSync(path.join(T, 'versao.json'), bruto); fs.rmSync(d, { recursive: true, force: true }); fs.renameSync(T, d);
    a.guarda({ pronta: m.n, tentativas: 0, ...(m.n === a.v('rejeitada') ? { rejeitada: 0 } : {}) }); return 'nova';
  }
}

class Atualiza {
  constructor({ base, raiz, def, buscar, origem }) {
    Object.assign(this, { base, raiz, def, buscarUrl: buscar, origem, aProcurar: false, ultima: 0, recarregar() {}, avisar() {} });
    fs.mkdirSync(raiz, { recursive: true });
    this.daApp = manifesto(base)?.n || 0;
    if (this.v('provada') <= this.daApp) this.p({ provada: 0 });
    if (this.v('pronta') <= this.daApp) this.p({ pronta: 0 });
    this.emUso = this.v('provada') > 0 && this.inteira(this.v('provada')) ? this.v('provada') : this.daApp;
    this.limpar();
  }
  v(k) { return this.def.ler('web-' + k, 0); }
  p(o) { this.def.guardar(Object.fromEntries(Object.entries(o).map(([k, v]) => ['web-' + k, v]))); }
  dir(n) { return path.join(this.raiz, String(n)); }
  get pasta() { return this.emUso === this.daApp ? this.base : this.dir(this.emUso); }
  get estado() { return { n: this.emUso, pronta: this.v('pronta'), nivel: NIVEL, falhou: this.v('rejeitada') }; }
  inteira(n) { const m = manifesto(this.dir(n)); if (!m || m.n !== n || m.minimo > NIVEL) return false; return Object.entries(m.ficheiros).every(([k, v]) => { try { return NOME.test(k) && soma(fs.readFileSync(path.join(this.dir(n), k))) === v; } catch { return false; } }); }
  limpar() { const fica = [this.emUso, this.v('provada'), this.v('pronta')].map(String); for (const f of fs.readdirSync(this.raiz)) if (/^\d+$/.test(f) && !fica.includes(f)) fs.rmSync(path.join(this.raiz, f), { recursive: true, force: true }); }
  adotar() {
    const n = this.v('pronta'); if (!n || n === this.emUso) return false;
    if (this.v('tentativas') >= 2 || !this.inteira(n)) { this.rejeitar(); return false; }
    this.p({ tentativas: this.v('tentativas') + 1 }); this.emUso = n;
    clearTimeout(this.prazo); this.prazo = setTimeout(() => { if (this.v('pronta') && this.emUso === this.v('pronta')) { this.rejeitar(); this.emUso = this.v('provada') > 0 && this.inteira(this.v('provada')) ? this.v('provada') : this.daApp; this.limpar(); this.recarregar(); } }, 25000);
    return true;
  }
  rejeitar() { this.p({ rejeitada: this.v('pronta'), pronta: 0, tentativas: 0 }); }
  abriuBem() { if (!this.v('pronta') || this.emUso !== this.v('pronta')) return; clearTimeout(this.prazo); this.p({ provada: this.v('pronta'), pronta: 0, tentativas: 0 }); this.limpar(); }
  async procurar(ja) {
    if (this.aProcurar || (!ja && Date.now() - this.ultima < 6e5)) return this.v('pronta') ? 'nova' : 'atual';
    this.aProcurar = true; this.ultima = Date.now(); let r;
    try { r = await this.buscar(ja); } catch { r = 'erro'; } finally { this.aProcurar = false; }
    if (r === 'nova' || r === 'ipa') this.avisar(r); return r;
  }
  async buscar(ja) {
    const bruto = await this.buscarUrl(this.origem + 'versao.json?t=' + Date.now()), m = JSON.parse(bruto.toString('utf8'));
    if (!Number.isInteger(m.n) || m.n <= Math.max(this.daApp, this.emUso, this.v('provada'))) return 'atual';
    if (m.minimo > NIVEL) return 'ipa';
    if (m.n === this.v('pronta')) return 'nova';
    if (m.n === this.v('rejeitada') && !ja) return 'atual';
    const F = Object.entries(m.ficheiros || {}); if (!m.ficheiros?.['index.html'] || F.length >= 50) return 'erro';
    const d = this.dir(m.n); fs.rmSync(d, { recursive: true, force: true });
    for (const [nome, certa] of F) {
      if (!NOME.test(nome)) return 'erro';
      let b = null; try { b = fs.readFileSync(path.join(this.pasta, nome)); } catch {}
      if (!b || soma(b) !== certa) b = await this.buscarUrl(this.origem + nome + '?t=' + Date.now());
      if (soma(b) !== certa) { fs.rmSync(d, { recursive: true, force: true }); return 'erro'; }
      const u = path.join(d, nome); fs.mkdirSync(path.dirname(u), { recursive: true }); fs.writeFileSync(u, b);
    }
    fs.writeFileSync(path.join(d, 'versao.json'), bruto);
    this.p({ pronta: m.n, tentativas: 0, ...(m.n === this.v('rejeitada') ? { rejeitada: 0 } : {}) }); return 'nova';
  }
}
module.exports = { Atualiza, Nucleo };
