import CryptoKit
import Foundation
import UIKit

/// A interface é uma página: pode ser trocada sem reinstalar a app. Isto procura uma versão mais recente,
/// confirma cada ficheiro e só a adota se ela abrir bem. Se falhar, volta sozinha à anterior.
final class Atualizacao {
    static let uma = Atualizacao()
    /// Sobe quando a parte nativa ganha comandos de que a página precisa.
    static let nivel = 3

    private struct Manifesto: Codable { let n: Int; let minimo: Int; let ficheiros: [String: String] }

    /// Diz à janela para abrir outra vez a página.
    var recarregar: (() -> Void)?
    /// "nova": há uma versão pronta a usar; "ipa": a seguinte precisa de reinstalar a app.
    var avisar: ((String) -> Void)?

    private let base = Bundle.main.resourceURL!.appendingPathComponent("web").resolvingSymlinksInPath()
    private let raiz: URL
    private let d = UserDefaults.standard
    private let fm = FileManager.default
    private var emUso = 0
    private var aProcurar = false
    private var ultima = Date.distantPast
    private var prazo: DispatchWorkItem?

    private var origem: URL {
        #if DEBUG
        if let s = ProcessInfo.processInfo.environment["LEITOR_ATUALIZACOES"], let u = URL(string: s) { return u }
        #endif
        return URL(string: "https://raw.githubusercontent.com/tugaforever/player-updates/main/")!
    }

    private var daApp: Int { manifesto(base)?.n ?? 0 }
    private var provada: Int { get { d.integer(forKey: "web-provada") } set { d.set(newValue, forKey: "web-provada") } }
    private var pronta: Int { get { d.integer(forKey: "web-pronta") } set { d.set(newValue, forKey: "web-pronta") } }
    private var rejeitada: Int { get { d.integer(forKey: "web-rejeitada") } set { d.set(newValue, forKey: "web-rejeitada") } }
    private var tentativas: Int { get { d.integer(forKey: "web-tentativas") } set { d.set(newValue, forKey: "web-tentativas") } }

    private init() {
        var r = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("web")
        try? fm.createDirectory(at: r, withIntermediateDirectories: true)
        var v = URLResourceValues()
        v.isExcludedFromBackup = true
        try? r.setResourceValues(v)
        raiz = r.resolvingSymlinksInPath()
        // Uma app reinstalada com uma página mais nova manda sobre o que foi descarregado antes.
        if provada <= daApp { provada = 0 }
        if pronta <= daApp { pronta = 0 }
        emUso = provada > 0 && inteira(provada) ? provada : daApp
        limpar()
    }

    /// De onde sai a página neste momento.
    var pasta: URL { emUso == daApp ? base : pasta(emUso) }

    var estado: [String: Any] { ["n": emUso, "pronta": pronta, "nivel": Self.nivel, "falhou": rejeitada] }

    private func pasta(_ n: Int) -> URL { raiz.appendingPathComponent(String(n)) }

    private func manifesto(_ u: URL) -> Manifesto? {
        guard let b = try? Data(contentsOf: u.appendingPathComponent("versao.json")) else { return nil }
        return try? JSONDecoder().decode(Manifesto.self, from: b)
    }

    private func soma(_ b: Data) -> String { SHA256.hash(data: b).map { String(format: "%02x", $0) }.joined() }

    private func inteira(_ n: Int) -> Bool {
        guard let m = manifesto(pasta(n)), m.n == n, m.minimo <= Self.nivel else { return false }
        return m.ficheiros.allSatisfy { k, v in (try? Data(contentsOf: pasta(n).appendingPathComponent(k))).map { soma($0) == v } ?? false }
    }

    private func limpar() {
        for u in (try? fm.contentsOfDirectory(at: raiz, includingPropertiesForKeys: nil)) ?? [] {
            if ![emUso, provada, pronta].contains(Int(u.lastPathComponent) ?? -1) { try? fm.removeItem(at: u) }
        }
    }

    // MARK: Experimentar e voltar atrás

