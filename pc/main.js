// App para Windows: a mesma interface do iPhone, com as pastas, o som e os botões do PC.
const { app, BrowserWindow, protocol, ipcMain, dialog, nativeTheme, nativeImage, net, shell, powerSaveBlocker, screen, Menu, session, safeStorage } = require('electron');
const fs = require('fs'), path = require('path');
const { Pasta, Chegada } = require('./pasta'), { Atualiza, Nucleo } = require('./atualiza'), { Discord } = require('./discord'), { Capas, Gifs } = require('./capas'), { Sinc } = require('./sinc'), { Cor } = require('./cor');
const ID = 'pt.tuga.leitor', WIN = process.platform === 'win32';
const ARR = global.ARRANQUE;
app.setAppUserModelId(ID);
app.commandLine.appendSwitch('autoplay-policy', 'no-user-gesture-required');
protocol.registerSchemesAsPrivileged([{ scheme: 'leitor', privileges: { standard: true, secure: true, supportFetchAPI: true, stream: true, codeCache: true } }]);

// Definições: um ficheiro pequeno, escrito de forma a nunca ficar a meio.
const escreve = (f, t) => { fs.writeFileSync(f + '.tmp', t); fs.renameSync(f + '.tmp', f); };
const def = { f: path.join(app.getPath('userData'), 'definicoes.json'), o: null,
  ler(k, v) { if (!this.o) { try { this.o = JSON.parse(fs.readFileSync(this.f, 'utf8')); } catch { this.o = {}; } } return this.o[k] ?? v; },
  guardar(x) { this.ler(''); Object.assign(this.o, x); try { fs.mkdirSync(path.dirname(this.f), { recursive: true }); escreve(this.f, JSON.stringify(this.o)); } catch {} } };
const pasta = new Pasta(def), copia = () => path.join(app.getPath('userData'), 'biblioteca.json'), base = path.join(ARR.recursos, 'web');
const chega = new Chegada(path.join(app.getPath('music'), 'Player'));
let win, atu, nuc, dc, sinc, cor, acordado = null, toca = false, aceso = null;

const TIPOS = { html: 'text/html; charset=utf-8', js: 'text/javascript; charset=utf-8', css: 'text/css; charset=utf-8', json: 'application/json; charset=utf-8', lrc: 'text/plain; charset=utf-8', woff2: 'font/woff2', jpg: 'image/jpeg', png: 'image/png', mp3: 'audio/mpeg', m4a: 'audio/mp4', aac: 'audio/aac', flac: 'audio/flac', wav: 'audio/wav', ogg: 'audio/ogg', opus: 'audio/ogg', mp4: 'video/mp4', m4v: 'video/mp4', mov: 'video/quicktime' };
const tipo = f => TIPOS[path.extname(f).slice(1).toLowerCase()] || 'application/octet-stream', nada = () => new Response('', { status: 404 });

