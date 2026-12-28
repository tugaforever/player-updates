import AVFoundation
import CoreImage
import MediaPlayer
import UIKit

/// O iOS 26 só enche o ecrã bloqueado com capas animadas, na vertical (3:4). Isto transforma uma foto
/// normal nesse formato: a capa ocupa toda a largura e o topo é prolongado com desfoque, sem linha visível.
/// Por omissão o vídeo fica parado, por isso faz-se num instante e pode ser preparado logo ao importar.
final class Bloqueio {
    enum Modo: String { case inteira, encher, desligado }

    /// Contagens para se perceber, no próprio iPhone, o que o sistema pediu.
    struct Conta { var feitos = 0, falhas = 0, fotos = 0, videos = 0, erro = "" }

    static var disponivel: Bool {
        if #available(iOS 26.0, *) { return true }
        return false
    }

    static var chaves: [String] {
        if #available(iOS 26.0, *) { return MPNowPlayingInfoCenter.supportedAnimatedArtworkKeys }
        return []
    }

    /// Avisa quando a capa de uma música já pode ir para o ecrã bloqueado.
    var pronto: ((String) -> Void)?
    private(set) var modo = Modo.inteira
    private(set) var mexe = false
    private(set) var conta = Conta()
    /// A que está a tocar passa à frente das capas do resto da biblioteca.
    private let fila = DispatchQueue(label: "leitor.bloqueio", qos: .userInitiated)
    private let calma = DispatchQueue(label: "leitor.bloqueio.calma", qos: .utility)
    private var pedidos: [String: Bool] = [:]
    private var emCurso = Set<String>()
    private var feitas: [String: Any] = [:]
    private var espera: [String: [(URL?) -> Void]] = [:]

    private static let L = 1080, A = 1440, B = 233, parado = (fps: Int32(12), quadros: 48), suave = (fps: Int32(30), quadros: 270)
    static let pasta: URL = {
        let u = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("ecra")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()

    private func ficheiros(_ chave: String) -> (video: URL, foto: URL) {
        let n = chave.filter { $0.isLetter || $0.isNumber || $0 == "-" }
        return (Self.pasta.appendingPathComponent(n + ".mp4"), Self.pasta.appendingPathComponent(n + ".jpg"))
    }

    private func chave(_ id: String, _ video: String) -> String { "\(id)-\(modo.rawValue)5\(mexe ? "-m" : "")\(video.isEmpty ? "" : "-v")" }

    func mudar(_ m: Modo, mexe x: Bool) {
        modo = m
        mexe = x
    }

    /// O objeto para o ecrã bloqueado. Basta a imagem estar pronta: se o vídeo ainda se estiver a fazer,
    /// o sistema mostra a imagem cheia e recebe o vídeo a seguir.
    func arte(_ id: String, video: String) -> Any? {
        guard #available(iOS 26.0, *), modo != .desligado, !id.isEmpty else { return nil }
        let k = chave(id, video)
        if let a = feitas[k] { return a }
        let f = ficheiros(k)
        guard let foto = UIImage(contentsOfFile: f.foto.path) else { return nil }
        let a = MPMediaItemAnimatedArtwork(artworkID: k, previewImageRequestHandler: { [weak self] _, fim in
            fim(foto)
            DispatchQueue.main.async { self?.conta.fotos += 1 }
        }, videoAssetFileURLRequestHandler: { [weak self] _, fim in
            if FileManager.default.fileExists(atPath: f.video.path) { fim(f.video) }
            DispatchQueue.main.async {
                guard let self else { return }
                self.conta.videos += 1
                if FileManager.default.fileExists(atPath: f.video.path) { return }
                if self.pedidos[k] != nil { self.espera[k, default: []].append(fim) } else { fim(nil) }
            }
        })
        if feitas.count > 40 { feitas.removeAll() }
        feitas[k] = a
        return a
    }

    func preparar(_ id: String, video: String, urgente: Bool, capa: @escaping () -> UIImage?) {
        guard Self.disponivel || Self.forcar, modo != .desligado, !id.isEmpty else { return }
        let k = chave(id, video), f = ficheiros(k), m = modo, x = mexe
        guard pedidos[k] != true, !(pedidos[k] == false && !urgente), !FileManager.default.fileExists(atPath: f.video.path) else { return }
        pedidos[k] = urgente
        (urgente ? fila : calma).async {
            let (minha, ativa): (Bool, Bool) = DispatchQueue.main.sync {
                guard self.pedidos[k] != nil, self.emCurso.insert(k).inserted else { return (false, false) }
                return (true, UIApplication.shared.applicationState == .active)
            }
            guard minha else { return }
            var ok = false, erro = "capa"
            if !video.isEmpty, let u = Pasta.url(video) { ok = Self.recortar(u, f.video, f.foto) }
            if !ok, let c = capa()?.cgImage {
                (ok, erro) = Self.filmar(c, m, x, ativa, f.video, f.foto) { DispatchQueue.main.async { self.pronto?(id) } }
            }
            Self.arrumar()
            DispatchQueue.main.async {
                self.pedidos[k] = nil
                self.emCurso.remove(k)
                if ok { self.conta.feitos += 1 } else { self.conta.falhas += 1; self.conta.erro = erro }
                (self.espera.removeValue(forKey: k) ?? []).forEach { $0(ok ? f.video : nil) }
                if ok { self.pronto?(id) }
            }
        }
    }

    /// No simulador a chave pode não existir; os testes geram o vídeo na mesma.
    static var forcar: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.environment["LEITOR_TESTE"] != nil
        #else
        return false
        #endif
    }

