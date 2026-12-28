const espera = t => new Promise(r => setTimeout(r, t));
const diz = o => webkit.messageHandlers.leitor.postMessage({ c: "registo", texto: JSON.stringify(o) });
addEventListener("error", e => diz({ erro: e.message, linha: e.lineno }));
addEventListener("unhandledrejection", e => diz({ rejeitado: String(e.reason) }));
const estado = async q => diz({ q, titulo: document.querySelector("#nt").textContent, tempo: document.querySelector("#tc").textContent, nativo: await webkit.messageHandlers.leitor.postMessage({ c: "estado" }) });
await espera(9000);
document.querySelector('#nvs [data-n="songs"]').click();
await espera(800);
setTimeout(() => { document.querySelector("#main").scrollTop = 60; }, 100);
diz([...document.querySelectorAll("#main .row")].map(r => r.innerText));
[...document.querySelectorAll("#main .row")].find(r => /Dois/.test(r.innerText)).click();
await espera(5500);
await estado("tocar");
document.querySelector(".bar .nw").click();
await espera(900);
document.querySelector("#fly").click();
await espera(1500);
await estado("ecrã inteiro");
// Uma "fotografia" cheia de pormenor, para ver a passagem entre a capa e o prolongamento.
const cv = document.createElement("canvas"); cv.width = cv.height = 1080;
const g = cv.getContext("2d"), l = g.createLinearGradient(0, 0, 1080, 1080);
l.addColorStop(0, "#1c3f7a"); l.addColorStop(.5, "#c8553d"); l.addColorStop(1, "#f2c14e"); g.fillStyle = l; g.fillRect(0, 0, 1080, 1080);
for (let i = 0; i < 260; i++) { const r = k => (Math.sin(i * k) + 1) / 2; g.fillStyle = `hsla(${r(7.3) * 360},70%,${30 + r(3.1) * 40}%,.75)`; g.beginPath(); g.arc(r(12.9) * 1080, r(78.2) * 1080, 12 + r(4.7) * 70, 0, 7); g.fill(); }
g.fillStyle = "#fff"; g.font = "800 150px sans-serif"; g.fillText("TESTE", 60, 190);
await webkit.messageHandlers.leitor.postMessage({ c: "capa", id: "foto", b: cv.toDataURL("image/jpeg", .92).split(",")[1] });
const lista = await webkit.messageHandlers.leitor.postMessage({ c: "lista" });
for (const x of lista.filter(x => /wav$/i.test(x.n))) {
  const t0 = performance.now(), m = await webkit.messageHandlers.leitor.postMessage({ c: "medir", n: x.n }), ms = Math.round(performance.now() - t0);
  const p = await fetch("/ficheiros/" + x.n.split("/").map(encodeURIComponent).join("/"), { headers: { Range: "bytes=0-524287" } });
  diz({ medir: x.n, g: m && m.g, k: m && m.k, w: m && m.w, ms, faixa: p.status, bytes: (await p.arrayBuffer()).byteLength, tamanho: x.s });
}
for (const x of lista.filter(x => /Um|Tr/.test(x.n) && /wav$/i.test(x.n))) {
  const t0 = performance.now(), b = await webkit.messageHandlers.leitor.postMessage({ c: "batida", n: x.n }), v = b ? Uint8Array.from(atob(b), c => c.charCodeAt(0)) : [];
  diz({ batida: x.n, ms: Math.round(performance.now() - t0), n: v.length, max: Math.max(...v), min: Math.min(...v), acesos: v.filter(k => k > 128).length });
}
// Siri: as mesmas ações que os Atalhos chamam
const pede = (c, o) => webkit.messageHandlers.leitor.postMessage({ c, ...o }).catch(e => "ERRO " + e);
await pede("atalhos", { dados: { todas: lista.filter(x => /wav$/i.test(x.n)).map(x => ({ id: "s" + x.n, f: x.n, ti: x.n.replace(/.*[-\/] ?|\.wav$/g, ""), ar: "Teste" })), favoritas: lista.filter(x => /Dois/.test(x.n)).map(x => "s" + x.n), listas: [{ id: "p1", nome: "Gym", musicas: lista.filter(x => /wav$/i.test(x.n)).slice(1, 3).map(x => "s" + x.n) }] } });
for (const n of ["favoritas", "lista:gym", "cancao:um", "cancao:nao existe", "baralhar", "alternar", "alternar"]) { const r = await pede("ensaio", { n }); const e = await pede("estado"); diz({ siri: n, r, id: e.id, toca: e.p, externa: e.externa, n: (e.ids || []).length, v: e.v }); }
const sis = async () => diz({ sistema: await webkit.messageHandlers.leitor.postMessage({ c: "sistema" }) });
await sis(); setTimeout(sis, 9000);
setInterval(() => estado("relógio"), 5000);
return "ok";
