import UIKit

/// Vibrações leves do sistema. Param sozinhas se o utilizador as desligar no iPhone.
enum Toques {
    static var ligados: Bool {
        get { UserDefaults.standard.object(forKey: "toques") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "toques") }
    }
    private static let selecao = UISelectionFeedbackGenerator()
    private static let aviso = UINotificationFeedbackGenerator()

    static func da(_ tipo: String) {
        guard ligados else { return }
        switch tipo {
        case "selecao": selecao.selectionChanged()
        case "sucesso": aviso.notificationOccurred(.success)
        case "aviso": aviso.notificationOccurred(.warning)
        case "medio": UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case "macio": UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.8)
        default: UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }
}