// Lê aos poucos e a partir de qualquer ponto: um WAV de 60 MB começa logo e salta sem esperar.
async function entrega(f, pedido) {
  let h; try { h = await fs.promises.open(f, 'r'); } catch { return nada(); }
  const tam = (await h.stat()).size, m = /^bytes=(\d*)-(\d*)$/.exec(pedido.headers.get('range') || '');
  let a = 0, b = tam - 1;
  if (m && (m[1] || m[2])) { if (m[1]) { a = +m[1]; if (m[2]) b = Math.min(b, +m[2]); } else a = Math.max(0, tam - +m[2]); }
  if (a > b) { await h.close(); return new Response('', { status: 416, headers: { 'Content-Range': `bytes */${tam}` } }); }
  let p = a, fechado = false; const fecha = () => { if (!fechado) { fechado = true; h.close().catch(() => {}); } };
  const corpo = new ReadableStream({ async pull(c) { try { const n = Math.min(262144, b - p + 1); if (n <= 0) { fecha(); return c.close(); } const { bytesRead, buffer } = await h.read(Buffer.allocUnsafe(n), 0, n, p); if (!bytesRead) { fecha(); return c.close(); } p += bytesRead; c.enqueue(new Uint8Array(buffer.buffer, buffer.byteOffset, bytesRead)); } catch (e) { fecha(); try { c.error(e); } catch {} } }, cancel: fecha }, { highWaterMark: 1 });
  return new Response(corpo, { status: m ? 206 : 200, headers: { 'Content-Type': tipo(f), 'Content-Length': String(b - a + 1), 'Accept-Ranges': 'bytes', 'Cache-Control': 'no-cache', ...(m ? { 'Content-Range': `bytes ${a}-${b}/${tam}` } : {}) } });
}
async function serve(pedido) {
  const u = new URL(pedido.url); if (u.host !== 'app') return nada();
  let c; try { c = decodeURIComponent(u.pathname); } catch { return nada(); }
  if (c.startsWith('/ficheiros/')) { const f = pasta.permitido(c.slice(11)); return f ? entrega(f, pedido) : nada(); }
  const r = c.startsWith('/pc/') ? path.join(__dirname, 'pc') : c.startsWith('/catalogo/') ? path.join(ARR.recursos, 'catalogo') : atu.pasta;
  const rel = c === '/' ? 'index.html' : c.startsWith('/pc/') ? c.slice(4) : c.startsWith('/catalogo/') ? c.slice(10) : c.slice(1), f = path.join(r, rel);
  if (!f.startsWith(r + path.sep)) return nada();
  if (rel !== 'index.html' || r !== atu.pasta) return entrega(f, pedido);
  // A página é a mesma do iPhone; antes dela entra só o que é do PC.
  let h; try { h = await fs.promises.readFile(f, 'utf8'); } catch { return nada(); }
  return new Response(h.replace('<head>', '<head><link rel="stylesheet" href="/pc/pc.css"><script src="/pc/motor.js"></script>'), { headers: { 'Content-Type': TIPOS.html, 'Cache-Control': 'no-store' } });
}

const diz = m => { if (win && !win.isDestroyed()) win.webContents.send('diz', m); };
const abre = () => win.loadURL('leitor://app/');
function cores(o) { if (WIN && win) try { win.setTitleBarOverlay({ color: '#00000000', symbolColor: o.claro ? '#ffffff' : '#16181d', height: 34 }); } catch {} }

// Botões na pré-visualização da barra de tarefas
const icone = n => nativeImage.createFromPath(path.join(__dirname, 'pc', `${n}-${nativeTheme.shouldUseDarkColors ? 'claro' : 'escuro'}.png`));
function tarefas() { if (WIN && win) win.setThumbarButtons([['prev', 'Previous', 'anterior'], ['pp', toca ? 'Pause' : 'Play', toca ? 'pausa' : 'toca'], ['next', 'Next', 'seguinte']].map(([a, t, i]) => ({ tooltip: t, icon: icone(i), click: () => diz({ e: 'botao', a }) }))); }

