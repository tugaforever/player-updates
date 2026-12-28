import Foundation
import UniformTypeIdentifiers
import WebKit

/// As músicas vivem na pasta Documentos da app: é a que aparece no computador (por cabo) e na app Ficheiros.
enum Pasta {
    static let documentos = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].resolvingSymlinksInPath()
    static let dados: URL = {
        let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u.appendingPathComponent("leitor-dados.json")
    }()
    static let tipos: Set<String> = ["mp3", "m4a", "aac", "flac", "wav", "aif", "aiff", "alac", "lrc", "json", "mp4", "mov", "m4v"]

    /// Músicas que vieram dentro da própria app. Os nomes começam por "@/" e só se podem ler.
    static let incluidas = Bundle.main.bundleURL.appendingPathComponent("musicas").resolvingSymlinksInPath()

    /// Nunca sai das duas pastas, mesmo que o nome traga "..".
    static func url(_ nome: String) -> URL? {
        if nome.hasPrefix("@/") {
            let u = incluidas.appendingPathComponent(String(nome.dropFirst(2))).standardizedFileURL.resolvingSymlinksInPath()
            return u.path.hasPrefix(incluidas.path + "/") ? u : nil
        }
        let u = documentos.appendingPathComponent(nome).standardizedFileURL.resolvingSymlinksInPath()
        return u.path.hasPrefix(documentos.path + "/") ? u : nil
    }

    static func lista() -> [[String: Any]]? {
        guard let minhas = ler(documentos, "") else { return nil }
        let ha = FileManager.default.fileExists(atPath: incluidas.path)
        return minhas + (ha ? ler(incluidas, "@/") ?? [] : [])
    }

    private static func ler(_ pasta: URL, _ prefixo: String) -> [[String: Any]]? {
        let chaves: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        guard let e = FileManager.default.enumerator(at: pasta, includingPropertiesForKeys: chaves, options: [.skipsHiddenFiles]) else { return nil }
        var saida: [[String: Any]] = []
        for case let u as URL in e where tipos.contains(u.pathExtension.lowercased()) {
            guard let v = try? u.resourceValues(forKeys: Set(chaves)), v.isRegularFile == true, (v.fileSize ?? 0) > 0 else { continue }
            let nome = prefixo + String(u.resolvingSymlinksInPath().path.dropFirst(pasta.path.count + 1))
            saida.append(["n": nome, "s": v.fileSize ?? 0, "m": Int((v.contentModificationDate ?? .distantPast).timeIntervalSince1970)])
        }
        return saida
    }

    /// Copia para a pasta sem substituir nada; o mesmo ficheiro não entra duas vezes.
    static func juntar(_ origem: URL) {
        let fm = FileManager.default
        let base = origem.deletingPathExtension().lastPathComponent, ext = origem.pathExtension
        let tamanho = (try? fm.attributesOfItem(atPath: origem.path)[.size]) as? Int
        for i in 1...99 {
            let destino = documentos.appendingPathComponent(i == 1 ? origem.lastPathComponent : "\(base) \(i).\(ext)")
            if fm.fileExists(atPath: destino.path) {
                if let t = tamanho, (try? fm.attributesOfItem(atPath: destino.path)[.size]) as? Int == t { return }
                continue
            }
            try? fm.copyItem(at: origem, to: destino)
            return
        }
    }
}

/// Serve a interface e as músicas à página, sem internet: leitor://app/...
final class Servidor: NSObject, WKURLSchemeHandler {
    private let daApp = Bundle.main.resourceURL!.appendingPathComponent("web").resolvingSymlinksInPath()

    func webView(_ webView: WKWebView, start tarefa: WKURLSchemeTask) {
        guard let pedido = tarefa.request.url else { return falhar(tarefa) }
        let caminho = pedido.path
        var ficheiro: URL?
        if caminho.hasPrefix("/ficheiros/") {
            ficheiro = Pasta.url(String(caminho.dropFirst("/ficheiros/".count)))
        } else {
            // O catálogo de nomes vem só dentro da app; a página pode ser uma versão descarregada.
            let web = caminho.hasPrefix("/catalogo/") ? daApp : Atualizacao.uma.pasta
            let u = web.appendingPathComponent(caminho == "/" ? "index.html" : caminho).standardizedFileURL
            if u.path.hasPrefix(web.path + "/") { ficheiro = u }
        }
        guard let f = ficheiro, let dados = try? Data(contentsOf: f, options: .mappedIfSafe) else {
            let r = HTTPURLResponse(url: pedido, statusCode: 404, httpVersion: "HTTP/1.1", headerFields: ["Content-Length": "0"])!
            tarefa.didReceive(r)
            tarefa.didFinish()
            return
        }
        // Só o princípio do ficheiro, quando a página o pede: chega para ler os dados de um WAV enorme.
        if let faixa = tarefa.request.value(forHTTPHeaderField: "Range"), faixa.hasPrefix("bytes=0-"), let fim = Int(faixa.dropFirst(8)), fim + 1 < dados.count {
            let parte = dados.subdata(in: 0..<(fim + 1))
            tarefa.didReceive(HTTPURLResponse(url: pedido, statusCode: 206, httpVersion: "HTTP/1.1", headerFields: [
                "Content-Type": tipo(f.pathExtension.lowercased()), "Content-Length": String(parte.count), "Content-Range": "bytes 0-\(fim)/\(dados.count)",
            ])!)
            tarefa.didReceive(parte)
            tarefa.didFinish()
            return
        }
        let r = HTTPURLResponse(url: pedido, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [
            "Content-Type": tipo(f.pathExtension.lowercased()),
            "Content-Length": String(dados.count),
            "Cache-Control": "no-cache",
        ])!
        tarefa.didReceive(r)
        tarefa.didReceive(dados)
        tarefa.didFinish()
    }

    func webView(_ webView: WKWebView, stop tarefa: WKURLSchemeTask) {}

    private func falhar(_ tarefa: WKURLSchemeTask) { tarefa.didFailWithError(URLError(.badURL)) }

    private func tipo(_ ext: String) -> String {
        switch ext {
        case "html": return "text/html; charset=utf-8"
        case "js": return "text/javascript; charset=utf-8"
        case "json": return "application/json; charset=utf-8"
        case "lrc", "txt": return "text/plain; charset=utf-8"
        case "woff2": return "font/woff2"
        case "mp3": return "audio/mpeg"
        case "m4a", "alac": return "audio/mp4"
        case "flac": return "audio/flac"
        default: return UTType(filenameExtension: ext)?.preferredMIMEType ?? "application/octet-stream"
        }
    }
}
