import AVFoundation
import MediaPlayer
import UIKit

struct Item {
    let id: String, ficheiro: String, titulo: String, artista: String, album: String, capa: String, video: String
    let ganho: Float
    let junto: Bool
    /// Velocidade desta música, e se o tom muda com ela (como uma fita).
    let vel: Float
    let tom: Bool

    init?(_ d: [String: Any]) {
        guard let id = d["id"] as? String, let f = d["f"] as? String else { return nil }
        self.id = id
        ficheiro = f
        titulo = d["ti"] as? String ?? ""
        artista = d["ar"] as? String ?? ""
        album = d["al"] as? String ?? ""
        capa = d["c"] as? String ?? ""
        video = d["vd"] as? String ?? ""
        ganho = max(0, min(1, (d["g"] as? NSNumber)?.floatValue ?? 1))
        junto = (d["j"] as? NSNumber)?.boolValue ?? false
        vel = max(0.5, min(2, (d["v"] as? NSNumber)?.floatValue ?? 1))
        tom = (d["vt"] as? NSNumber)?.boolValue ?? true
    }
}

/// Toca no próprio iPhone. Conhece a fila, por isso continua a mudar de música com o ecrã bloqueado,
/// quando a página está suspensa.
final class Motor: NSObject, AVAudioPlayerDelegate {
    /// Um só para a app toda: a Siri pode pô-lo a tocar antes de haver ecrã.
    static let comum = Motor()
    var avisar: (([String: Any]) -> Void)?

    private var itens: [Item] = []
    private var idx = 0
    private var versao = 0
    private var mistura = 0.0
    private var repetirUma = false
    private var pararNoFim = false
    private var dormir: Date?
    private var atual: Som?
    private var aSeguir: (p: Som, i: Int)?
    private var aSair: [Som] = []
    /// O pedaço que se repete, em segundos da música.
    private var laco: (id: String, a: Double, b: Double)?
    private var aVoltar = false
    private var relogio: Timer?
    private var batidas = 0
    private var capas: [String: UIImage] = [:]
    private var retomar = false
    let bloqueio = Bloqueio()
    let barra = EstadoBarra()
    private var capaDaBarra = ""
    private var quer = false

    /// A página usa números a subir; este marca uma fila que não foi ela a pôr.
    private static let deFora = -1
    private var baralhada = false
    private let guardado = UserDefaults.standard