    private static func arrumar() {
        let fm = FileManager.default
        guard let l = try? fm.contentsOfDirectory(at: pasta, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        let v = l.filter { $0.pathExtension == "mp4" }.sorted {
            let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return a > b
        }
        for u in v.dropFirst(400) {
            try? fm.removeItem(at: u)
            try? fm.removeItem(at: u.deletingPathExtension().appendingPathExtension("jpg"))
        }
    }

    // MARK: Foto → vídeo

    private static func contexto(_ l: Int, _ a: Int, dados: UnsafeMutableRawPointer? = nil, linha: Int = 0) -> CGContext? {
        CGContext(data: dados, width: l, height: a, bitsPerComponent: 8, bytesPerRow: linha, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    }

    /// A capa inteira, a toda a largura, na zona que o iOS deixa nítida (medida num iPhone: o sistema desfoca
    /// o princípio e o último quinto do vídeo). Acima e abaixo fica o reflexo da própria capa. O desfoque
    /// cresce aos poucos, a começar ainda dentro da capa, para não haver corte nem se notar o reflexo.
    private static func compor(_ c: CGImage, _ gpu: Bool) -> CGImage? {
        let w = CGFloat(L), h = CGFloat(A)
        guard let x = contexto(L, A) else { return nil }
        x.interpolationQuality = .high
        let b = CGFloat(B), t = b + w, onde = CGRect(x: 0, y: b, width: w, height: w)
        x.draw(c, in: onde)
        for (zona, eixo) in [(CGRect(x: 0, y: t, width: w, height: h - t), t), (CGRect(x: 0, y: 0, width: w, height: b), b)] {
            x.saveGState()
            x.clip(to: zona)
            x.translateBy(x: 0, y: 2 * eixo)
            x.scaleBy(x: 1, y: -1)
            x.draw(c, in: onde)
            x.restoreGState()
        }
        guard let base = x.makeImage() else { return nil }
        let i = CIImage(cgImage: base), area = i.extent
        // Quanto desfoque leva cada linha (de cima para baixo): cresce devagar, em curva, sem degraus.
        func curva(_ v: CGFloat) -> CGFloat { let k = min(1, max(0, v)); return k * k * (3 - 2 * k) }
        let raios: [CGFloat] = [0, 2, 4, 8, 14, 22, 32, 45, 58, 70], cima = h - t, fim = cima + w
        let quanto = (0..<A).map { n -> CGFloat in
            let y = CGFloat(n)
            return 70 * max(curva((cima + 140 - y) / (cima + 140)), curva((y - fim + 120) / 270))
        }
        var tudo = i
        for n in 1..<raios.count {
            // Cada camada mais desfocada entra só nas linhas que já passaram a anterior.
            var cinza = [UInt8](repeating: 0, count: L * A)
            for y in 0..<A {
                let v = UInt8(255 * min(1, max(0, (quanto[y] - raios[n - 1]) / (raios[n] - raios[n - 1]))))
                if v > 0 { for x in 0..<L { cinza[y * L + x] = v } }
            }
            guard let d = CGDataProvider(data: Data(cinza) as CFData),
                  let m = CGImage(width: L, height: A, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: L, space: CGColorSpaceCreateDeviceGray(),
                                  bitmapInfo: [], provider: d, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { return base }
            let camada = i.clampedToExtent().applyingGaussianBlur(sigma: Double(raios[n])).cropped(to: area)
            tudo = camada.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: tudo, kCIInputMaskImageKey: CIImage(cgImage: m)]).cropped(to: area)
        }
        // Em segundo plano o iOS não deixa usar a placa gráfica.
        let ctx = CIContext(options: [.useSoftwareRenderer: !gpu, .workingColorSpace: NSNull(), .outputColorSpace: NSNull()])
        guard let feito = ctx.createCGImage(tudo, from: area) else { return base }
        return feito.copy(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!) ?? feito
    }

    /// `fase` vai de 0 a 1 e volta ao mesmo sítio, por isso o ciclo não se nota.
    private static func desenhar(_ x: CGContext, _ base: CGImage, _ modo: Modo, fase: Double) {
        let w = CGFloat(L), h = CGFloat(A), a = 2 * Double.pi * fase
        let vai = CGFloat((1 - cos(a)) / 2), lado = CGFloat(sin(a))
        x.interpolationQuality = .medium
        if modo == .inteira {
            let z = 1 + 0.05 * vai, meio = CGFloat(B) + w / 2
            x.draw(base, in: CGRect(x: (w - w * z) / 2, y: meio * (1 - z), width: w * z, height: h * z))
        } else {
            let c = h * (1 + 0.085 * vai)
            x.draw(base, in: CGRect(x: (w - c) / 2 + 26 * lado * vai, y: (h - c) / 2, width: c, height: c))
        }
    }

    private static func filmar(_ capa: CGImage, _ modo: Modo, _ mexe: Bool, _ gpu: Bool, _ destino: URL, _ foto: URL, _ temFoto: () -> Void) -> (Bool, String) {
        let (fps, quadros) = mexe ? (suave.fps, suave.quadros) : (parado.fps, parado.quadros)
        let tmp = destino.appendingPathExtension("tmp"), fm = FileManager.default
        try? fm.removeItem(at: tmp)
        // A composição faz-se uma vez; cada quadro só a desloca (ou repete, se estiver parada).
        var pronta: CGImage?
        if modo == .inteira { pronta = compor(capa, gpu) } else if let q = contexto(A, A) {
            q.interpolationQuality = .high
            q.draw(capa, in: CGRect(x: 0, y: 0, width: A, height: A))
            pronta = q.makeImage()
        }
        guard let base = pronta, let um = contexto(L, A) else { return (false, "compor") }
        desenhar(um, base, modo, fase: 0)
        guard let i = um.makeImage(), let j = UIImage(cgImage: i).jpegData(compressionQuality: 0.92), (try? j.write(to: foto, options: .atomic)) != nil else { return (false, "foto") }
        temFoto()
        guard let w = try? AVAssetWriter(outputURL: tmp, fileType: .mp4) else { return (false, "criar") }
        let e = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: L, AVVideoHeightKey: A,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 3_500_000, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel],
        ])
        e.expectsMediaDataInRealTime = false
        let ad = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: e, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: L, kCVPixelBufferHeightKey as String: A,
        ])
        guard w.canAdd(e) else { return (false, "formato") }
        w.add(e)
        guard w.startWriting() else { return (false, "iniciar: \(w.error?.localizedDescription ?? "")") }
        w.startSession(atSourceTime: .zero)
        for n in 0..<quadros {
            let certo: Bool = autoreleasepool {
                var espera = 0
                while !e.isReadyForMoreMediaData, w.status == .writing, espera < 2000 { Thread.sleep(forTimeInterval: 0.005); espera += 1 }
                guard w.status == .writing, e.isReadyForMoreMediaData, let pool = ad.pixelBufferPool else { return false }
                var pb: CVPixelBuffer?
                CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
                guard let pb else { return false }
                CVPixelBufferLockBaseAddress(pb, [])
                defer { CVPixelBufferUnlockBaseAddress(pb, []) }
                guard let x = contexto(L, A, dados: CVPixelBufferGetBaseAddress(pb), linha: CVPixelBufferGetBytesPerRow(pb)) else { return false }
                desenhar(x, base, modo, fase: mexe ? Double(n) / Double(quadros) : 0)
                return ad.append(pb, withPresentationTime: CMTime(value: CMTimeValue(n), timescale: fps))
            }
            if !certo { let m = w.error?.localizedDescription ?? "quadro"; w.cancelWriting(); try? fm.removeItem(at: tmp); return (false, m) }
        }
        e.markAsFinished()
        let s = DispatchSemaphore(value: 0)
        w.finishWriting { s.signal() }
        s.wait()
        guard w.status == .completed else { return (false, w.error?.localizedDescription ?? "fechar") }
        try? FileManager.default.removeItem(at: destino)
        return ((try? fm.moveItem(at: tmp, to: destino)) != nil, "guardar")
    }

    // MARK: Vídeo do utilizador → 3:4

    private static func recortar(_ origem: URL, _ destino: URL, _ foto: URL) -> Bool {
        let bem = AVURLAsset(url: origem), tmp = destino.deletingPathExtension().appendingPathExtension("tmp.mp4")
        try? FileManager.default.removeItem(at: tmp)
        let w = CGFloat(L), h = CGFloat(A), s = DispatchSemaphore(value: 0)
        let comp = AVMutableVideoComposition(asset: bem) { r in
            let i = r.sourceImage, e = i.extent, z = max(w / e.width, h / e.height)
            let g = i.transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY)).transformed(by: CGAffineTransform(scaleX: z, y: z))
                .transformed(by: CGAffineTransform(translationX: (w - e.width * z) / 2, y: (h - e.height * z) / 2))
            r.finish(with: g.cropped(to: CGRect(x: 0, y: 0, width: w, height: h)), context: nil)
        }
        comp.renderSize = CGSize(width: w, height: h)
        guard let x = AVAssetExportSession(asset: bem, presetName: AVAssetExportPresetHighestQuality) else { return false }
        x.outputURL = tmp
        x.outputFileType = .mp4
        x.videoComposition = comp
        x.timeRange = CMTimeRange(start: .zero, duration: CMTimeMinimum(bem.duration, CMTime(seconds: 20, preferredTimescale: 600)))
        x.exportAsynchronously { s.signal() }
        s.wait()
        let g = AVAssetImageGenerator(asset: AVURLAsset(url: tmp))
        guard x.status == .completed, let i = try? g.copyCGImage(at: .zero, actualTime: nil),
              let j = UIImage(cgImage: i).jpegData(compressionQuality: 0.9), (try? j.write(to: foto, options: .atomic)) != nil else { return false }
        return (try? FileManager.default.moveItem(at: tmp, to: destino)) != nil
    }
}
