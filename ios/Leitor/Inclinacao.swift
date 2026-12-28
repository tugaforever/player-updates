import CoreMotion
import UIKit

/// Inclinação do iPhone em relação à posição em que está a ser segurado, de -1 a 1.
/// O ponto neutro adapta-se devagar, por isso funciona de pé, deitado ou na mesa.
final class Inclinacao {
    private let m = CMMotionManager()
    private var neutro: (Double, Double)?
    private var antes = (0.0, 0.0)
    var mudou: ((Double, Double) -> Void)?
    var ha: Bool { m.isDeviceMotionAvailable }

    func ligar(_ sim: Bool) {
        guard ha, sim != m.isDeviceMotionActive else { return }
        guard sim else { return m.stopDeviceMotionUpdates() }
        neutro = nil
        m.deviceMotionUpdateInterval = 1 / 30
        m.startDeviceMotionUpdates(to: .main) { [weak self] d, _ in
            guard let self, let g = d?.gravity else { return }
            self.medir(g)
        }
    }

    private func medir(_ g: CMAcceleration) {
        let cena = UIApplication.shared.connectedScenes.first as? UIWindowScene
        let (lado, cima): (Double, Double) = switch cena?.interfaceOrientation ?? .portrait {
        case .landscapeRight: (-g.y, g.x)
        case .landscapeLeft: (g.y, -g.x)
        case .portraitUpsideDown: (-g.x, -g.y)
        default: (g.x, g.y)
        }
        let x = asin(max(-1, min(1, lado))), y = atan2(cima, -g.z)
        guard let n = neutro, abs(y - n.1) < 1.2, abs(x - n.0) < 1.2 else { neutro = (x, y); return }
        neutro = (n.0 + (x - n.0) * 0.012, n.1 + (y - n.1) * 0.012)
        let meio = 0.26 // cerca de 15 graus
        let r = (max(-1, min(1, (x - n.0) / meio)), max(-1, min(1, (y - n.1) / meio)))
        guard abs(r.0 - antes.0) + abs(r.1 - antes.1) > 0.004 else { return }
        antes = r
        mudou?(r.0, r.1)
    }
}
