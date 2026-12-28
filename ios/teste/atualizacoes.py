"""Cria versões de teste da página. Uso: python3 atualizacoes.py <web> <destino>"""
import hashlib, json, pathlib, shutil, sys
web, fora = map(pathlib.Path, sys.argv[1:])
def faz(nome, n, muda, minimo=1, troca=False):
    p = fora / nome
    shutil.rmtree(p, ignore_errors=True)
    shutil.copytree(web, p)
    f = p / "index.html"
    f.write_text(muda(f.read_text()))
    m = json.loads((p / "versao.json").read_text())
    m.update(n=n, minimo=minimo)
    m["ficheiros"]["index.html"] = hashlib.sha256(f.read_bytes()).hexdigest()
    if troca: f.write_text("<h1>outra coisa</h1>")
    (p / "versao.json").write_text(json.dumps(m))
marca = lambda h: h.replace("<head>", "<head><script>window.MARCA=1</script>", 1) if "<head>" in h else "<script>window.MARCA=1</script>" + h
faz("boa", 209901010001, marca)
faz("estragada", 209901010002, lambda h: h.replace("/* Arranque */", "/* Arranque */ throw new Error('estragada');", 1))
faz("trocada", 209901010003, lambda h: marca(h).replace("MARCA=1", "MARCA=3"), troca=True)
faz("ipa", 209901010004, marca, minimo=99)
