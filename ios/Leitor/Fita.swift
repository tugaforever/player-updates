import AVFoundation

/// O que o motor precisa de saber de quem toca uma música.
protocol Som: AnyObject {
    var currentTime: TimeInterval { get set }
    var duration: TimeInterval { get }
    var isPlaying: Bool { get }
    var volume: Float { get set }
    @discardableResult func play() -> Bool
    func pause()
    func stop()
    func setVolume(_ volume: Float, fadeDuration duration: TimeInterval)
    /// Começa a tocar daqui a estes segundos, no instante exato.
    func marcar(_ daqui: TimeInterval)
}

extension AVAudioPlayer: Som {
    func marcar(_ daqui: TimeInterval) { play(atTime: deviceCurrentTime + daqui) }
}

/// Toca mais depressa ou mais devagar como uma fita: o tom sobe e desce com a velocidade.
/// As músicas à velocidade normal continuam no AVAudioPlayer, sem nada pelo meio.
final class Fita: Som {
    private let ficheiro: AVAudioFile
    private let motor = AVAudioEngine(), no = AVAudioPlayerNode(), varia = AVAudioUnitVarispeed()
    private var base: AVAudioFramePosition = 0
    private var onde = 0.0
    private var ficha = 0
    private var marcado = false
    private var fundir: Timer?
    private var ouve: NSObjectProtocol?
    private(set) var isPlaying = false
    var fim: ((Fita) -> Void)?

    init?(_ u: URL, _ v: Float) {
        guard let f = try? AVAudioFile(forReading: u), f.length > 0 else { return nil }
        ficheiro = f
        motor.attach(no)
        motor.attach(varia)
        motor.connect(no, to: varia, format: f.processingFormat)
        motor.connect(varia, to: motor.mainMixerNode, format: f.processingFormat)
        varia.rate = v
        // Ligar ou tirar auscultadores pára o motor de som: recomeça no mesmo sítio.
        ouve = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: motor, queue: .main) { [weak self] _ in
            guard let self, self.isPlaying else { return }
            self.currentTime = self.onde
        }
        motor.prepare()
    }

    deinit {
        if let o = ouve { NotificationCenter.default.removeObserver(o) }
        fundir?.invalidate()
    }

    var ritmo: Float {
        get { varia.rate }
        set { varia.rate = newValue }
    }

    private var sr: Double { ficheiro.processingFormat.sampleRate }
    var duration: TimeInterval { Double(ficheiro.length) / sr }

    var currentTime: TimeInterval {
        get {
            if isPlaying, motor.isRunning, let r = no.lastRenderTime, r.isSampleTimeValid, let p = no.playerTime(forNodeTime: r) {
                onde = min(duration, (Double(base) + Double(max(0, p.sampleTime))) / sr)
            }
            return onde
        }
        set {
            let toca = isPlaying
            largar()
            onde = max(0, min(newValue, duration))
            if toca { play() }
        }
    }

    var volume: Float {
        get { motor.mainMixerNode.outputVolume }
        set {
            fundir?.invalidate()
            motor.mainMixerNode.outputVolume = newValue
        }
    }

    func setVolume(_ v: Float, fadeDuration d: TimeInterval) {
        fundir?.invalidate()
        let de = motor.mainMixerNode.outputVolume, t0 = Date()
        guard d > 0 else { return motor.mainMixerNode.outputVolume = v }
        fundir = Timer.scheduledTimer(withTimeInterval: 0.03, repeats: true) { [weak self] t in
            let x = Float(min(1, Date().timeIntervalSince(t0) / d))
            self?.motor.mainMixerNode.outputVolume = de + (v - de) * x
            if x >= 1 || self == nil { t.invalidate() }
        }
    }

    private func largar() {
        ficha += 1
        isPlaying = false
        marcado = false
        no.stop()
    }

    private func marca() -> Bool {
        if marcado { return true }
        let s = AVAudioFramePosition(onde * sr), n = ficheiro.length - s
        guard n > 0 else { return false }
        base = s
        ficha += 1
        let k = ficha
        no.scheduleSegment(ficheiro, startingFrame: s, frameCount: AVAudioFrameCount(n), at: nil, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.ficha == k, self.isPlaying else { return }
                self.largar()
                self.onde = 0
                self.fim?(self)
            }
        }
        marcado = true
        return true
    }

    private func liga() -> Bool {
        if motor.isRunning { return true }
        do { try motor.start() } catch { return false }
        return true
    }

    @discardableResult func play() -> Bool {
        if isPlaying { return true }
        guard liga(), marca() else { return false }
        no.play()
        isPlaying = true
        return true
    }

    func marcar(_ daqui: TimeInterval) {
        // O relógio deste nó anda à velocidade da fita, por isso a espera tem de ser contada nele.
        let alvo = mach_absolute_time() + AVAudioTime.hostTime(forSeconds: max(0, daqui) * Double(varia.rate))
        guard !isPlaying, liga(), marca() else { return }
        no.play(at: AVAudioTime(hostTime: alvo))
        isPlaying = true
    }

    func pause() {
        let t = currentTime
        largar()
        onde = t
        motor.pause()
    }

    func stop() {
        let t = currentTime
        largar()
        onde = t
        motor.stop()
    }
}