    /// Passa a usar a versão descarregada. Fica à experiência até a página dizer que abriu bem.
    @discardableResult
    func adotar() -> Bool {
        guard pronta > 0, pronta != emUso else { return false }
        guard tentativas < 2, inteira(pronta) else { rejeitar(); return false }
        tentativas += 1
        emUso = pronta
        vigiar()
        return true
    }

    private func vigiar() {
        prazo?.cancel()
        let p = DispatchWorkItem { [weak self] in
            guard let self, self.emUso == self.pronta, self.pronta > 0 else { return }
            // Com a app fechada a página está parada: não é culpa da versão.
            if UIApplication.shared.applicationState != .active { return self.vigiar() }
            self.voltarAtras()
        }
        prazo = p
        DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: p)
    }

    private func rejeitar() {
        rejeitada = pronta
        pronta = 0
        tentativas = 0
    }

    private func voltarAtras() {
        prazo?.cancel()
        rejeitar()
        emUso = provada > 0 && inteira(provada) ? provada : daApp
        limpar()
        recarregar?()
    }

    /// A página abriu e desenhou a biblioteca.
    func abriuBem() {
        guard pronta > 0, emUso == pronta else { return }
        prazo?.cancel()
        provada = pronta
        pronta = 0
        tentativas = 0
        limpar()
    }

    // MARK: Procurar

    /// Resposta: "nova", "atual", "ipa" ou "erro".
    func procurar(ja: Bool, _ fim: ((String) -> Void)? = nil) {
        guard !aProcurar, ja || Date().timeIntervalSince(ultima) > 600 else { fim?(pronta > 0 ? "nova" : "atual"); return }
        aProcurar = true
        ultima = Date()
        Task { @MainActor in
            let r = await self.buscar(ja)
            self.aProcurar = false
            if r != "atual", r != "erro" { self.avisar?(r) }
            fim?(r)
        }
    }

    private func ler(_ nome: String) async throws -> Data {
        var c = URLComponents(url: origem.appendingPathComponent(nome), resolvingAgainstBaseURL: false)!
        if c.scheme == "https" { c.queryItems = [URLQueryItem(name: "t", value: String(Int(Date().timeIntervalSince1970)))] }
        let p = URLRequest(url: c.url!, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 20)
        let (b, r) = try await URLSession.shared.data(for: p)
        if let h = r as? HTTPURLResponse, h.statusCode != 200 { throw URLError(.badServerResponse) }
        return b
    }

    @MainActor
    private func buscar(_ ja: Bool) async -> String {
        do {
            let bruto = try await ler("versao.json"), m = try JSONDecoder().decode(Manifesto.self, from: bruto)
            guard m.n > max(daApp, emUso, provada) else { return "atual" }
            if m.minimo > Self.nivel { return "ipa" }
            if m.n == pronta { return "nova" }
            if m.n == rejeitada, !ja { return "atual" }
            guard m.ficheiros["index.html"] != nil, m.ficheiros.count < 50 else { return "erro" }
            let destino = pasta(m.n)
            try? fm.removeItem(at: destino)
            for (nome, certa) in m.ficheiros {
                guard nome.range(of: #"^[A-Za-z0-9_-]+(/[A-Za-z0-9_-]+)*\.[a-z0-9]+$"#, options: .regularExpression) != nil else { return "erro" }
                // O que não mudou aproveita-se; o resto descarrega-se.
                var b = (try? Data(contentsOf: pasta.appendingPathComponent(nome))) ?? Data()
                if soma(b) != certa { b = try await ler(nome) }
                guard soma(b) == certa else { try? fm.removeItem(at: destino); return "erro" }
                let u = destino.appendingPathComponent(nome)
                try fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
                try b.write(to: u, options: .atomic)
            }
            try bruto.write(to: destino.appendingPathComponent("versao.json"), options: .atomic)
            pronta = m.n
            tentativas = 0
            if m.n == rejeitada { rejeitada = 0 }
            return "nova"
        } catch { return "erro" }
    }
}
