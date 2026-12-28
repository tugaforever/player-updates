import CryptoKit
import Foundation
import Network
import UIKit

/// Sincronização com o PC pela rede de casa. O iPhone fica à escuta com a app aberta; quem procura é o PC.
/// Aqui só há transporte e segredo: o que se troca é decidido pela página.
final class Rede {
    static let uma = Rede()
    static let porta: NWEndpoint.Port = 47615
    private static let maximo = 64 << 20

    /// Pedido cifrado de um PC emparelhado, para a página responder.
    var pedido: ((Int, String) -> Void)?
    var mudou: (([String: Any]) -> Void)?

    private let fila = DispatchQueue(label: "rede")
    private let d = UserDefaults.standard
    private var escuta: NWListener?
    private var ligacoes: [ObjectIdentifier: Ligacao] = [:]
    private var respostas: [Int: (String) -> Void] = [:]
    private var conta = 0
    private var codigo: (texto: String, ate: Date, erros: Int, chave: Curve25519.KeyAgreement.PrivateKey)?
    private var ativa = false

    private var id: String {
        if let i = d.string(forKey: "rede-id") { return i }
        let i = UUID().uuidString; d.set(i, forKey: "rede-id"); return i
    }
    /// Um PC de cada vez: { id, nome, chave }.
    private var par: [String: String]? { get { d.dictionary(forKey: "rede-par") as? [String: String] } set { d.set(newValue, forKey: "rede-par") } }
    var ligada: Bool { get { d.bool(forKey: "rede-ligada") } set { d.set(newValue, forKey: "rede-ligada") } }

