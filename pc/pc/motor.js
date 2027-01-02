/* O que no iPhone é feito em Swift, aqui é feito com o som do Chromium. Mesmas mensagens, por isso a página é a mesma. */
(() => {
  const P = window.pcNativo; window.PC = true;
  // Um GIF pequeno (até 128 px e 250 KB) a partir do original, para caber num emoji do Discord.
  const gifPequeno = (() => {
    const MAX = 250000, pausa = () => new Promise(r => setTimeout(r, 0));
    // Paleta por corte mediano, em cores de 15 bits
    function paleta(F, n) {
      const H = new Float64Array(32768); for (const { p } of F) for (let i = 0; i < p.length; i += 4) H[(p[i] >> 3) << 10 | (p[i + 1] >> 3) << 5 | p[i + 2] >> 3]++;
      const C = []; for (let c = 0; c < 32768; c++) if (H[c]) C.push(c); const ch = (c, k) => c >> (10 - 5 * k) & 31;
      const caixa = L => { let w = 0, e = 0, m = 0; for (const c of L) w += H[c]; for (let k = 0; k < 3; k++) { let a = 31, b = 0; for (const c of L) { const v = ch(c, k); if (v < a) a = v; if (v > b) b = v; } if (b - a > m) { m = b - a; e = k; } } return { L, w, e, v: m * Math.sqrt(w) }; };
      const X = [caixa(C)];
      while (X.length < n) { let j = 0; for (let i = 1; i < X.length; i++) if (X[i].v > X[j].v) j = i; const b = X[j]; if (!b.v) break; b.L.sort((x, y) => ch(x, b.e) - ch(y, b.e)); let s = 0, k = 0; while (k < b.L.length - 1 && s < b.w / 2) s += H[b.L[k++]]; k = Math.max(1, k); X.splice(j, 1, caixa(b.L.slice(0, k)), caixa(b.L.slice(k))); }
      const P = X.map(b => { const s = [0, 0, 0]; for (const c of b.L) for (let k = 0; k < 3; k++) s[k] += ch(c, k) * H[c]; return s.map(v => Math.min(255, Math.round(v / b.w * 255 / 31))); }), M = new Uint8Array(32768);
      for (const c of C) { const r = ch(c, 0) * 255 / 31, g = ch(c, 1) * 255 / 31, a = ch(c, 2) * 255 / 31; let d = 1e9; P.forEach((q, i) => { const x = (q[0] - r) ** 2 * 3 + (q[1] - g) ** 2 * 6 + (q[2] - a) ** 2; if (x < d) { d = x; M[c] = i; } }); }
      return { P, M };
    }
    function lzw(I, bits, o) {
      const lim = 1 << bits, D = new Map(); let sz = bits + 1, nx = lim + 2, ac = 0, nb = 0, bl = []; o.push(bits);
      const byte = b => { bl.push(b); if (bl.length === 255) { o.push(255, ...bl); bl = []; } }, sai = c => { ac |= c << nb; nb += sz; while (nb >= 8) { byte(ac & 255); ac >>>= 8; nb -= 8; } };
      sai(lim); let a = I[0];
      for (let i = 1; i < I.length; i++) { const k = I[i], q = a << 8 | k, v = D.get(q); if (v !== undefined) { a = v; continue; } sai(a); if (nx < 4096) { D.set(q, nx); if (nx === 1 << sz) sz++; nx++; } else { sai(lim); D.clear(); sz = bits + 1; nx = lim + 2; } a = k; }
      sai(a); sai(lim + 1); if (nb) byte(ac & 255); if (bl.length) o.push(bl.length, ...bl); o.push(0);
    }
    async function faz(F, l, n) {
      const { P, M } = paleta(F, n), vaz = P.length; let bits = 2; while (1 << bits < vaz + 1) bits++;
      const o = [71, 73, 70, 56, 57, 97, l, 0, l, 0, 0xf0 | bits - 1, 0, 0]; for (let i = 0; i < 1 << bits; i++) o.push(...(P[i] || [0, 0, 0]));
      o.push(33, 255, 11, ...[...'NETSCAPE2.0'].map(c => c.charCodeAt(0)), 3, 1, 0, 0, 0); const visto = new Int16Array(l * l).fill(-1); let t = 0, dado = 0;
      for (const { p, ms } of F) {
        const I = new Uint8Array(l * l); for (let i = 0; i < I.length; i++) { const c = M[(p[i * 4] >> 3) << 10 | (p[i * 4 + 1] >> 3) << 5 | p[i * 4 + 2] >> 3], v = visto[i]; if (v >= 0 && (v === c || Math.abs(P[v][0] - P[c][0]) + Math.abs(P[v][1] - P[c][1]) + Math.abs(P[v][2] - P[c][2]) < 14)) I[i] = vaz; else { I[i] = c; visto[i] = c; } }
        t += ms; const cs = Math.max(2, Math.round(t / 10) - dado); dado += cs; o.push(33, 249, 4, 5, cs & 255, cs >> 8, vaz, 0, 44, 0, 0, 0, 0, l, 0, l, 0, 0); lzw(I, bits, o); if (o.length > MAX) return null; await pausa();
      }
      o.push(59); return o.length > MAX ? null : Uint8Array.from(o);
    }
    return async b64 => {
      const data = Uint8Array.from(atob(b64), c => c.charCodeAt(0)), D = new ImageDecoder({ data, type: 'image/gif' }); await D.tracks.ready; await D.completed; const T = D.tracks.selectedTrack, Q = []; if (!T || T.frameCount < 2) return null;
      const tela = (s, w, h, l) => { const c = new OffscreenCanvas(l, l), x = c.getContext('2d', { willReadFrequently: true }), m = Math.min(w, h); x.fillStyle = '#000'; x.fillRect(0, 0, l, l); x.imageSmoothingQuality = 'high'; x.drawImage(s, (w - m) / 2, (h - m) / 2, m, m, 0, 0, l, l); return { c, x }; };
      let tot = 0; for (let i = 0; i < T.frameCount && tot < 15000; i++) { const { image: v } = await D.decode({ frameIndex: i }), ms = Math.max(20, (v.duration || 1e5) / 1000); tot += ms; const u = Q[Q.length - 1]; if (u && u.ms < 60) u.ms += ms; else Q.push({ c: tela(v, v.displayWidth, v.displayHeight, 128).c, ms }); v.close(); }
      D.close(); if (Q.length < 2) return null;
      for (const [l, n, k] of [[128, 255, 1], [128, 128, 1], [128, 96, 2], [112, 64, 2], [96, 64, 2], [96, 48, 3], [80, 32, 4], [64, 32, 6]]) {
        const F = []; for (let i = 0; i < Q.length; i += k) F.push({ p: tela(Q[i].c, 128, 128, l).x.getImageData(0, 0, l, l).data, ms: Q.slice(i, i + k).reduce((s, x) => s + x.ms, 0) });
        if (F.length < 2) break; const g = await faz(F, l, n); if (g) { let s = ''; for (let i = 0; i < g.length; i += 8192) s += String.fromCharCode(...g.subarray(i, i + 8192)); return btoa(s); }
      }
      return null;
    };
  })();
  const url = n => '/ficheiros/' + n.split('/').map(encodeURIComponent).join('/');
  const LN = m => window.LN && window.LN(m);
  const novo = () => { const a = new Audio(); a.preload = 'auto'; a._f = 1; a._g = 1; return a; };
  let I = [], ix = 0, V = 0, op = { mistura: 0 }, vol = 1, A = null, S = null, quer = false, nAb = 0, bat = 0; const sai = new Set();
  // Velocidade de cada música: por gosto, o tom muda com ela (como uma fita) ou fica igual.
  let K = null; const anda = (a, x) => { a._v = x.v || 1; a.preservesPitch = a._v !== 1 && !x.vt; a.defaultPlaybackRate = a._v; if (a.playbackRate !== a._v) a.playbackRate = a._v; };
  const poe = a => { a.volume = Math.max(0, Math.min(1, vol * a._g * a._f)); };
  const larga = a => { if (!a) return; clearInterval(a._t); sai.delete(a); a.onended = a.onerror = a.onloadedmetadata = null; a.pause(); a.removeAttribute('src'); a.load(); };
  // Sobe ou desce o som sem saltos (curva de potência constante).
  const fade = (a, ate, seg, fim) => { clearInterval(a._t); const de = a._f, t0 = performance.now(); a._t = setInterval(() => { const x = Math.min(1, (performance.now() - t0) / 1000 / seg); a._f = ate > de ? de + (ate - de) * Math.sin(x * Math.PI / 2) : ate + (de - ate) * Math.cos(x * Math.PI / 2); poe(a); if (x === 1) { clearInterval(a._t); fim && fim(); } }, 30); };
  // Para o Discord: só quando muda a música, se pausa ou se salta no tempo.
  let agS = '', agI = 0; const agora = p => { const x = A && I[ix], v = A?._v || 1, t = (A?.currentTime || 0) / v, i = Date.now() - t * 1000, k = x ? x.id + p + v + x.ti + x.q + x.c + (I[ix + 1]?.c || '') + (A.duration > 0) : ''; if (k === agS && (!p || Math.abs(i - agI) < 1500)) return; agS = k; agI = i; P.pede('agora', x ? { ti: x.ti, ar: x.ar, al: x.al, ql: x.q, c: x.c, cs: I[ix + 1]?.c || '', t, d: (A.duration || 0) / v, p } : { nada: true }); };
  const est = (e = 'estado', f = 0) => { const p = !!A && !A.paused; P.pede('tocando', { sim: p }); agora(p); LN({ e, v: V, i: ix, id: I[ix]?.id || '', t: A?.currentTime || 0, d: A && isFinite(A.duration) ? A.duration : 0, p, f }); };
  const esquece = () => { if (S) { larga(S.a); S = null; } }, cala = () => { for (const a of [...sai]) larga(a); };
  const liga = a => { a.onended = () => { if (a === A) acabou(); }; };
  function abrir(i, toca, t = 0, fundir = 0, falhas = 0) {
    if (!I[i]) return; const x = I[i], n = ++nAb; quer = toca; let a;
    if (S && S.id === x.id) { a = S.a; S = null; } else { esquece(); a = novo(); a.src = url(x.f); }
    cala(); if (K && K.id !== x.id) K = null; a._g = x.g; anda(a, x); const velho = A, junta = fundir > 0 && toca && velho && !velho.paused; ix = i;
    if (!junta) { if (velho) larga(velho); A = a; a._f = 1; poe(a); }
    const falha = () => { if (n !== nAb) return; LN({ e: 'erro', id: x.id }); larga(a); if (A === a) A = null; if (toca && falhas < 5 && I[i + 1]) abrir(i + 1, true, 0, 0, falhas + 1); else { if (A) larga(A); A = null; est(); } };
    const pronto = () => {
      if (n !== nAb) return larga(a);
      if (junta) { a._f = 0; poe(a); A = a; sai.add(velho); velho.onended = null; fade(velho, 0, fundir, () => larga(velho)); fade(a, 1, fundir); }
      if (t > 0) a.currentTime = Math.min(t, Math.max(0, a.duration - 1));
      liga(a); const diz = () => { if (n === nAb) est('mudou', junta ? fundir : 0); };
      if (quer) a.play().then(diz, () => { if (n === nAb && a.error) falha(); else diz(); }); else diz();
    };
    a.onerror = falha; if (a.readyState >= 1) pronto(); else a.onloadedmetadata = () => { a.onloadedmetadata = null; pronto(); };
  }
  function acabou() {
    if (op.repetir) { A.currentTime = 0; A.play(); return est(); }
    if (op.fim) { op.fim = false; LN({ e: 'dormiu' }); return est(); }
    if (I[ix + 1]) abrir(ix + 1, true); else { P.pede('tocando', { sim: false }); agora(false); LN({ e: 'fim', v: V }); }
  }
  setInterval(() => {
    if (op.dormir && Date.now() >= op.dormir) { op.dormir = 0; M.pausar(); LN({ e: 'dormiu' }); }
    if (!A || A.paused) return; if (++bat % 5 === 0) est();
    if (K && K.id === I[ix]?.id) { const f = (K.b - A.currentTime) / A._v; if (f < .12 && f > -.5 && !K.m) { const k = K, a = A; k.m = 1; setTimeout(() => { k.m = 0; if (K === k && A === a && !a.paused) { a.currentTime = k.a; est(); } }, Math.max(0, f * 1000)); } return; }
    const x = I[ix + 1], d = A.duration / A._v, r = d - A.currentTime / A._v, m = op.mistura || 0; if (!x || op.repetir || op.fim || !(d > 0)) return;
    if (r < Math.max(20, m + 12) && !S) { const a = novo(); a._g = x.g; poe(a); a.src = url(x.f); anda(a, x); S = { id: x.id, a }; }
    if (m > 0 && !x.j && d > m * 3) { if (r <= m && r > .4) abrir(ix + 1, true, 0, Math.min(m, r)); }
    // Sem mistura: a seguinte arranca no instante em que esta acaba, já carregada.
    else if (r < .25 && r > 0 && S && S.a.readyState >= 3 && !S.m) { const s = S; s.m = 1; setTimeout(() => { if (S === s && A && !A.paused && I[ix + 1]?.id === s.id) { const v = A; S = null; v.onended = null; A = s.a; A._f = 1; poe(A); liga(A); nAb++; ix++; A.play(); setTimeout(() => larga(v), 400); est('mudou'); } }, Math.max(0, r * 1000 - 12)); }
  }, 80);
  // Graves de cada instante, 30 por segundo: o mesmo cálculo do iPhone, para a luz ao ritmo.
  const guardadas = new Map(); async function batida(n) {
    if (guardadas.has(n)) return guardadas.get(n); const b = await (await fetch(url(n))).arrayBuffer(), sr = 8000, c = await new OfflineAudioContext(1, 1, sr).decodeAudioData(b), L = c.getChannelData(0), D = c.numberOfChannels > 1 ? c.getChannelData(1) : null;
    const w = 2 * Math.PI * 130 / sr, al = Math.sin(w) / (2 * .7071), a0 = 1 + al, b0 = (1 - Math.cos(w)) / 2 / a0, b1 = (1 - Math.cos(w)) / a0, a1 = -2 * Math.cos(w) / a0, a2 = (1 - al) / a0, pv = sr / 30, s = new Float64Array(Math.floor(L.length / pv) + 1); let p1 = 0, p2 = 0, q1 = 0, q2 = 0;
    for (let i = 0; i < L.length; i++) { const x = D ? (L[i] + D[i]) / 2 : L[i], y = b0 * x + p1; p1 = b1 * x - a1 * y + p2; p2 = b0 * x - a2 * y; const z = b0 * y + q1; q1 = b1 * y - a1 * z + q2; q2 = b0 * y - a2 * z; s[Math.floor(i / pv)] += z * z; }
    const e = s.map(v => Math.sqrt(v / pv)), alto = e.slice().sort()[Math.floor(e.length * .97)]; let t = ''; for (const v of e) t += String.fromCharCode(alto > .0005 ? Math.floor(255 * Math.min(1, v / alto)) : 0);
    const r = btoa(t); if (guardadas.size > 30) guardadas.delete(guardadas.keys().next().value); guardadas.set(n, r); return r;
  }
  const M = {
    async lista() { const r = await P.pede('lista', {}); window.pcFalta = r.falta; const c = JSON.stringify(r.falta); if (r.falta.length && c !== M._f) { M._f = c; setTimeout(() => window.pcAviso && pcAviso(r.falta), 400); } if (!r.falta.length) M._f = ''; return r.falta.length ? r.L.concat((window.pcTem ? pcTem() : []).filter(n => r.falta.some(f => n.startsWith(f + '/'))).map(n => ({ n, s: 1, m: 0 }))) : r.L; },
    duracao: d => new Promise(r => { const a = new Audio(); a.preload = 'metadata'; const f = v => { a.removeAttribute('src'); r(v); }; a.onloadedmetadata = () => f(isFinite(a.duration) ? a.duration : 0); a.onerror = () => f(0); a.src = url(d.n); }),
    fila(d) { V = d.v; if (d.manter && A && I[ix]) { const id = I[ix].id, k = d.itens[d.i]?.id === id ? d.i : d.itens.findIndex(x => x.id === id); if (k >= 0) { I = d.itens; ix = k; } else { I = [I[ix], ...d.itens.slice(Math.max(0, d.i) + 1)]; ix = 0; } if (S && I[ix + 1]?.id !== S.id) esquece(); A._g = I[ix].g; poe(A); anda(A, I[ix]); return est(); } I = d.itens; abrir(d.i, d.tocar, d.t); },
    opcoes(d) { op = d; }, volume(d) { vol = d.v; if (A) poe(A); sai.forEach(poe); },
    tocar() { quer = true; if (A) A.play().then(() => est(), () => est()); }, pausar() { quer = false; cala(); if (A) { A.pause(); clearInterval(A._t); A._f = 1; poe(A); } est(); },
    ir(d) { if (!A) return; if (S && S.m) S.m = 0; A.currentTime = Math.max(0, Math.min(d.t, (A.duration || 1e9) - .3)); est(); }, // Para tocar certo com o iPhone: onde vai ao certo, e andar um nada mais depressa ou mais devagar.
    pos: () => ({ t: A ? A.currentTime : 0 }), ritmo(d) { if (!A) return; const v = (A._v || 1) * d.v; if (Math.abs(A.playbackRate - v) > .0004) A.playbackRate = v; },
    laco(d) { K = d.sim && I[ix] ? { id: I[ix].id, a: d.a, b: d.b } : null; esquece(); },
    parar() { nAb++; esquece(); cala(); larga(A); A = null; I = []; P.pede('tocando', { sim: false }); agora(false); },
    // Ao trocar de versão a página recomeça: a música continua onde estava.
    estado() { let g = null; try { g = JSON.parse(localStorage.getItem('pc-antes')); localStorage.removeItem('pc-antes'); } catch (e) {} if (g && g.I && Date.now() - g.q < 30000) { I = g.I; V = 0; abrir(g.ix, g.p, g.t); return { id: I[g.ix].id, ids: I.map(x => x.id), i: g.ix, t: g.t, d: g.d, p: g.p, v: 0 }; } return null; },
    async atualizar() { if (A && I[ix]) localStorage.setItem('pc-antes', JSON.stringify({ I, ix, t: A.currentTime, d: A.duration || 0, p: !A.paused, q: Date.now() })); return P.pede('atualizar', {}); },
    sistema: () => ({ luz: true, pc: true, discord: true, capas: true, sinc: true, traz: true, cor: true, inteiro: true, gif: true, vel: true, laco: true }), batida: d => batida(d.n), async faltam(d) { const x = I[ix], r = []; if (!x) return r; agora(!!A && !A.paused || quer); for (const c of new Set([x.c, I[ix + 1]?.c])) if (c && d.ids.includes(c) && await P.pede('faltacapa', { c })) r.push(c); return r; },
    async faltagif(d) { const r = []; for (const c of new Set([I[ix]?.c, I[ix + 1]?.c])) if (c && d.ids.includes(c) && await P.pede('faltagif', { c })) r.push(c); return r; },
    async capagif(d) { const b = await gifPequeno(d.b).catch(() => null); if (b) await P.pede('capagif', { id: d.id, b }); return !!b; }, medir: () => null, apagar: () => true,
  };
  for (const c of ['bloqueio', 'todas', 'barra', 'vibra', 'toques', 'atalhos', 'inclina', 'cheio', 'registo']) M[c] = () => true;
  window.webkit = { messageHandlers: { leitor: { postMessage: async d => M[d.c] ? M[d.c](d) : P.pede(d.c, d) } } };
  P.ouve(m => { if (m.e === 'botao') { const b = document.querySelector({ prev: '#pv', pp: '#pp', next: '#nx' }[m.a]); if (b) b.click(); } else LN(m); });
  // Largar pastas ou músicas em cima da janela
  window.pcLarga = async fs => { const s = [], r = []; for (const f of fs) { const p = P.caminho(f); if (p && (/\.(mp3|m4a|aac|flac|wav|ogg|opus|mp4|mov|m4v)$/i.test(f.name) || !f.type && !/\.[a-z0-9]{2,5}$/i.test(f.name))) s.push(p); else r.push(f); } return { n: s.length ? await P.pede('juntar', { ps: s }) : 0, r, s: s.length }; };
  // A barra da janela é a própria app: arrasta-se por cima, e os botões do Windows mudam de cor com o fundo.
  addEventListener('DOMContentLoaded', () => { const b = document.createElement('div'); b.id = 'pcbar'; document.body.append(b); const esc = matchMedia('(prefers-color-scheme:dark)'); let a; const cor = () => { const c = document.body.classList.contains('fso') || (document.documentElement.dataset.theme || (esc.matches ? 'dark' : 'light')) === 'dark'; if (c !== a) { a = c; P.pede('cor', { claro: c }); } }; new MutationObserver(cor).observe(document.body, { attributes: true, attributeFilter: ['class'] }); new MutationObserver(cor).observe(document.documentElement, { attributes: true, attributeFilter: ['data-theme'] }); esc.addEventListener('change', cor); cor(); });
})();
