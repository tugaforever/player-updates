// As músicas ficam onde estão no PC. Aqui só se guarda que pastas e ficheiros o utilizador escolheu.
const fs = require('fs'), path = require('path');
const AUD = /\.(mp3|m4a|aac|flac|wav|ogg|opus)$/i, LET = /\.(lrc|json)$/i, VID = /\.(mp4|mov|m4v)$/i;
const url = p => p.split(path.sep).join('/'), nativo = n => path.normalize(n);
const igual = process.platform === 'win32' ? s => s.toLowerCase() : s => s;
const liso = s => s.normalize('NFD').toLowerCase().replace(/[^a-z0-9]/g, '');

class Pasta {
  constructor(def) { this.def = def; }
  get pastas() { return this.def.ler('pastas', []); }
  get soltos() { return this.def.ler('soltos', []); }
  dentro(p, r) { const x = path.relative(igual(r), igual(p)); return x !== '' && !x.startsWith('..') && !path.isAbsolute(x); }
  // Só entrega ficheiros de música, letra ou vídeo que estejam no que foi escolhido, seguindo atalhos até ao sítio real.
  permitido(n) {
    const p = nativo(n);
    if (!path.isAbsolute(p) || !(AUD.test(p) || LET.test(p) || VID.test(p))) return null;
    if (this.soltos.some(s => igual(s) === igual(p))) return p;
    if (!this.pastas.some(r => this.dentro(p, r))) return null;
    try {
      const real = fs.realpathSync(p);
      return this.pastas.some(r => { try { return this.dentro(real, fs.realpathSync(r)); } catch { return false; } }) ? p : null;
    } catch { return null; }
  }
  juntar(ps) {
    this.ultimos = ps.map(p => url(path.resolve(p)));
    const pastas = this.pastas.slice(), soltos = this.soltos.slice(); let n = 0;
    for (const bruto of ps) {
      const p = path.resolve(bruto); let s; try { s = fs.statSync(p); } catch { continue; }
      if (s.isDirectory()) {
        if (pastas.some(r => igual(r) === igual(p) || this.dentro(p, r))) continue;
        for (let i = pastas.length - 1; i >= 0; i--) if (this.dentro(pastas[i], p)) pastas.splice(i, 1);
        pastas.push(p); n++;
      } else if ((AUD.test(p) || LET.test(p) || VID.test(p)) && !soltos.some(x => igual(x) === igual(p)) && !pastas.some(r => this.dentro(p, r))) { soltos.push(p); n++; }
    }
    this.def.guardar({ pastas, soltos }); return n;
  }
  tirar(p) { this.def.guardar({ pastas: this.pastas.filter(x => x !== p) }); }
  async lista() {
    const L = [], ha = new Set(), falta = [];
    const ler = async (d, prof) => {
      let E; try { E = await fs.promises.readdir(d, { withFileTypes: true }); } catch (e) { if (!prof) falta.push(d); return; }
      for (const e of E) {
        if (e.name.startsWith('.') || e.name.startsWith('$')) continue;
        const p = path.join(d, e.name);
        if (e.isDirectory()) { if (prof < 12 && e.name !== 'node_modules') await ler(p, prof + 1); }
        else if (e.isFile()) L.push([p, 0]);
      }
    };
    for (const r of this.pastas) await ler(r, 0);
    for (const s of this.soltos) L.push([s, 1]);
    // Letras em .json e vídeos só contam se tiverem o nome de uma música: numa pasta normal há muitos que não são nada disto.
    const nomes = new Set(L.filter(([p]) => AUD.test(p)).map(([p]) => liso(path.parse(p).name))), sai = [];
    for (const [p, solto] of L) {
      if (!AUD.test(p) && !/\.lrc$/i.test(p)) {
        if (!LET.test(p) && !VID.test(p)) continue;
        if (!solto && !nomes.has(liso(path.parse(p).name)) && !/^lyric timing/i.test(path.basename(p))) continue;
      }
      if (ha.has(igual(p))) continue; ha.add(igual(p));
      try { const s = await fs.promises.stat(p); if (s.size > 0 && !(VID.test(p) && s.size > 2e8) && !(LET.test(p) && s.size > 2e7)) sai.push({ n: url(p), s: s.size, m: Math.floor(s.mtimeMs / 1000) }); } catch {}
    }
    // Um disco desligado não pode fazer desaparecer a biblioteca: nesse caso não se responde.
    return falta.length ? { falta: falta.map(url), L: sai } : { falta: [], L: sai };
  }
}

// Músicas que chegam do iPhone. Escreve-se só na pasta própria, aos pedaços, e o nome verdadeiro só aparece com o ficheiro completo. Nunca substitui nada.
const RESERVADO = /^(con|prn|aux|nul|com\d|lpt\d)$/i;
class Chegada {
  constructor(casa) { this.casa = casa; }
  nome(n) {
    n = String(n).split(/[\\/]/).pop().replace(/[<>:"|?*\u0000-\u001f]/g, '_').trim(); const e = path.extname(n); let b = n.slice(0, -e.length || undefined).replace(/^[. ]+|[. ]+$/g, '').slice(0, 150);
    if (!e || !AUD.test(n)) return null; if (!b || RESERVADO.test(b.split('.')[0])) b = '_' + b; return b + e.toLowerCase();
  }
  livre() { try { fs.mkdirSync(this.casa, { recursive: true }); const s = fs.statfsSync(this.casa); return s.bavail * s.bsize; } catch { return -1; } }
  meio(n, tam) { return path.join(this.casa, `${n}.${tam}.parte`); }
  tamanho(p) { try { return fs.statSync(p).size; } catch { return -1; } }
  // Quanto já cá está: permite continuar de onde parou.
  ha(o) { const n = this.nome(o.n), tam = Math.floor(+o.tam); if (!n || !(tam > 0)) return null; if (this.tamanho(path.join(this.casa, n)) === tam) return { feito: true, p: url(path.join(this.casa, n)) }; const x = this.tamanho(this.meio(n, tam)); if (x >= tam) { fs.rmSync(this.meio(n, tam), { force: true }); return { o: 0 }; } return { o: Math.max(0, x) }; }
  async junta(o) {
    const n = this.nome(o.n), tam = Math.floor(+o.tam); if (!n || !(tam > 0)) return null;
    fs.mkdirSync(this.casa, { recursive: true }); const m = this.meio(n, tam), b = Buffer.from(String(o.b), 'base64'), ha = Math.max(0, this.tamanho(m));
    if (!b.length || +o.o !== ha || ha + b.length > tam) return null;
    await fs.promises.appendFile(m, b); if (ha + b.length < tam) return { o: ha + b.length };
    if (this.tamanho(m) !== tam) { fs.rmSync(m, { force: true }); return null; }
    const e = path.extname(n), base = n.slice(0, -e.length); let f = path.join(this.casa, n); for (let i = 2; fs.existsSync(f); i++) f = path.join(this.casa, `${base} (${i})${e}`);
    await fs.promises.rename(m, f); return { feito: true, p: url(f) };
  }
}
module.exports = { Pasta, Chegada, AUD, LET, VID, url };
