import AVFoundation

/// Quanto grave tem a música em cada instante: 30 valores por segundo, de 0 a 255.
/// Mede-se o ficheiro inteiro de uma vez e guarda-se, para a luz acertar no ritmo sem atraso.
enum Batida {
    private static let pasta: URL = {
        let u = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("batida")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()

    static func de(_ nome: String) -> Data? {
        guard let u = Pasta.url(nome), let v = try? FileManager.default.attributesOfItem(atPath: u.path), let t = v[.size] as? Int else { return nil }
        let limpo = String(nome.unicodeScalars.filter(CharacterSet.alphanumerics.contains).map(Character.init).suffix(60))
        let guardado = pasta.appendingPathComponent("\(limpo)-\(t)")
        if let b = try? Data(contentsOf: guardado), !b.isEmpty { return b }
        guard let b = medir(u) else { return nil }
        try? b.write(to: guardado, options: .atomic)
        return b
    }

    private static func medir(_ u: URL) -> Data? {
        guard let f = try? AVAudioFile(forReading: u), f.length > 0,
              let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 65536) else { return nil }
        let sr = f.processingFormat.sampleRate, canais = min(2, Int(f.processingFormat.channelCount)), porValor = sr / 30
        // Dois filtros passa-baixo seguidos a 130 Hz: ficam o bombo e o baixo.
        let w = 2 * Double.pi * 130 / sr, alfa = sin(w) / (2 * 0.7071), a0 = 1 + alfa
        let b0 = (1 - cos(w)) / 2 / a0, b1 = (1 - cos(w)) / a0, a1 = -2 * cos(w) / a0, a2 = (1 - alfa) / a0
        var soma = [Double](repeating: 0, count: Int(Double(f.length) / porValor) + 1)
        var p1 = 0.0, p2 = 0.0, q1 = 0.0, q2 = 0.0, pos = 0
        while f.framePosition < f.length {
            guard (try? f.read(into: b)) != nil, b.frameLength > 0, let d = b.floatChannelData else { break }
            let n = Int(b.frameLength)
            for i in 0..<n {
                var x = Double(d[0][i])
                if canais > 1 { x = (x + Double(d[1][i])) / 2 }
                let y = b0 * x + p1
                p1 = b1 * x - a1 * y + p2
                p2 = b0 * x - a2 * y
                let z = b0 * y + q1
                q1 = b1 * y - a1 * z + q2
                q2 = b0 * y - a2 * z
                soma[min(soma.count - 1, Int(Double(pos + i) / porValor))] += z * z
            }
            pos += n
        }
        let e = soma.map { ($0 / porValor).squareRoot() }
        let alto = e.sorted()[min(e.count - 1, Int(Double(e.count) * 0.97))]
        guard alto > 0.0005 else { return Data(count: e.count) }
        return Data(e.map { UInt8(255 * min(1, $0 / alto)) })
    }
}
