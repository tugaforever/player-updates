import SwiftUI

@main
struct LeitorApp: App {
    @ObservedObject private var tela = Tela.uma

    var body: some Scene {
        WindowGroup {
            Ecra().statusBarHidden(tela.cheia).persistentSystemOverlays(tela.cheia ? .hidden : .automatic).ignoresSafeArea().background(Color(red: 0.07, green: 0.07, blue: 0.09).ignoresSafeArea())
        }
    }
}

/// Com o iPhone deitado a tocar: sem barra de estado e sem o ecrã se apagar.
final class Tela: ObservableObject {
    static let uma = Tela()
    @Published var cheia = false { didSet { UIApplication.shared.isIdleTimerDisabled = cheia } }
}

struct Ecra: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Janela { Janela() }
    func updateUIViewController(_ controller: Janela, context: Context) {}
}
