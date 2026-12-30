import CryptoKit
import Foundation
import UIKit

/// "Continue on your other device" com o ecrã bloqueado: a página está suspensa, por isso é a app que diz
/// ao ponto de encontro que música é e em que segundo vai, e que pára quando o PC fica com ela.
/// Com a app aberta quem fala é a página. Vai tudo cifrado; o servidor não tem a chave.
final class Passagem {
    static let uma = Passagem()
    private let d = UserDefaults.standard
    private var morada: URL?, sala = "", chave: SymmetricKey?
    private var tocava = false, calar = false
    private var id = "", base = 0.0, inicio = 0.0, sessao = ""
    private var ultimoEnvio = Date.distantPast, ultimaFala = Date.distantPast
    private var dif = 0.0, vistas = Set<String>()
    /// Hora do servidor da última vez que a app falou por si: a página usa-a para saber quem é mais recente.
    private(set) var ultimoQ = 0.0

    private init() { ler() }

    private func ler() {
        let c = d.dictionary(forKey: "passa") as? [String: String] ?? [:]
        morada = nil; chave = nil; sala = c["sala"] ?? ""
        guard let u = URL(string: c["url"] ?? ""), u.host != nil, let k = Data(base64Encoded: c["chave"] ?? ""), k.count == 32 else { return }
        morada = u; chave = SymmetricKey(data: k)
    }

    func configurar(url: String, sala: String, chave: String) {
        url.isEmpty ? d.removeObject(forKey: "passa") : d.set(["url": url, "sala": sala, "chave": chave], forKey: "passa")
        ler()
    }

    /// Chamado no fio principal sempre que o motor dá sinal: ao mudar, ao parar e uma vez por segundo a tocar.
    func viu(_ m: Motor) {
        guard morada != nil, let e = m.passagem() else { return }
        let toca = e["p"] as? Bool ?? false, t = e["t"] as? Double ?? 0, novo = m.idAtual, agora = Date()
        let comecou = toca && !tocava, parou = !toca && tocava
        if comecou { inicio = agora.timeIntervalSince1970 * 1000; sessao = String(UUID().uuidString.prefix(8)).lowercased() }
        let b = agora.timeIntervalSince1970 - t, mudou = novo != id || abs(b - base) > 3
        tocava = toca; id = novo; base = b
        guard UIApplication.shared.applicationState == .background else { calar = false; return }
        if parou { if calar { calar = false } else { falar(e) }; return }
        guard toca else { return }
        if comecou || mudou || agora.timeIntervalSince(ultimoEnvio) > 60 { falar(e) } else if agora.timeIntervalSince(ultimaFala) > 20 { falar(nil) }
    }

    private func falar(_ estado: [String: Any]?) {
        guard let morada, let chave else { return }
        ultimaFala = Date()
        var o: [String: Any] = ["s": sala, "de": "ios"]
        if var e = estado {
            ultimoEnvio = ultimaFala
            e["ss"] = sessao
            guard let j = try? JSONSerialization.data(withJSONObject: e), let c = try? AES.GCM.seal(j, using: chave).combined else { return }
            o["d"] = c.base64EncodedString()
        }
        var p = URLRequest(url: morada, timeoutInterval: 12)
        p.httpMethod = "POST"
        p.httpBody = try? JSONSerialization.data(withJSONObject: o)
        // Depois de uma pausa o iOS suspende a app daí a pouco: pede tempo para acabar de enviar.
        var tarefa = UIBackgroundTaskIdentifier.invalid
        let acaba = { if tarefa != .invalid { UIApplication.shared.endBackgroundTask(tarefa); tarefa = .invalid } }
        tarefa = UIApplication.shared.beginBackgroundTask(withName: "passagem", expirationHandler: acaba)
        URLSession.shared.dataTask(with: p) { [weak self] b, _, _ in
            let r = b.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async {
                if let self, let r { self.ouvir(r) }
                acaba()
            }
        }.resume()
    }

    private func ouvir(_ r: [String: Any]) {
        guard let t = (r["t"] as? NSNumber)?.doubleValue else { return }
        dif = t - Date().timeIntervalSince1970 * 1000
        if let q = (r["q"] as? NSNumber)?.doubleValue { ultimoQ = q }
        guard let chave, let o = r["o"] as? [String: Any], let c = Data(base64Encoded: o["d"] as? String ?? ""),
              let x = try? AES.GCM.SealedBox(combined: c), let j = try? AES.GCM.open(x, using: chave),
              let e = try? JSONSerialization.jsonObject(with: j) as? [String: Any],
              let k = e["k"] as? String, let kt = (e["kt"] as? NSNumber)?.doubleValue, vistas.insert(k).inserted else { return }
        // O PC ficou com a música depois de ela ter começado aqui.
        if tocava, kt > inicio + dif, UIApplication.shared.applicationState == .background { calar = true; Motor.comum.pausar() }
    }
}