// As duas partes procuram ao mesmo tempo, para nunca ficar uma nova com a outra antiga.
async function procura(ja = true) { const [a, b] = await Promise.all([atu.procurar(!!ja), nuc.procurar(!!ja)]); return [a, b].includes('nova') ? 'nova' : [a, b].includes('ipa') ? 'ipa' : [a, b].includes('erro') ? 'erro' : 'atual'; }
function ecraAceso() { const q = toca && !!win && !win.isDestroyed() && win.isFullScreen(); if (q && aceso === null) aceso = powerSaveBlocker.start('prevent-display-sleep'); else if (!q && aceso !== null) { powerSaveBlocker.stop(aceso); aceso = null; } }
const COMANDOS = {
  lista: () => pasta.lista(),
  pastas: () => pasta.pastas,
  tirar: o => { pasta.tirar(String(o.p)); return true; },
  juntar: o => pasta.juntar((Array.isArray(o.ps) ? o.ps : []).filter(p => typeof p === 'string' && path.isAbsolute(p))),
  async escolher(o) {
    const r = await dialog.showOpenDialog(win, o.pasta ? { title: 'Choose your music folder', defaultPath: app.getPath('music'), properties: ['openDirectory', 'multiSelections'] }
      : { title: 'Add songs', defaultPath: app.getPath('music'), properties: ['openFile', 'multiSelections'], filters: [{ name: 'Songs and lyrics', extensions: ['mp3', 'wav', 'flac', 'm4a', 'aac', 'ogg', 'opus', 'lrc', 'json', 'mp4'] }] });
    return r.canceled ? -1 : pasta.juntar(r.filePaths);
  },
  ultimos: () => pasta.ultimos || [],
  sincestado: () => sinc.estado, async sincprocura() { return (await sinc.procura()).map(({ id, nome, pk }) => ({ id, nome, pronto: !!pk })); }, sincpar: o => sinc.emparelha(String(o.id || ''), String(o.codigo || '')),
  sincabre: o => { sinc.forca = !!o.ja; return sinc.abre(); }, sincpede: o => sinc.pede(o.corpo), sincfecha: () => { sinc.fecha(); return true; }, sincfeito: () => sinc.feito(), sincesquece: () => sinc.esquece(),
  chegalivre: () => ({ livre: chega.livre(), casa: chega.casa }), chegaha: o => chega.ha(o), chegajunta: async o => { try { return await chega.junta(o); } catch (e) { return { erro: e.code === 'ENOSPC' ? 'cheio' : 'disco' }; } }, chegapasta: () => pasta.juntar([chega.casa]),
  mostrar: o => { const f = pasta.permitido(String(o.n)); if (f) shell.showItemInFolder(f); return !!f; },
  versao: () => { const e = atu.estado; return { ...e, n: Math.max(e.n, ARR.emUso), pronta: e.pronta || ARR.v('pronta') }; },
  procurar: procura, abriu: () => { atu.abriuBem(); ARR.aceitar(); return true; },
  atualizar: () => { if (ARR.v('pronta')) { setTimeout(() => ARR.trocar(), 150); return 'abre'; } if (atu.adotar()) setTimeout(abre, 60); return true; },
  copia: o => { escreve(copia(), String(o.texto)); return true; },
  lercopia: () => { try { return fs.readFileSync(copia(), 'utf8'); } catch { return ''; } },
  async partilhar(o) { const r = await dialog.showSaveDialog(win, { title: 'Save backup', defaultPath: path.join(app.getPath('documents'), 'Player backup.json'), filters: [{ name: 'Backup', extensions: ['json'] }] }); if (r.canceled) return false; fs.writeFileSync(r.filePath, String(o.texto)); return true; },
  tema: o => { nativeTheme.themeSource = ['light', 'dark'].includes(o.tema) ? o.tema : 'system'; return true; },
  cor: o => { cores(o); return true; },
  discord: () => dc.estado, discordpoe: o => dc.poe(o),
  discordsite: () => { shell.openExternal('https://discord.com/developers/applications'); return true; },
  agora: o => { dc.agora({ nada: !!o.nada, ti: String(o.ti || ''), ar: String(o.ar || ''), al: String(o.al || ''), ql: String(o.ql || ''), c: String(o.c || '').slice(0, 60), cs: String(o.cs || '').slice(0, 60), t: +o.t || 0, d: +o.d || 0, p: !!o.p }); },
  faltacapa: o => dc.falta(String(o.c || '')), capa: o => { dc.capas.junta(String(o.id || '').slice(0, 60), o.b); return true; },
  faltagif: o => dc.faltaGif(String(o.c || '')), capagif: o => { dc.gifs.junta(String(o.id || '').slice(0, 60), o.b); return true; },
  cor: () => cor.estado, corbot: o => cor.poeToken(o.t), corservidores: () => cor.servidores(), corescolhe: o => cor.escolhe(String(o.id)), corprepara: () => cor.prepara(), corpoe: o => { cor.poe(o.cores); return true; }, corconvite: () => { const u = cor.convite; if (u) shell.openExternal(u); return !!u; }, corsite: () => { const i = dc.id; shell.openExternal('https://discord.com/developers/applications' + (i ? `/${i}/bot` : '')); return true; },
  async discordcanal(o) { const r = await dc.capas.poe(o.u); dc.ultimo = ''; dc.manda(); return { ...dc.estado, res: r }; },
  // Modo ambiente: ecrã inteiro, e o monitor não se apaga enquanto a música toca.
  inteiro: o => new Promise(ok => { const q = !!o.sim; if (win.isFullScreen() === q) { ecraAceso(); return ok(true); } const n = q ? 'enter-full-screen' : 'leave-full-screen', f = () => { clearTimeout(t); ecraAceso(); ok(true); }, t = setTimeout(() => { win?.removeListener(n, f); f(); }, 900); win.once(n, f); win.setFullScreen(q); }),
  tocando: o => { if (toca === !!o.sim) return; toca = !!o.sim; tarefas(); ecraAceso(); if (toca && acordado === null) acordado = powerSaveBlocker.start('prevent-app-suspension'); else if (!toca && acordado !== null) { powerSaveBlocker.stop(acordado); acordado = null; } },
};
ipcMain.handle('pede', (e, c, o) => { if (!win || e.sender !== win.webContents || e.senderFrame !== win.webContents.mainFrame || !e.senderFrame.url.startsWith('leitor://app/') || !Object.hasOwn(COMANDOS, c)) throw new Error('pedido'); return COMANDOS[c](o || {}); });

