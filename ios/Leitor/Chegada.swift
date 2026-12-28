import Foundation

/// Músicas que chegam do PC, aos pedaços. Só aparecem na pasta quando estão completas e nunca substituem nada.
enum Chegada {
    private static let fila = DispatchQueue(label: "chegada")
    private static let audio: Set<String> = ["mp3", "m4a", "aac", "flac", "wav", "aif", "aiff", "alac", "mp4", "mov", "m4v"]
    private static let meia: URL = {
        let fm = FileManager.default
        var u = Pasta.dados.deletingLastPathComponent().appendingPathComponent("chegam")
        try? fm.createDirectory(at: u, withIntermediateDirectories: true)
        var v = URLResourceValues(); v.isExcludedFromBackup = true
        try? u.setResourceValues(v)
        // O que ficou a meio há mais de duas semanas já não vai continuar.
        for f in (try? fm.contentsOfDirectory(at: u, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] {
            if let d = try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, d < Date().addingTimeInterval(-14 * 86400) { try? fm.removeItem(at: f) }
        }
        return u
    }()

    static func livre() -> Double {
        Double((try? Pasta.documentos.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage) ?? -1)
    }

    private static func nome(_ n: String) -> String? {
        let limpo = String((n.components(separatedBy: CharacterSet(charactersIn: "/\\")).last ?? "").unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) && $0 != ":" })
        let u = URL(fileURLWithPath: "/" + limpo), e = u.pathExtension.lowercased()
        var b = u.deletingPathExtension().lastPathComponent
        while b.hasPrefix(".") || b.hasPrefix(" ") { b.removeFirst() }
        guard audio.contains(e), !b.isEmpty, b != "/" else { return nil }
        return String(b.prefix(120)) + "." + e
    }

    private static func tamanho(_ u: URL) -> Int { ((try? FileManager.default.attributesOfItem(atPath: u.path)[.size]) as? Int) ?? -1 }
    private static func parte(_ n: String, _ tam: Int) -> URL { meia.appendingPathComponent("\(n).\(tam).parte") }

    /// Quanto já cá está: permite continuar de onde parou.
    static func ha(_ n: String, _ tam: Int, _ f: @escaping ([String: Any]) -> Void) {
        fila.async {
            guard let n = nome(n), tam > 0 else { return f(["nao": true]) }
            if tamanho(Pasta.documentos.appendingPathComponent(n)) == tam { return f(["feito": true, "p": n]) }
            let x = tamanho(parte(n, tam))
            if x >= tam { try? FileManager.default.removeItem(at: parte(n, tam)); return f(["o": 0]) }
            f(["o": max(0, x)])
        }
    }

    static func junta(_ n: String, _ tam: Int, _ o: Int, _ b64: String, _ f: @escaping ([String: Any]) -> Void) {
        fila.async {
            guard let n = nome(n), tam > 0, let b = Data(base64Encoded: b64), !b.isEmpty else { return f(["mal": true]) }
            let fm = FileManager.default, m = parte(n, tam), ha = max(0, tamanho(m))
            guard o == ha, ha + b.count <= tam else { return f(["mal": true]) }
            do {
                if ha == 0 { try? fm.removeItem(at: m); fm.createFile(atPath: m.path, contents: nil) }
                let h = try FileHandle(forWritingTo: m)
                try h.seekToEnd()
                try h.write(contentsOf: b)
                try h.close()
                if ha + b.count < tam { return f(["o": ha + b.count]) }
                guard tamanho(m) == tam else { try? fm.removeItem(at: m); return f(["mal": true]) }
                let e = (n as NSString).pathExtension, base = (n as NSString).deletingPathExtension
                var fica = n, i = 2
                while fm.fileExists(atPath: Pasta.documentos.appendingPathComponent(fica).path) { fica = "\(base) (\(i)).\(e)"; i += 1 }
                try fm.moveItem(at: m, to: Pasta.documentos.appendingPathComponent(fica))
                f(["feito": true, "p": fica])
            } catch { f(["erro": (error as NSError).code == NSFileWriteOutOfSpaceError ? "cheio" : "disco"]) }
        }
    }
}
