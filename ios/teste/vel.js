const h = webkit.messageHandlers.leitor, p = o => h.postMessage(o), d = s => new Promise(r => setTimeout(r, s * 1000)), R = {};
const it = (id, f, v, vt) => ({ id, f, ti: id, ar: "Teste", al: id, c: "", vd: "", g: 1, j: false, v, vt });
const fila = (itens, manter, t = 0) => p({ c: "fila", v: 900, i: 0, tocar: true, t, manter: !!manter, itens });
const e = async () => { const x = await p({ c: "estado" }); return [x.t, performance.now() / 1000, x.id, x.p]; };
const mede = async (n, s) => { const a = await e(); await d(s); const b = await e(); R[n] = [+((b[0] - a[0]) / (b[1] - a[1])).toFixed(3), +b[0].toFixed(2), b[2], b[3]]; };
const L = "Beta - Três & cia.wav";
await d(8);
const x = (v, vt) => [it("L", L, v, vt), it("B", "Beta - Um.wav", 1, true)];
await fila(x(1, true)); await d(1); await mede("normal", 4);
await fila(x(.8, true), true); await d(1); await mede("fita .8", 4);
await fila(x(1.3, true), true); await d(1); await mede("fita 1.3 sem parar", 4);
await fila(x(1.3, false), true); await d(1); await mede("tom igual 1.3", 4);
await fila(x(.7, false), true); await d(1); await mede("tom igual .7", 4);
await p({ c: "pausar" }); await d(.5); await mede("pausa", 1); await p({ c: "tocar" }); await d(.5); await mede("retoma", 2);
await fila(x(.8, true), true); await d(.5); await p({ c: "ir", t: 60 }); await d(1); await mede("fita salta a 60", 2);
await p({ c: "pausar" }); await d(.5); await mede("fita pausa", 1); await p({ c: "tocar" }); await d(.5); await mede("fita retoma", 2);
await fila(x(1, true), true); await d(1); await mede("volta ao normal", 3);
const voltas = async (n, s) => { const P = []; let u = -1, mx = 0; const t0 = performance.now(); while (performance.now() - t0 < s * 1000) { const a = await e(); if (a[0] < u - .5) P.push(+u.toFixed(2), +a[0].toFixed(2)); u = a[0]; mx = Math.max(mx, u); await d(.02); } R[n] = [mx.toFixed(2), P]; };
await p({ c: "ir", t: 29 }); await p({ c: "laco", a: 30, b: 32, sim: true }); await voltas("repete 30-32", 8);
await fila(x(.8, true), true); await voltas("repete em fita .8", 7); await p({ c: "laco", a: 0, b: 0, sim: false }); await d(3); R.solta = (await e())[0];
/* Passagem de uma música para a outra, em fita: o tempo total tem de bater certo */
const g = (v, vt) => [1, 2, 3].map(k => it("G" + k, `Gama - Faixa ${k}.wav`, v, vt));
for (const [n, v, vt] of [["fitas", 1.25, true], ["tons iguais", 1.25, false], ["fitas lentas", .8, true]]) { await fila(g(v, vt), false, 8); let a = await e(), t = 0; const t0 = performance.now(); while (a[2] === "G1" && performance.now() - t0 < 9000) { await d(.02); a = await e(); } t = (performance.now() - t0) / 1000; await d(2); const b = await e(); R["passa " + n] = [+t.toFixed(2), "certo 3.2", b[2], +b[0].toFixed(2)]; }
await fila([it("G1", "Gama - Faixa 1.wav", 1.25, true), it("G2", "Gama - Faixa 2.wav", 1, true)], false, 8); await d(5.2); const z = await e(); R["fita para normal"] = [z[2], +z[0].toFixed(2), "certo 2.0"];
await fila(x(.8, true)); await d(1); await mede("fim", 2);
return JSON.stringify(R, null, 1);