function janela() {
  const g = def.ler('janela', null), ok = g && screen.getAllDisplays().some(d => g.x < d.workArea.x + d.workArea.width - 80 && g.x + g.width > d.workArea.x + 80 && g.y >= d.workArea.y - 10 && g.y < d.workArea.y + d.workArea.height - 60);
  win = new BrowserWindow({ width: 1240, height: 800, ...(ok ? { x: g.x, y: g.y, width: g.width, height: g.height } : {}), minWidth: 380, minHeight: 560, show: false, title: 'Player', icon: path.join(__dirname, 'pc', 'icone.png'),
    backgroundColor: nativeTheme.shouldUseDarkColors ? '#111216' : '#ffffff', titleBarStyle: WIN ? 'hidden' : 'default', ...(WIN ? { titleBarOverlay: { color: '#00000000', symbolColor: nativeTheme.shouldUseDarkColors ? '#ffffff' : '#16181d', height: 34 } } : {}),
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true, sandbox: true, nodeIntegration: false, backgroundThrottling: false, spellcheck: false } });
  if (ok && g.max) win.maximize();
  win.once('ready-to-show', () => { win.show(); tarefas(); });
  let t; const guarda = () => { clearTimeout(t); t = setTimeout(() => { if (win && !win.isDestroyed() && !win.isMinimized() && !win.isFullScreen()) def.guardar({ janela: { ...win.getNormalBounds(), max: win.isMaximized() } }); }, 500); };
  ['resize', 'move', 'maximize', 'unmaximize'].forEach(n => win.on(n, guarda));
  win.on('leave-full-screen', () => { ecraAceso(); diz({ e: 'inteiro', sim: false }); });
  // Minimizada, a app continua a tocar mas deixa de desenhar.
  for (const [n, sim] of [['minimize', false], ['hide', false], ['restore', true], ['show', true]]) win.on(n, () => diz({ e: 'vista', sim }));
  win.on('focus', () => { diz({ e: 'voltou', p: 0 }); procura(false); }); win.on('closed', () => { win = null; ecraAceso(); });
  win.webContents.setWindowOpenHandler(() => ({ action: 'deny' }));
  win.webContents.on('will-navigate', (e, u) => { if (!u.startsWith('leitor://app/')) e.preventDefault(); });
  win.webContents.on('page-title-updated', e => e.preventDefault());
  win.webContents.on('render-process-gone', () => { if (win && !win.isDestroyed()) abre(); });
  abre();
}
app.on('second-instance', () => { if (win) { if (win.isMinimized()) win.restore(); win.focus(); } });
app.on('window-all-closed', () => app.quit());
let despediu = false; app.on('before-quit', e => { if (despediu || !cor) return; e.preventDefault(); despediu = true; Promise.race([cor.fecha().catch(() => {}), new Promise(r => setTimeout(r, 4000))]).then(() => app.quit()); });
app.on('will-quit', () => { if (dc) { dc.avisar = () => {}; dc.fecha(); } });
nativeTheme.on('updated', tarefas);
app.whenReady().then(() => {
  Menu.setApplicationMenu(null);
  const busca = async u => { const r = await net.fetch(u, { cache: 'no-store', signal: AbortSignal.timeout(20000) }); if (!r.ok) throw new Error(String(r.status)); return Buffer.from(await r.arrayBuffer()); };
  const origem = !app.isPackaged && process.env.PLAYER_ATUALIZACOES || 'https://raw.githubusercontent.com/tugaforever/player-updates/main/';
  atu = new Atualiza({ base, raiz: path.join(app.getPath('userData'), 'web'), def, buscar: busca, origem });
  nuc = new Nucleo({ buscar: busca, origem: origem + 'pc/', avisar: r => diz({ e: 'versao', r }) });
  atu.recarregar = () => { if (win) abre(); }; atu.avisar = r => diz({ e: 'versao', r });
  atu.adotar();
  protocol.handle('leitor', serve);
  session.defaultSession.setPermissionRequestHandler((_w, _p, ok) => ok(false));
  // O nome e o ícone certos nos controlos de som do Windows vêm deste atalho.
  if (WIN && app.isPackaged) try { const a = path.join(app.getPath('appData'), 'Microsoft/Windows/Start Menu/Programs/Player.lnk'); shell.writeShortcutLink(a, fs.existsSync(a) ? 'update' : 'create', { target: process.execPath, icon: process.execPath, iconIndex: 0, appUserModelId: ID, description: 'Player' }); } catch {}
  const cofre = { fecha: t => safeStorage.isEncryptionAvailable() ? 'c:' + safeStorage.encryptString(t).toString('base64') : 't:' + t, abre: t => t.startsWith('c:') ? safeStorage.decryptString(Buffer.from(t.slice(2), 'base64')) : t.slice(2) };
  const encolher = b => { const i = nativeImage.createFromBuffer(b); return i.isEmpty() ? b : i.resize({ width: 512, height: 512, quality: 'best' }).toJPEG(86); };
  const t = !app.isPackaged && process.env.PLAYER_TELEFONE; sinc = new Sinc({ def, cofre, ...(t ? { redes: [t.split(':')[0]], porta: +t.split(':')[1] } : {}) });
  const capas = new Capas({ def, cofre, encolher, base: !app.isPackaged && process.env.PLAYER_DISCORD, buscar: (u, o = {}) => net.fetch(u, { ...o, credentials: 'omit', cache: 'no-store', signal: AbortSignal.timeout(25000) }), avisar: id => { if (id) { dc.ja(); diz({ e: 'faltacapa' }); } else dc.diz(); } });
  cor = new Cor({ def, cofre, base: !app.isPackaged && process.env.PLAYER_DISCORD, quem: () => def.ler('discord-eu', ''), avisar: d => diz({ e: 'cor', d }), buscar: (u, o = {}) => net.fetch(u, { ...o, credentials: 'omit', cache: 'no-store', signal: AbortSignal.timeout(15000) }) });
  dc = new Discord(def, d => diz({ e: 'discord', d }), capas, new Gifs({ def, cor: () => cor, avisar: () => dc.ja(), base: !app.isPackaged && process.env.PLAYER_DISCORD })); dc.conheceu = () => { if (cor.r === 'quem') cor.prepara(); }; dc.liga(); if (cor.g) cor.prepara();
  janela(); setTimeout(() => procura(false), 4000);
});