    private init() {
        let n = NotificationCenter.default
        n.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { [weak self] _ in self?.fila.async { self?.ativa = true; self?.acerta() } }
        n.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil) { [weak self] _ in self?.fila.async { self?.ativa = false; self?.acerta() } }
    }

    // MARK: Pedidos da página

    func comecar() { fila.async { self.ativa = true; self.acerta() } }

    func estado(_ f: @escaping ([String: Any]) -> Void) { fila.async { f(self.resumo()) } }

    private func resumo() -> [String: Any] {
        var r: [String: Any] = ["ligada": ligada, "pc": par?["nome"] ?? "", "escuta": escuta != nil]
        if let c = codigo, c.ate > Date() { r["codigo"] = c.texto }
        return r
    }

    private func avisar() { let r = resumo(); DispatchQueue.main.async { self.mudou?(r) } }

    func ligar(_ sim: Bool) { fila.async { self.ligada = sim; if !sim { self.codigo = nil }; self.acerta(); self.avisar() } }

    /// Código de 6 algarismos, válido 5 minutos e com 5 tentativas.
    func emparelhar() {
        fila.async {
            self.ligada = true
            self.codigo = (String(format: "%06d", Int.random(in: 0..<1_000_000)), Date().addingTimeInterval(300), 0, Curve25519.KeyAgreement.PrivateKey())
            self.acerta(); self.avisar()
            self.fila.asyncAfter(deadline: .now() + 301) { self.avisar() }
        }
    }

    func esquecer() { fila.async { self.par = nil; self.codigo = nil; self.fecharTudo(); self.avisar() } }

    func responder(_ n: Int, _ texto: String) { fila.async { self.respostas.removeValue(forKey: n)?(texto) } }

    // MARK: Escuta

    private func acerta() {
        guard ativa, ligada else { escuta?.cancel(); escuta = nil; fecharTudo(); return }
        guard escuta == nil else { return }
        let p = NWParameters.tcp
        p.allowLocalEndpointReuse = true
        guard let e = try? NWListener(using: p, on: Self.porta) else { return }
        e.newConnectionHandler = { [weak self] c in
            guard let self, self.ligacoes.count < 8 else { return c.cancel() }
            let l = Ligacao(c, self)
            self.ligacoes[ObjectIdentifier(l)] = l
            l.comecar(self.fila)
        }
        e.stateUpdateHandler = { [weak self, weak e] s in
            guard let self, let e, self.escuta === e else { return }
            if case .failed = s { e.cancel(); self.escuta = nil; self.fila.asyncAfter(deadline: .now() + 3) { self.acerta() } }
        }
        escuta = e
        e.start(queue: fila)
    }

    private func fecharTudo() { ligacoes.values.forEach { $0.fechar() }; ligacoes = [:]; respostas = [:] }
    fileprivate func saiu(_ l: Ligacao) { ligacoes[ObjectIdentifier(l)] = nil }

    // MARK: Conversa

    fileprivate func aberta(_ m: [String: Any], _ l: Ligacao) -> [String: Any]? {
        switch m["t"] as? String {
        case "ola":
            var r: [String: Any] = ["app": "player", "v": 1, "id": id, "nome": UIDevice.current.name]
            if let c = codigo, c.ate > Date() { r["pk"] = c.chave.publicKey.rawRepresentation.base64EncodedString() }
            return r
        case "par":
            guard var c = codigo, c.ate > Date(), c.erros < 5,
                  let pk = (m["pk"] as? String).flatMap({ Data(base64Encoded: $0) }), let deles = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: pk),
                  let prova = (m["prova"] as? String).flatMap({ Data(base64Encoded: $0) }), let s = try? c.chave.sharedSecretFromKeyAgreement(with: deles) else { return ["erro": "codigo"] }
            let k = s.hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data(c.texto.utf8), sharedInfo: Data("player-par".utf8), outputByteCount: 32)
            guard HMAC<SHA256>.isValidAuthenticationCode(prova, authenticating: Data("pc".utf8) + pk, using: k) else {
                c.erros += 1; codigo = c.erros < 5 ? c : nil; avisar(); return ["erro": "codigo"]
            }
            let fica = s.hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data(c.texto.utf8), sharedInfo: Data("player-chave".utf8), outputByteCount: 32)
            par = ["id": m["id"] as? String ?? "", "nome": String((m["nome"] as? String ?? "PC").prefix(60)), "chave": fica.withUnsafeBytes { Data($0) }.base64EncodedString()]
            codigo = nil; avisar()
            return ["prova": Data(HMAC<SHA256>.authenticationCode(for: Data("tel".utf8) + pk, using: k)).base64EncodedString()]
        case "s":
            guard let p = par, p["id"] == m["id"] as? String, let k = p["chave"].flatMap({ Data(base64Encoded: $0) }), let deles = (m["sal"] as? String).flatMap({ Data(base64Encoded: $0) }), deles.count == 16 else { return ["erro": "par"] }
            let meu = Data((0..<16).map { _ in UInt8.random(in: 0...255) })
            l.chave = HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: k), salt: deles + meu, info: Data("player-s".utf8), outputByteCount: 32)
            return ["sal": meu.base64EncodedString()]
        default: return nil
        }
    }

    fileprivate func cifrada(_ texto: String, _ f: @escaping (String) -> Void) {
        conta += 1
        let n = conta
        respostas[n] = f
        DispatchQueue.main.async { self.pedido?(n, texto) }
        fila.asyncAfter(deadline: .now() + 40) { [weak self] in self?.respostas.removeValue(forKey: n)?("{\"erro\":\"tempo\"}") }
    }

    fileprivate final class Ligacao {
        private let c: NWConnection
        private unowned let r: Rede
        var chave: SymmetricKey?
        private var entra: UInt64 = 0, sai: UInt64 = 0, visto = Date()

        init(_ c: NWConnection, _ r: Rede) { self.c = c; self.r = r }

        func comecar(_ q: DispatchQueue) {
            c.stateUpdateHandler = { [weak self] s in
                guard let self else { return }
                switch s { case .failed, .cancelled: self.r.saiu(self); default: break }
            }
            c.start(queue: q)
            ler()
        }

        func fechar() { c.cancel() }

        private func ler() {
            c.receive(minimumIncompleteLength: 4, maximumLength: 4) { [weak self] b, _, _, _ in
                guard let self, let b, b.count == 4 else { self?.fechar(); return }
                let n = b.reduce(0) { $0 << 8 | Int($1) }
                // Antes de haver chave só se aceitam mensagens pequenas.
                guard n > 0, n <= (self.chave == nil ? 4096 : Rede.maximo) else { return self.fechar() }
                self.corpo(n, Data())
            }
        }

        private func corpo(_ falta: Int, _ ha: Data) {
            c.receive(minimumIncompleteLength: 1, maximumLength: min(falta, 1 << 18)) { [weak self] b, _, _, _ in
                guard let self, let b, !b.isEmpty else { self?.fechar(); return }
                let t = ha + b
                b.count < falta ? self.corpo(falta - b.count, t) : self.trata(t)
            }
        }

        private func junto(_ lado: UInt8, _ n: UInt64) -> Data { Data([lado]) + withUnsafeBytes(of: n.bigEndian) { Data($0) } }

        private func trata(_ b: Data) {
            if let k = chave {
                guard let s = try? AES.GCM.SealedBox(combined: b), let x = try? AES.GCM.open(s, using: k, authenticating: junto(1, entra)), let t = String(data: x, encoding: .utf8) else { return fechar() }
                entra += 1
                r.cifrada(t) { [weak self] resposta in
                    guard let self, let y = try? AES.GCM.seal(Data(resposta.utf8), using: k, authenticating: self.junto(2, self.sai)).combined else { return }
                    self.sai += 1
                    self.escreve(y)
                    self.ler()
                }
            } else {
                guard let m = (try? JSONSerialization.jsonObject(with: b)) as? [String: Any], let o = r.aberta(m, self), let y = try? JSONSerialization.data(withJSONObject: o) else { return fechar() }
                escreve(y)
                ler()
            }
        }

        private func escreve(_ b: Data) {
            c.send(content: withUnsafeBytes(of: UInt32(b.count).bigEndian) { Data($0) } + b, completion: .contentProcessed { [weak self] e in if e != nil { self?.fechar() } })
        }
    }
}