    override init() {
        super.init()
        mistura = guardado.double(forKey: "mistura")
        bloqueio.mudar(Bloqueio.Modo(rawValue: guardado.string(forKey: "bloqueio") ?? "") ?? .inteira, mexe: guardado.bool(forKey: "bloqueio-mexe"))
        bloqueio.pronto = { [weak self] id in
            guard let self, self.itens.indices.contains(self.idx), self.itens[self.idx].capa == id else { return }
            self.info()
        }
        bloqueio.gif = { [weak self] id in
            guard let u = self?.gif(id), FileManager.default.fileExists(atPath: u.path) else { return nil }
            return u
        }
        comandos()
        let c = NotificationCenter.default
        c.addObserver(self, selector: #selector(interrupcao(_:)), name: AVAudioSession.interruptionNotification, object: nil)
        c.addObserver(self, selector: #selector(saida(_:)), name: AVAudioSession.routeChangeNotification, object: nil)
        c.addObserver(self, selector: #selector(reinicio), name: AVAudioSession.mediaServicesWereResetNotification, object: nil)
        relogio = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in self?.bater() }
        relogio?.tolerance = 0.05
    }

    // MARK: Fila

    func fila(_ novos: [Item], versao v: Int, i: Int, tocar: Bool, t: Double, manter: Bool) {
        versao = v
        if manter, atual != nil, itens.indices.contains(idx) {
            let id = itens[idx].id, antes = itens[idx]
            if novos.indices.contains(i), novos[i].id == id {
                itens = novos
                idx = i
            } else if let k = novos.firstIndex(where: { $0.id == id }) {
                itens = novos
                idx = k
            } else {
                itens = [itens[idx]] + novos.dropFirst(max(0, i))
                idx = 0
            }
            esquecerSeguinte()
            afinar(antes)
            adiantar()
            atual?.setVolume(itens[idx].ganho, fadeDuration: 0.4)
            info()
            estado()
            return
        }
        itens = novos
        abrir(i, tocar: tocar, t: t)
    }

    /// A velocidade mudou a meio. Se der, muda sem parar; senão troca de leitor no mesmo sítio.
    private func afinar(_ antes: Item) {
        let x = itens[idx]
        guard antes.vel != x.vel || antes.tom != x.tom, let p = atual else { return }
        if x.vel != 1, x.tom, let f = p as? Fita { return f.ritmo = x.vel }
        if x.vel != 1, !x.tom, let q = p as? AVAudioPlayer, q.enableRate { return q.rate = x.vel }
        guard let n = leitor(idx) else { return }
        let toca = p.isPlaying
        n.volume = p.volume
        n.currentTime = p.currentTime
        p.stop()
        if toca { n.play() }
        atual = n
    }

    func repetir(_ a: Double, _ b: Double, _ liga: Bool) {
        laco = liga && b > a && itens.indices.contains(idx) ? (itens[idx].id, a, b) : nil
        esquecerSeguinte()
    }

    // MARK: Siri e Atalhos

    func tocarDeFora(_ l: [Item], i: Int, baralhada b: Bool, t: Double = 0) throws {
        versao = Self.deFora
        baralhada = b
        repetirUma = false
        itens = Array(l.prefix(400))
        abrir(i, tocar: true, t: t)
        guard atual != nil else { throw SemMusica(texto: "Couldn't play that. The song file may be missing.") }
        avisar?(["e": "externa"])
        #if DEBUG
        Teste.escrever("SIRI pos a tocar \(itens[idx].titulo), estado da app \(UIApplication.shared.applicationState.rawValue), toca \(atual?.isPlaying ?? false)")
        #endif
    }

    func alternarDeFora() throws {
        if let p = atual { return p.isPlaying ? pausar() : tocar() }
        // App acabada de abrir pela Siri: retoma a última fila.
        let m = Dictionary(Biblioteca.todas().map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let ids = guardado.stringArray(forKey: "ultima-fila") ?? [], id = guardado.string(forKey: "ultima") ?? ""
        let l = ids.compactMap { m[$0] }
        if let i = l.firstIndex(where: { $0.id == id }) { return try tocarDeFora(l, i: i, baralhada: false, t: guardado.double(forKey: "ultimo-t")) }
        let todas = Array(m.values)
        guard !todas.isEmpty else { throw SemMusica(texto: "There are no songs yet. Open Player and add some.") }
        try tocarDeFora(todas.shuffled(), i: 0, baralhada: true)
    }

    /// Os botões do widget. Com a app fechada, retoma primeiro a última fila.
    func saltarDeFora(_ para: Int) throws {
        if atual == nil { try alternarDeFora() }
        para > 0 ? avancar() : recuar()
    }

    private func lembrar(_ fila: Bool) {
        guard itens.indices.contains(idx) else { return }
        if fila { guardado.set(itens.map(\.id), forKey: "ultima-fila") }
        guardado.set(itens[idx].id, forKey: "ultima")
        guardado.set(atual?.currentTime ?? 0, forKey: "ultimo-t")
    }

    func opcoes(mistura m: Double, repetirUma r: Bool, pararNoFim f: Bool, dormir d: Double) {
        if m != mistura || r != repetirUma || f != pararNoFim { esquecerSeguinte() }
        if m != mistura { guardado.set(m, forKey: "mistura") }
        mistura = m
        repetirUma = r
        pararNoFim = f
        dormir = d > 0 ? Date(timeIntervalSince1970: d / 1000) : nil
    }

    // MARK: Capas

    private static let pastaCapas: URL = {
        let u = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("capas")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()

    private func guardada(_ id: String) -> URL { Self.pastaCapas.appendingPathComponent(id.filter { $0.isLetter || $0.isNumber } + ".jpg") }

    func capa(_ id: String, _ dados: Data) {
        guard !id.isEmpty, let i = UIImage(data: dados) else { return }
        try? dados.write(to: guardada(id), options: .atomic)
        if capas.count > 30 { capas.removeAll() }
        capas[id] = i
        preparar(id, "", urgente: false)
        if itens.indices.contains(idx), itens[idx].capa == id { info() }
        adiantar()
    }

    private func gif(_ id: String) -> URL { guardada(id).deletingPathExtension().appendingPathExtension("gif") }
    func faltaGif(_ id: String) -> Bool { !FileManager.default.fileExists(atPath: gif(id).path) }

    func capaGif(_ id: String, _ dados: Data) {
        guard !id.isEmpty, dados.starts(with: Data("GIF8".utf8)) else { return }
        try? dados.write(to: gif(id), options: .atomic)
        preparar(id, "", urgente: itens.indices.contains(idx) && itens[idx].capa == id)
    }

    func imagem(_ id: String) -> UIImage? {
        if let i = capas[id] { return i }
        guard !id.isEmpty, let i = UIImage(contentsOfFile: guardada(id).path) else { return nil }
        if capas.count > 30 { capas.removeAll() }
        capas[id] = i
        return i
    }

    func falta(_ id: String) -> Bool { !FileManager.default.fileExists(atPath: guardada(id).path) }

    /// Faz já os vídeos das próximas músicas: com o ecrã bloqueado o iOS pode não deixar.
    func adiantar() {
        guard itens.indices.contains(idx) else { return }
        let fundo = UIApplication.shared.applicationState == .background
        for x in itens[idx..<min(itens.count, idx + (fundo ? 1 : 13))] where !falta(x.capa) { preparar(x.capa, x.video, urgente: true) }
    }

    private func preparar(_ id: String, _ video: String, urgente: Bool) {
        let u = guardada(id)
        bloqueio.preparar(id, video: video, urgente: urgente) { UIImage(contentsOfFile: u.path) }
    }

    /// Todas as capas da biblioteca, com a app aberta: quando se bloqueia o ecrã já estão feitas.
    func adiantarTodas() {
        guard UIApplication.shared.applicationState != .background,
              let l = try? FileManager.default.contentsOfDirectory(at: Self.pastaCapas, includingPropertiesForKeys: nil) else { return }
        for u in l where u.pathExtension == "jpg" {
            preparar(u.deletingPathExtension().lastPathComponent, "", urgente: false)
        }
    }

    func modoBloqueio(_ m: String, mexe: Bool) {
        guardado.set(m, forKey: "bloqueio")
        guardado.set(mexe, forKey: "bloqueio-mexe")
        bloqueio.mudar(Bloqueio.Modo(rawValue: m) ?? .inteira, mexe: mexe)
        info()
        adiantar()
        adiantarTodas()
    }

    func capaBarra(_ id: String) {
        capaDaBarra = id
        barra.capa = imagem(id)
    }

    /// Forma de onda (96 valores), intensidade em LUFS (BS.1770) e pico, lidos aos bocados para servir WAV grandes.
    static func medir(_ nome: String) -> [String: Any]? {
        guard let u = Pasta.url(nome), let f = try? AVAudioFile(forReading: u), f.length > 0 else { return nil }
        let sr = f.processingFormat.sampleRate, canais = min(2, Int(f.processingFormat.channelCount)), total = Double(f.length)
        guard let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 65536) else { return nil }
        func filtro(_ f0: Double, _ q: Double, _ alto: Bool) -> (Double, Double, Double, Double, Double) {
            let k = tan(Double.pi * f0 / sr), a0 = 1 + k / q + k * k
            guard alto else { return (1, -2, 1, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0) }
            let v = pow(10, 3.999843853973347 / 20), vb = pow(v, 0.4996667741545416)
            return ((v + vb * k / q + k * k) / a0, 2 * (k * k - v) / a0, (v - vb * k / q + k * k) / a0, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0)
        }
        let p = filtro(1681.974450955533, 0.7071752369554196, true), h = filtro(38.13547087602444, 0.5003270373238773, false)
        let passo = Int(sr / 10)
        var energia = [Double](repeating: 0, count: Int(f.length) / passo + 1), onda = [Double](repeating: 0, count: 96), pico: Float = 0
        var z = [[Double]](repeating: [0, 0, 0, 0], count: canais), pos = 0
        while f.framePosition < f.length {
            guard (try? f.read(into: b)) != nil, b.frameLength > 0, let d = b.floatChannelData else { break }
            let n = Int(b.frameLength)
            for c in 0..<canais {
                var a1 = z[c][0], a2 = z[c][1], b1 = z[c][2], b2 = z[c][3]
                let s = d[c]
                for i in 0..<n {
                    let x = Double(s[i]), y = p.0 * x + a1
                    a1 = p.1 * x - p.3 * y + a2
                    a2 = p.2 * x - p.4 * y
                    let v = y + b1
                    b1 = -2 * y - h.3 * v + b2
                    b2 = y - h.4 * v
                    energia[(pos + i) / passo] += v * v
                    onda[min(95, Int(Double(pos + i) / total * 96))] += x * x
                    if abs(s[i]) > pico { pico = abs(s[i]) }
                }
                z[c] = [a1, a2, b1, b2]
            }
            pos += n
        }
        var blocos: [Double] = []
        if energia.count > 4 { for i in 0..<(energia.count - 4) { blocos.append((energia[i] + energia[i + 1] + energia[i + 2] + energia[i + 3]) / Double(4 * passo)) } }
        func lufs(_ e: Double) -> Double { -0.691 + 10 * log10(e) }
        func media(_ a: [Double]) -> Double { a.reduce(0, +) / Double(a.count) }
        let um = blocos.filter { $0 > 0 && lufs($0) > -70 }
        var r: [String: Any] = ["k": Double(pico)]
        if !um.isEmpty {
            let corte = lufs(media(um)) - 10, dois = um.filter { lufs($0) > corte }
            if !dois.isEmpty { r["g"] = lufs(media(dois)) }
        }
        let m = max(sqrt(onda.max() ?? 0), 1e-9)
        r["w"] = onda.map { String(Int((pow(sqrt($0) / m, 0.8) * 35).rounded()), radix: 36) }.joined()
        return r
    }

    static func duracao(_ nome: String) -> Double {
        guard let u = Pasta.url(nome), let p = try? AVAudioPlayer(contentsOf: u) else { return 0 }
        return p.duration
    }

    // MARK: Comandos

    func tocar() {
        guard let p = atual else { return }
        sessao()
        quer = true
        p.play()
        info()
        estado()
    }

    func pausar() {
        quer = false
        esquecerSeguinte()
        calarSaidas()
        atual?.pause()
        if itens.indices.contains(idx) { atual?.volume = itens[idx].ganho }
        info()
        estado()
    }

    func ir(_ t: Double) {
        esquecerSeguinte()
        guard let p = atual else { return }
        p.currentTime = max(0, min(t, p.duration - 0.3))
        info()
        estado()
    }

    func parar() {
        esquecerSeguinte()
        calarSaidas()
        atual?.stop()
        atual = nil
        if itens.indices.contains(idx) { Montra.uma.por(titulo: itens[idx].titulo, artista: itens[idx].artista, toca: false, id: itens[idx].capa, imagem: imagem(itens[idx].capa)) }
        itens = []
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    private func avancar() {
        if itens.indices.contains(idx + 1) { abrir(idx + 1, tocar: true, t: 0) }
    }

    private func recuar() {
        if let p = atual, p.currentTime > 3 || idx == 0 { ir(0) } else { abrir(idx - 1, tocar: true, t: 0) }
    }

    // MARK: Reprodução

    private func sessao() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .default)
        try? s.setActive(true)
    }

    private func leitor(_ i: Int) -> Som? {
        let x = itens[i]
        guard let u = Pasta.url(x.ficheiro) else { return nil }
        if x.vel != 1, x.tom {
            guard let f = Fita(u, x.vel) else { return nil }
            f.fim = { [weak self] in self?.acabou($0) }
            return f
        }
        guard let p = try? AVAudioPlayer(contentsOf: u) else { return nil }
        p.delegate = self
        if x.vel != 1 {
            p.enableRate = true
            p.rate = x.vel
        }
        p.prepareToPlay()
        return p
    }

    private func abrir(_ i: Int, tocar: Bool, t: Double, fundir: Double = 0, falhas: Int = 0) {
        guard itens.indices.contains(i) else { return }
        esquecerSeguinte()
        guard let p = leitor(i) else {
            avisar?(["e": "erro", "id": itens[i].id])
            if tocar, falhas < 5, itens.indices.contains(i + 1) {
                abrir(i + 1, tocar: true, t: 0, falhas: falhas + 1)
            } else {
                atual?.stop()
                atual = nil
                estado()
            }
            return
        }
        let ganho = itens[i].ganho
        if laco?.id != itens[i].id { laco = nil }
        quer = tocar
        if tocar { sessao() }
        calarSaidas()
        if fundir > 0, tocar, let antigo = atual, antigo.isPlaying {
            p.volume = 0
            p.play()
            p.setVolume(ganho, fadeDuration: fundir)
            antigo.setVolume(0, fadeDuration: fundir)
            aSair.append(antigo)
            DispatchQueue.main.asyncAfter(deadline: .now() + fundir + 0.15) { [weak self] in
                guard let self, let k = self.aSair.firstIndex(where: { $0 === antigo }) else { return }
                antigo.stop()
                self.aSair.remove(at: k)
            }
        } else {
            atual?.stop()
            p.volume = ganho
            if t > 0 { p.currentTime = min(t, max(0, p.duration - 1)) }
            if tocar { p.play() }
        }
        atual = p
        idx = i
        lembrar(true)
        info()
        estado("mudou", fundir)
        adiantar()
    }

    private func calarSaidas() {
        aSair.forEach { $0.stop() }
        aSair = []
    }

    private func esquecerSeguinte() {
        aSeguir?.p.stop()
        aSeguir = nil
    }

    private func bater() {
        if let d = dormir, Date() >= d {
            dormir = nil
            pausar()
            avisar?(["e": "dormiu"])
        }
        guard let p = atual, p.isPlaying else { return }
        if barra.visivel, p.duration > 0 { barra.progresso = min(1, p.currentTime / p.duration) }
        batidas += 1
        if batidas % 5 == 0 { estado() }
        if batidas % 25 == 0 { lembrar(false) }
        let vel = Double(itens[idx].vel)
        if let l = laco, l.id == itens[idx].id {
            let falta = (l.b - p.currentTime) / vel
            if falta < 0.32, falta > -0.5, !aVoltar {
                aVoltar = true
                DispatchQueue.main.asyncAfter(deadline: .now() + max(0, falta)) { [weak self] in
                    guard let self else { return }
                    self.aVoltar = false
                    guard let m = self.laco, m.id == l.id, let q = self.atual, q === p, q.isPlaying, q.currentTime > m.a else { return }
                    q.currentTime = m.a
                    self.info()
                    self.estado()
                }
            }
            return
        }
        let n = idx + 1, resta = (p.duration - p.currentTime) / vel
        guard !repetirUma, !pararNoFim, itens.indices.contains(n) else { return }
        if mistura > 0, !itens[n].junto, p.duration > mistura * 3 {
            if resta <= mistura, resta > 0.4 { abrir(n, tocar: true, t: 0, fundir: min(mistura, resta)) }
        } else if resta < 4, resta > 0.3, aSeguir == nil, let s = leitor(n) {
            // Marca a seguinte para o instante exato em que esta acaba: sem silêncio entre faixas.
            s.volume = itens[n].ganho
            s.marcar(resta)
            aSeguir = (s, n)
        }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { acabou(player) }

    private func acabou(_ player: Som) {
        guard player === atual else { return }
        if repetirUma {
            player.currentTime = 0
            player.play()
            info()
            estado()
            return
        }
        if pararNoFim {
            pararNoFim = false
            info()
            avisar?(["e": "dormiu"])
            estado()
            return
        }
        if let s = aSeguir {
            aSeguir = nil
            atual = s.p
            idx = s.i
            if !s.p.isPlaying { s.p.play() }
            lembrar(false)
            info()
            estado("mudou")
        } else if itens.indices.contains(idx + 1) {
            abrir(idx + 1, tocar: true, t: 0)
        } else {
            info()
            avisar?(["e": "fim", "v": versao])
        }
    }

    // MARK: Estado e ecrã bloqueado

    func estado(_ nome: String = "estado", _ fundir: Double = 0) {
        avisar?(resumo(nome, fundir))
    }

    func resumo(_ nome: String = "estado", _ fundir: Double = 0) -> [String: Any] {
        ["e": nome, "v": versao, "i": idx, "id": itens.indices.contains(idx) ? itens[idx].id : "",
         "t": atual?.currentTime ?? 0, "d": atual?.duration ?? 0, "p": atual?.isPlaying ?? false, "f": fundir]
    }

    /// Tudo o que a página precisa para apanhar o que já está a tocar.
    func resumoCompleto() -> [String: Any] {
        var d = resumo()
        d["ids"] = itens.map(\.id)
        d["baralhada"] = baralhada
        d["externa"] = versao == Self.deFora
        return d
    }

    private func info() {
        guard let p = atual, itens.indices.contains(idx) else { return }
        let x = itens[idx]
        var d: [String: Any] = [
            MPMediaItemPropertyTitle: x.titulo, MPMediaItemPropertyArtist: x.artista, MPMediaItemPropertyAlbumTitle: x.album,
            MPMediaItemPropertyPlaybackDuration: p.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: p.currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: p.isPlaying ? Double(x.vel) : 0.0,
        ]
        if let i = imagem(x.capa) {
            d[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: i.size) { _ in i }
            if capaDaBarra == x.capa, barra.capa !== i { barra.capa = i }
        }
        if #available(iOS 26.0, *), let a = bloqueio.arte(x.capa, video: x.video) { d[MPNowPlayingInfoProperty3x4AnimatedArtwork] = a }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = d
        Montra.uma.por(titulo: x.titulo, artista: x.artista, toca: p.isPlaying, id: x.capa, imagem: imagem(x.capa))
    }

    private func comandos() {
        let c = MPRemoteCommandCenter.shared()
        func liga(_ k: MPRemoteCommand, _ f: @escaping (Motor) -> Void) {
            k.addTarget { [weak self] _ in
                guard let self, self.atual != nil else { return .noActionableNowPlayingItem }
                f(self)
                return .success
            }
        }
        liga(c.playCommand) { $0.tocar() }
        liga(c.pauseCommand) { $0.pausar() }
        liga(c.togglePlayPauseCommand) { ($0.atual?.isPlaying ?? false) ? $0.pausar() : $0.tocar() }
        liga(c.nextTrackCommand) { $0.avancar() }
        liga(c.previousTrackCommand) { $0.recuar() }
        c.changePlaybackPositionCommand.addTarget { [weak self] e in
            guard let self, let e = e as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self.ir(e.positionTime)
            return .success
        }
    }

    @objc private func interrupcao(_ n: Notification) {
        guard let v = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt, let tipo = AVAudioSession.InterruptionType(rawValue: v) else { return }
        let o = (n.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt).map(AVAudioSession.InterruptionOptions.init(rawValue:)) ?? []
        DispatchQueue.main.async {
            if tipo == .began {
                self.retomar = self.quer || self.retomar
                self.pausar()
            } else {
                if self.retomar, o.contains(.shouldResume) { self.tocar() }
                self.retomar = false
            }
        }
    }

    /// Tirar os auscultadores pausa, em vez de passar para a coluna.
    @objc private func saida(_ n: Notification) {
        guard let v = n.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt, v == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
        DispatchQueue.main.async { self.pausar() }
    }

    @objc private func reinicio() {
        DispatchQueue.main.async {
            let t = self.atual?.currentTime ?? 0
            self.atual = nil
            self.aSeguir = nil
            self.aSair = []
            self.abrir(self.idx, tocar: false, t: t)
        }
    }
}
