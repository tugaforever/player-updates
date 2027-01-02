import SwiftUI
import UIKit
import UniformTypeIdentifiers
import WebKit

/// O único ecrã: a interface web, o motor de som e a pasta de músicas ligados entre si.
final class Janela: UIViewController, WKScriptMessageHandlerWithReply, WKNavigationDelegate, WKUIDelegate, UIDocumentPickerDelegate {
    private let motor = Motor.comum
    private let inclinacao = Inclinacao()
    private var web: WKWebView!
    private var escolha: (() -> Void)?
    private weak var vidro: UIView?
    private weak var separadores: UIView?

    override func loadView() {
        let c = WKWebViewConfiguration()
        c.setURLSchemeHandler(Servidor(), forURLScheme: "leitor")
        c.allowsInlineMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = []
        c.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "leitor")
        web = WKWebView(frame: .zero, configuration: c)
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.scrollView.bounces = false
        web.allowsLinkPreview = false
        web.navigationDelegate = self
        web.uiDelegate = self
        #if DEBUG
        web.isInspectable = true
        #endif
        view = web
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        inclinacao.mudou = { [weak self] x, y in self?.web.evaluateJavaScript("window.LI&&LI(\(String(format: "%.3f,%.3f", x, y)))", completionHandler: nil) }
        motor.avisar = { [weak self] d in self?.enviar(d) }
        Rede.uma.pedido = { [weak self] n, t in self?.enviar(["e": "sinc", "n": n, "corpo": t]) }
        Rede.uma.mudou = { [weak self] r in self?.enviar(["e": "rede", "r": r]) }
        Rede.uma.comecar()
        NotificationCenter.default.addObserver(self, selector: #selector(voltou), name: UIApplication.didBecomeActiveNotification, object: nil)
        if #available(iOS 26.0, *) { porBarra() }
        let a = Atualizacao.uma
        a.recarregar = { [weak self] in self?.abrir() }
        a.avisar = { [weak self] r in self?.enviar(["e": "versao", "r": r]) }
        a.adotar()
        abrir()
        NotificationCenter.default.addObserver(self, selector: #selector(saiu), name: UIApplication.didEnterBackgroundNotification, object: nil)
    }

    @available(iOS 26.0, *)
    private func porBarra() {
        let h = UIHostingController(rootView: Barra(e: motor.barra) { [weak self] a in self?.enviar(["e": "barra", "a": a]) })
        h.view.backgroundColor = .clear
        h.sizingOptions = .intrinsicContentSize
        h.safeAreaRegions = []
        addChild(h)
        view.addSubview(h.view)
        h.view.translatesAutoresizingMaskIntoConstraints = false
        let s = Separadores()
        s.faz = { [weak self] a in self?.enviar(["e": "barra", "a": a]) }
        s.translatesAutoresizingMaskIntoConstraints = false
        s.alpha = 0
        view.addSubview(s)
        separadores = s
        NSLayoutConstraint.activate([
            h.view.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            h.view.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            h.view.bottomAnchor.constraint(equalTo: s.topAnchor, constant: -6),
            s.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            s.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            s.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        h.didMove(toParent: self)
        vidro = h.view
        h.view.isUserInteractionEnabled = false
    }

    private func abrir() {
        inclinacao.ligar(false)
        Tela.uma.cheia = false
        web.load(URLRequest(url: URL(string: "leitor://app/index.html")!))
    }

    /// O iOS pode deitar fora a página quando falta memória; a música continua e a página volta.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { abrir() }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(["leitor", "blob", "about"].contains(navigationAction.request.url?.scheme ?? "") ? .allow : .cancel)
    }

    private var fora: Date?
    @objc private func saiu() { fora = Date() }

    @objc private func voltou() {
        // A página decide se troca já para a versão nova: não o faz com um editor aberto.
        let pausa = fora.map { Date().timeIntervalSince($0) } ?? 0
        fora = nil
        enviar(["e": "voltou", "p": pausa])
        Atualizacao.uma.procurar(ja: false)
        motor.estado()
        motor.adiantar()
    }

    private func enviar(_ d: [String: Any]) {
        guard let j = try? JSONSerialization.data(withJSONObject: d), let s = String(data: j, encoding: .utf8) else { return }
        web.evaluateJavaScript("window.LN&&window.LN(\(s))", completionHandler: nil)
    }

    // MARK: Pedidos da página

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage, replyHandler: @escaping (Any?, String?) -> Void) {
        guard message.frameInfo.isMainFrame, let d = message.body as? [String: Any], let c = d["c"] as? String else { return replyHandler(nil, "pedido") }
        func num(_ k: String) -> Double { (d[k] as? NSNumber)?.doubleValue ?? 0 }
        func sim(_ k: String) -> Bool { (d[k] as? NSNumber)?.boolValue ?? false }
        func txt(_ k: String) -> String { d[k] as? String ?? "" }
        switch c {
        case "lista":
            DispatchQueue.global(qos: .userInitiated).async {
                let l = Pasta.lista()
                DispatchQueue.main.async { l == nil ? replyHandler(nil, "lista") : replyHandler(l, nil) }
            }
            return
        case "duracao":
            let n = txt("n")
            DispatchQueue.global(qos: .userInitiated).async {
                let t = Motor.duracao(n)
                DispatchQueue.main.async { replyHandler(t, nil) }
            }
            return
        case "escolher":
            escolher { replyHandler(true, nil) }
            return
        case "apagar":
            if !txt("n").hasPrefix("@/"), let u = Pasta.url(txt("n")) { try? FileManager.default.removeItem(at: u) }
        case "fila":
            let itens = (d["itens"] as? [[String: Any]] ?? []).compactMap(Item.init)
            motor.fila(itens, versao: Int(num("v")), i: Int(num("i")), tocar: sim("tocar"), t: num("t"), manter: sim("manter"))
        case "opcoes":
            motor.opcoes(mistura: num("mistura"), repetirUma: sim("repetir"), pararNoFim: sim("fim"), dormir: num("dormir"))
        case "sistema":
            let k = motor.bloqueio.conta
            return replyHandler(["vidro": vidro != nil, "vibra": true, "atalhos": true, "luz": true, "cheio": true, "sinc": true, "recebe": true, "widget": true, "gif": true, "vel": true, "laco": true, "inclina": inclinacao.ha, "ecra": Bloqueio.disponivel || Bloqueio.forcar, "ios": UIDevice.current.systemVersion,
                                 "chaves": Bloqueio.chaves.count, "poupanca": ProcessInfo.processInfo.isLowPowerModeEnabled, "reduz": UIAccessibility.isReduceMotionEnabled,
                                 "feitos": k.feitos, "falhas": k.falhas, "fotos": k.fotos, "videos": k.videos, "erro": k.erro] as [String: Any], nil)
        case "inclina": inclinacao.ligar(sim("sim"))
        case "cheio": Tela.uma.cheia = sim("sim")
        case "batida":
            let n = txt("n")
            DispatchQueue.global(qos: .userInitiated).async {
                let b = Batida.de(n)?.base64EncodedString()
                DispatchQueue.main.async { replyHandler(b, nil) }
            }
            return
        case "rede":
            Rede.uma.estado { r in DispatchQueue.main.async { replyHandler(r, nil) } }
            return
        case "chegalivre": return replyHandler(["livre": Chegada.livre()], nil)
        case "chegaha":
            Chegada.ha(txt("n"), Int(num("tam"))) { r in DispatchQueue.main.async { replyHandler(r, nil) } }
            return
        case "chegajunta":
            Chegada.junta(txt("n"), Int(num("tam")), Int(num("o")), txt("b")) { r in DispatchQueue.main.async { replyHandler(r, nil) } }
            return
        case "redeligar": Rede.uma.ligar(sim("sim"))
        case "redecodigo": Rede.uma.emparelhar()
        case "redeesquece": Rede.uma.esquecer()
        case "sincresp": Rede.uma.responder(Int(num("n")), txt("corpo"))
        case "vibra": Toques.da(txt("t"))
        case "toques": Toques.ligados = sim("sim")
        case "atalhos": Biblioteca.guardar(d["dados"] as? [String: Any] ?? [:])
        case "abriu": Atualizacao.uma.abriuBem()
        case "versao": return replyHandler(Atualizacao.uma.estado, nil)
        case "procurar":
            Atualizacao.uma.procurar(ja: true) { replyHandler($0, nil) }
            return
        case "atualizar":
            replyHandler(true, nil)
            if Atualizacao.uma.adotar() { abrir() }
            return
        case "medir":
            let n = txt("n")
            DispatchQueue.global(qos: .utility).async {
                let r = Motor.medir(n)
                DispatchQueue.main.async { replyHandler(r, nil) }
            }
            return
        case "bloqueio": motor.modoBloqueio(txt("modo"), mexe: sim("mexe"))
        case "todas": motor.adiantarTodas()
        case "faltam":
            return replyHandler((d["ids"] as? [String] ?? []).filter(motor.falta), nil)
        case "barra":
            let b = motor.barra
            b.titulo = txt("titulo")
            b.artista = txt("artista")
            b.toca = sim("toca")
            b.parte = txt("parte")
            b.visivel = sim("visivel")
            motor.capaBarra(txt("capa"))
            vidro?.isUserInteractionEnabled = b.visivel
            if #available(iOS 26.0, *), let s = separadores as? Separadores {
                s.mostrar(b.parte)
                s.isUserInteractionEnabled = b.visivel
                let v: CGFloat = b.visivel ? 1 : 0
                if s.alpha != v {
                    UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                        s.alpha = v
                        s.transform = b.visivel ? .identity : CGAffineTransform(translationX: 0, y: 26)
                    }
                }
            }
        case "tema":
            overrideUserInterfaceStyle = ["light": .light, "dark": .dark][txt("tema")] ?? .unspecified
        case "tocar": motor.tocar()
        case "pausar": motor.pausar()
        case "ir": motor.ir(num("t"))
        case "laco": motor.repetir(num("a"), num("b"), sim("sim"))
        case "parar": motor.parar()
        case "estado": return replyHandler(motor.resumoCompleto(), nil)
        case "capa":
            if let b = Data(base64Encoded: txt("b")) { motor.capa(txt("id"), b) }
        case "faltagif": return replyHandler((d["ids"] as? [String] ?? []).filter(motor.faltaGif), nil)
        case "capagif":
            if let b = Data(base64Encoded: txt("b")) { motor.capaGif(txt("id"), b) }
        case "copia": try? Data(txt("texto").utf8).write(to: Pasta.dados, options: .atomic)
        case "lercopia": return replyHandler((try? String(contentsOf: Pasta.dados, encoding: .utf8)) ?? "", nil)
        case "partilhar":
            let u = FileManager.default.temporaryDirectory.appendingPathComponent("player-backup.json")
            try? Data(txt("texto").utf8).write(to: u, options: .atomic)
            let a = UIActivityViewController(activityItems: [u], applicationActivities: nil)
            a.popoverPresentationController?.sourceView = view
            a.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            present(a, animated: true)
        #if DEBUG
        case "ensaio":
            let n = txt("n")
            Task { @MainActor in
                do {
                    if n == "favoritas" { _ = try await TocarFavoritas().perform() }
                    if n == "baralhar" { _ = try await BaralharTudo().perform() }
                    if n == "alternar" { _ = try await TocarOuPausar().perform() }
                    if n == "seguinte" { _ = try await MusicaSeguinte().perform() }
                    if n.hasPrefix("lista:") {
                        let a = TocarLista()
                        guard let l = try await ProcuraListas().entities(matching: String(n.dropFirst(6))).first else { return replyHandler("nada encontrado", nil) }
                        a.lista = l
                        _ = try await a.perform()
                    }
                    if n.hasPrefix("cancao:") {
                        let a = TocarCancao()
                        guard let c = try await ProcuraCancoes().entities(matching: String(n.dropFirst(7))).first else { return replyHandler("nada encontrado", nil) }
                        a.cancao = c
                        _ = try await a.perform()
                    }
                    replyHandler("ok", nil)
                } catch { replyHandler("erro: \(error)", nil) }
            }
            return
        #endif
        case "registo":
            #if DEBUG
            Teste.escrever(txt("texto"))
            #endif
        default: return replyHandler(nil, "desconhecido")
        }
        replyHandler(true, nil)
    }

    private func escolher(_ fim: @escaping () -> Void) {
        let tipos: [UTType] = [.audio, .movie, .json, .plainText] + ["flac", "lrc"].compactMap { UTType(filenameExtension: $0) }
        let p = UIDocumentPickerViewController(forOpeningContentTypes: tipos, asCopy: true)
        p.allowsMultipleSelection = true
        p.delegate = self
        escolha = fim
        present(p, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        DispatchQueue.global(qos: .userInitiated).async {
            urls.forEach(Pasta.juntar)
            DispatchQueue.main.async { self.escolha?(); self.escolha = nil }
        }
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { escolha?(); escolha = nil }

    #if DEBUG
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard let js = ProcessInfo.processInfo.environment["LEITOR_TESTE"], !js.isEmpty else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            webView.callAsyncJavaScript(js, arguments: [:], in: nil, in: .page) { r in
                switch r {
                case .success(let v): Teste.escrever("FIM " + String(describing: v))
                case .failure(let e): Teste.escrever("FALHA " + String(describing: e))
                }
            }
        }
    }
    #endif
}

#if DEBUG
enum Teste {
    static func escrever(_ s: String) {
        let u = Pasta.documentos.appendingPathComponent("teste.txt")
        let linha = Data((s + "\n").utf8)
        if let h = try? FileHandle(forWritingTo: u) { h.seekToEndOfFile(); h.write(linha); try? h.close() } else { try? linha.write(to: u) }
    }
}
#endif
