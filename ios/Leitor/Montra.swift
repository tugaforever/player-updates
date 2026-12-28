import Foundation
import Network
import UIKit
import WidgetKit

/// Entrega ao widget o que está a tocar. Só aceita ligações de dentro do próprio iPhone.
final class Montra {
    static let uma = Montra()
    private let fila = DispatchQueue(label: "montra")
    private var escuta: NWListener?
    private var corpo = Data()
    private var ultima = Agora()
    private var chave = ""
    private var pequena: (id: String, dados: Data?)?
    private var espera: DispatchWorkItem?

    /// Chamado no fio principal sempre que a música, a capa ou o play mudam.
    func por(titulo: String, artista: String, toca: Bool, id: String, imagem: UIImage?) {
        let k = [titulo, artista, toca ? "1" : "0", id, imagem == nil ? "0" : "1"].joined(separator: "\u{1}")
        guard k != chave else { return }
        chave = k
        espera?.cancel()
        let t = DispatchWorkItem { [weak self] in self?.mostrar(titulo, artista, toca, id, imagem) }
        espera = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: t)
    }

    private func mostrar(_ titulo: String, _ artista: String, _ toca: Bool, _ id: String, _ imagem: UIImage?) {
        // Em pausa o iOS suspende a app daí a pouco: pede uns segundos para o widget vir buscar.
        var tarefa = UIBackgroundTaskIdentifier.invalid
        let acaba = { if tarefa != .invalid { UIApplication.shared.endBackgroundTask(tarefa); tarefa = .invalid } }
        tarefa = UIApplication.shared.beginBackgroundTask(withName: "widget", expirationHandler: acaba)
        DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: acaba)
        let fundo = UIApplication.shared.applicationState == .background
        fila.async {
            if self.pequena?.id != id || self.pequena?.dados == nil { self.pequena = (id, imagem.flatMap(Self.reduzir)) }
            // Só depois de uma pausa em segundo plano é que o iOS pode ter suspendido a app e deixado a escuta sem responder.
            let dormiu = fundo && !self.ultima.toca
            self.ultima = Agora(titulo: titulo, artista: artista, toca: toca, capa: self.pequena?.dados)
            self.corpo = (try? JSONEncoder().encode(self.ultima)) ?? Data()
            if dormiu { self.escuta?.cancel(); self.escuta = nil }
            self.abrir { WidgetCenter.shared.reloadTimelines(ofKind: Agora.widget) }
        }
    }

    private static func reduzir(_ i: UIImage) -> Data? {
        let l: CGFloat = 480, e = l / max(1, min(i.size.width, i.size.height)), s = CGSize(width: i.size.width * e, height: i.size.height * e)
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: l, height: l), format: f).image { _ in
            i.draw(in: CGRect(x: (l - s.width) / 2, y: (l - s.height) / 2, width: s.width, height: s.height))
        }.jpegData(compressionQuality: 0.78)
    }

    private func abrir(_ vez: Int = 0, _ pronta: @escaping () -> Void) {
        if escuta != nil { return pronta() }
        // A porta pode demorar um instante a ficar livre.
        let outra = { [weak self] in guard vez < 12 else { return }; self?.fila.asyncAfter(deadline: .now() + 0.25) { self?.abrir(vez + 1, pronta) } }
        let p = NWParameters.tcp
        p.allowLocalEndpointReuse = true
        p.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: NWEndpoint.Port(rawValue: Agora.porta)!)
        guard let e = try? NWListener(using: p) else { return outra() }
        var avisou = false
        e.newConnectionHandler = { [weak self] c in self?.atender(c) }
        e.stateUpdateHandler = { [weak self, weak e] s in
            guard let self, let e, self.escuta === e else { return }
            switch s {
            case .ready: if !avisou { avisou = true; pronta() }
            case .failed, .waiting: e.cancel(); self.escuta = nil; if !avisou { outra() }
            default: break
            }
        }
        escuta = e
        e.start(queue: fila)
    }

    private func atender(_ c: NWConnection) {
        c.start(queue: fila)
        c.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] _, _, _, _ in
            guard let self else { return c.cancel() }
            let r = Data("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nCache-Control: no-store\r\nContent-Length: \(self.corpo.count)\r\nConnection: close\r\n\r\n".utf8) + self.corpo
            c.send(content: r, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in c.cancel() })
        }
    }
}
