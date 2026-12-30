/* O que no iPhone é feito em Swift, aqui é feito com o som do Chromium. Mesmas mensagens, por isso a página é a mesma. */
(() => {
  const P = window.pcNativo; window.PC = true;
  const url = n => '/ficheiros/' + n.split('/').map(encodeURIComponent).join('/');
  const LN = m => window.LN && window.LN(m);
  const novo = () => { const a = new Audio(); a.preload = 'auto'; a._f = 1; a._g = 1; return a; };
  let I = [], ix = 0, V = 0, op = { mistura: 0 }, vol = 1, A = null, S = null, quer = false, nAb = 0, bat = 0; const sai = new Set();
  const poe = a => { a.volume = Math.max(0, Math.min(1, vol * a._g * a._f)); };
  const larga = a => { if (!a) return; clearInterval(a._t); sai.delete(a); a.onended = a.onerror = a.onloadedmetadata = null; a.pause(); a.removeAttribute('src'); a.load(); };
  // Sobe ou desce o som sem saltos (curva de potência constante).
  const fade = (a, ate, seg, fim) => { clearInterval(a._t); const de = a._f, t0 = performance.now(); a._t = setInterval(() => { const x = Math.min(1, (performance.now() - t0) / 1000 / seg); a._f = ate > de ? de + (ate - de) * Math.sin(x * Math.PI / 2) : ate + (de - ate) * Math.cos(x * Math.PI / 2); poe(a); if (x === 1) { clearInterval(a._t); fim && fim(); } }, 30); };
  // Para o Discord: só quando muda a música, se pausa ou se salta no tempo.
  let agS = '', agI = 0; const agora = p => { const x = A && I[ix], t = A?.currentTime || 0, i = Date.now() - t * 1000, k = x ? x.id + p + x.ti + x.q + x.c + (I[ix + 1]?.c || '') + (A.duration > 0) : ''; if (k === agS && (!p || Math.abs(i - agI) < 1500)) return; agS = k; agI = i; P.pede('agora', x ? { ti: x.ti, ar: x.ar, al: x.al, ql: x.q, c: x.c, cs: I[ix + 1]?.c || '', t, d: A.duration || 0, p } : { nada: true }); };
  const est = (e = 'estado', f = 0) => { const p = !!A && !A.paused; P.pede('tocando', { sim: p }); agora(p); LN({ e, v: V, i: ix, id: I[ix]?.id || '', t: A?.currentTime || 0, d: A && isFinite(A.duration) ? A.duration : 0, p, f }); };
  const esquece = () => { if (S) { larga(S.a); S = null; } }, cala = () => { for (const a of [...sai]) larga(a); };
  const liga = a => { a.onended = () => { if (a === A) acabou(); }; };
  function abrir(i, toca, t = 0, fundir = 0, falhas = 0) {
    if (!I[i]) return; const x = I[i], n = ++nAb; quer = toca; let a;
    if (S && S.id === x.id) { a = S.a; S = null; } else { esquece(); a = novo(); a.src = url(x.f); }
    cala(); a._g = x.g; const velho = A, junta = fundir > 0 && toca && velho && !velho.paused; ix = i;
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
    const x = I[ix + 1], d = A.duration, r = d - A.currentTime, m = op.mistura || 0; if (!x || op.repetir || op.fim || !(d > 0)) return;
    if (r < Math.max(20, m + 12) && !S) { const a = novo(); a._g = x.g; poe(a); a.src = url(x.f); S = { id: x.id, a }; }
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
    fila(d) { V = d.v; if (d.manter && A && I[ix]) { const id = I[ix].id, k = d.itens[d.i]?.id === id ? d.i : d.itens.findIndex(x => x.id === id); if (k >= 0) { I = d.itens; ix = k; } else { I = [I[ix], ...d.itens.slice(Math.max(0, d.i) + 1)]; ix = 0; } if (S && I[ix + 1]?.id !== S.id) esquece(); A._g = I[ix].g; poe(A); return est(); } I = d.itens; abrir(d.i, d.tocar, d.t); },
    opcoes(d) { op = d; }, volume(d) { vol = d.v; if (A) poe(A); sai.forEach(poe); },
    tocar() { quer = true; if (A) A.play().then(() => est(), () => est()); }, pausar() { quer = false; cala(); if (A) { A.pause(); clearInterval(A._t); A._f = 1; poe(A); } est(); },
    ir(d) { if (!A) return; if (S && S.m) S.m = 0; A.currentTime = Math.max(0, Math.min(d.t, (A.duration || 1e9) - .3)); est(); }, parar() { nAb++; esquece(); cala(); larga(A); A = null; I = []; P.pede('tocando', { sim: false }); agora(false); },
    // Ao trocar de versão a página recomeça: a música continua onde estava.
    estado() { let g = null; try { g = JSON.parse(localStorage.getItem('pc-antes')); localStorage.removeItem('pc-antes'); } catch (e) {} if (g && g.I && Date.now() - g.q < 30000) { I = g.I; V = 0; abrir(g.ix, g.p, g.t); return { id: I[g.ix].id, ids: I.map(x => x.id), i: g.ix, t: g.t, d: g.d, p: g.p, v: 0 }; } return null; },
    async atualizar() { if (A && I[ix]) localStorage.setItem('pc-antes', JSON.stringify({ I, ix, t: A.currentTime, d: A.duration || 0, p: !A.paused, q: Date.now() })); return P.pede('atualizar', {}); },
    sistema: () => ({ luz: true, pc: true, discord: true, capas: true, sinc: true, traz: true, cor: true, inteiro: true }), batida: d => batida(d.n), async faltam(d) { const x = I[ix], r = []; if (!x) return r; agora(!!A && !A.paused || quer); for (const c of new Set([x.c, I[ix + 1]?.c])) if (c && d.ids.includes(c) && await P.pede('faltacapa', { c })) r.push(c); return r; }, medir: () => null, apagar: () => true,
  };
  for (const c of ['bloqueio', 'todas', 'barra', 'vibra', 'toques', 'atalhos', 'inclina', 'cheio', 'registo']) M[c] = () => true;
  window.webkit = { messageHandlers: { leitor: { postMessage: async d => M[d.c] ? M[d.c](d) : P.pede(d.c, d) } } };
  P.ouve(m => { if (m.e === 'botao') { const b = document.querySelector({ prev: '#pv', pp: '#pp', next: '#nx' }[m.a]); if (b) b.click(); } else LN(m); });
  // Largar pastas ou músicas em cima da janela
  window.pcLarga = async fs => { const s = [], r = []; for (const f of fs) { const p = P.caminho(f); if (p && (/\.(mp3|m4a|aac|flac|wav|ogg|opus|mp4|mov|m4v)$/i.test(f.name) || !f.type && !/\.[a-z0-9]{2,5}$/i.test(f.name))) s.push(p); else r.push(f); } return { n: s.length ? await P.pede('juntar', { ps: s }) : 0, r, s: s.length }; };
  // A barra da janela é a própria app: arrasta-se por cima, e os botões do Windows mudam de cor com o fundo.
  addEventListener('DOMContentLoaded', () => { const b = document.createElement('div'); b.id = 'pcbar'; document.body.append(b); const esc = matchMedia('(prefers-color-scheme:dark)'); let a; const cor = () => { const c = document.body.classList.contains('fso') || (document.documentElement.dataset.theme || (esc.matches ? 'dark' : 'light')) === 'dark'; if (c !== a) { a = c; P.pede('cor', { claro: c }); } }; new MutationObserver(cor).observe(document.body, { attributes: true, attributeFilter: ['class'] }); new MutationObserver(cor).observe(document.documentElement, { attributes: true, attributeFilter: ['data-theme'] }); esc.addEventListener('change', cor); cor(); });
})();
