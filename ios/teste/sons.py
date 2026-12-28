import math, struct, sys, wave
for i, (nome, hz, s) in enumerate([("Beta - Um.wav", 330, 20), ("Beta - Dois.wav", 440, 20), ("Beta - Três & cia.wav", 550, 150)] + [(f"Gama - Faixa {k}.wav", 200 + k * 20, 12) for k in range(1, 9)]):
    with wave.open(f"{sys.argv[1]}/{nome}", "wb") as w:
        w.setparams((1, 2, 44100, 0, "NONE", ""))
        w.writeframes(b"".join(struct.pack("<h", int(9000 * math.sin(2 * math.pi * hz * k / 44100))) for k in range(44100 * s)))
# Um bombo de 55 Hz duas vezes por segundo, por cima de um agudo: para ver se a luz apanha só os graves
with wave.open(f"{sys.argv[1]}/Beta - Três & cia.wav", "wb") as w:
    w.setparams((1, 2, 44100, 0, "NONE", ""))
    w.writeframes(b"".join(struct.pack("<h", int(3000 * math.sin(2 * math.pi * 1500 * k / 44100) + 16000 * math.exp(-(k % 22050) / 3000) * math.sin(2 * math.pi * 55 * k / 44100))) for k in range(44100 * 150)))
open(f"{sys.argv[1]}/Beta - Três & cia.json", "w").write(__import__("json").dumps([{"time": i * 6 + 1, "text": f"linha de teste numero {i + 1}"} for i in range(20)]))
open(f"{sys.argv[1]}/Beta - Um.json", "w").write('[{"time":1,"text":"primeira linha"},{"time":5,"text":"segunda linha"},{"time":9,"text":"terceira linha"}]')
