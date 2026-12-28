import SwiftUI

final class EstadoBarra: ObservableObject {
    @Published var titulo = "Not playing"
    @Published var artista = "Choose a song"
    @Published var capa: UIImage?
    @Published var toca = false
    @Published var parte = "home"
    @Published var progresso = 0.0
    @Published var visivel = false
}

/// Leitor pequeno em vidro líquido do sistema. Deforma e reflete o que passa por baixo.
@available(iOS 26.0, *)
struct Barra: View {
    @ObservedObject var e: EstadoBarra
    let faz: (String) -> Void
    @State private var dx: CGFloat = 0
    @State private var dy: CGFloat = 0
    @State private var eixo = 0
    @State private var passou = false
    @State private var espera = 0
    private let largo: CGFloat = 64, alto: CGFloat = 44

    var body: some View {
        leitor
        // O vidro acompanha o dedo: um pouco para o lado, e estica ao puxar para cima.
        .scaleEffect(x: 1 + min(0.035, max(0, -dy) / 1600), y: 1 + min(0.10, max(0, -dy) / 520), anchor: .bottom)
        .offset(x: eixo == 1 ? dx * 0.09 : 0, y: dy)
        .highPriorityGesture(arrasto)
        .padding(.horizontal, 21)
        .opacity(e.visivel ? 1 : 0)
        .offset(y: e.visivel ? 0 : 26)
        .allowsHitTesting(e.visivel)
        .animation(.spring(duration: 0.4, bounce: 0.15), value: e.visivel)
        .onChange(of: e.titulo) { if espera != 0 { entrar() } }
        .onChange(of: e.visivel) { if !e.visivel, espera == 0 { dx = 0; dy = 0; eixo = 0 } }
        .dynamicTypeSize(...DynamicTypeSize.large)
    }

    /// Para o lado muda de música; para cima abre o ecrã de reprodução.
    private var arrasto: some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .global)
            .onChanged { v in
                guard espera == 0 else { return }
                let w = v.translation.width, h = v.translation.height
                if eixo == 0 { eixo = abs(w) > abs(h) ? 1 : 2; passou = false }
                if eixo == 1 { dx = w } else { dy = h < 0 ? h * 0.5 : h * 0.12 }
                let p = eixo == 1 ? abs(w) > largo : h < -alto
                if p != passou {
                    passou = p
                    Toques.da(p ? "medio" : "leve")
                }
            }
            .onEnded { v in
                guard espera == 0 else { return }
                let w = v.translation.width, h = v.translation.height, lado = eixo == 1
                if lado, abs(w) > largo || (abs(v.velocity.width) > 700 && abs(w) > 20) {
                    espera = w < 0 ? 1 : -1
                    if !passou { Toques.da("medio") }
                    withAnimation(.easeIn(duration: 0.14)) { dx = w < 0 ? -260 : 260 }
                    faz(w < 0 ? "next" : "ant")
                    // Se o título não mudar (só há uma música, por exemplo), volta na mesma.
                    let n = espera
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { if espera == n { entrar() } }
                    return
                }
                if !lado, h < -alto || (v.velocity.height < -700 && h < -16) { faz("fs") }
                withAnimation(.spring(duration: 0.45, bounce: 0.35)) { dx = 0; dy = 0 } completion: { eixo = 0 }
            }
    }

    private func entrar() {
        dx = CGFloat(espera) * 200
        espera = 0
        withAnimation(.spring(duration: 0.5, bounce: 0.25)) { dx = 0 } completion: { eixo = 0 }
    }

    private var leitor: some View {
        HStack(spacing: 2) {
            Button { faz("fs") } label: {
                HStack(spacing: 11) {
                    Group {
                        if let i = e.capa { Image(uiImage: i).resizable().scaledToFill() } else { Color.secondary.opacity(0.25) }
                    }
                    .frame(width: 46, height: 46)
                    .clipShape(.rect(cornerRadius: 11))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(e.titulo).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                        Text(e.artista).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .offset(x: dx)
                .opacity(1.0 - Double(min(CGFloat(0.85), abs(dx) / CGFloat(240))))
                .contentShape(.rect)
                .clipShape(.rect(cornerRadius: 11))
            }
            .accessibilityLabel("\(e.titulo), \(e.artista). Open Now Playing")
            Button { faz("pp") } label: {
                Image(systemName: e.toca ? "pause.fill" : "play.fill").font(.system(size: 21)).frame(width: 46, height: 46).contentShape(.rect)
                    .contentTransition(.symbolEffect(.replace))
            }
            .accessibilityLabel(e.toca ? "Pause" : "Play")
            Button { faz("next") } label: {
                Image(systemName: "forward.end.fill").font(.system(size: 17)).frame(width: 42, height: 46).contentShape(.rect)
            }
            .accessibilityLabel("Next")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
        .frame(height: 62)
        .overlay(alignment: .bottomLeading) {
            GeometryReader { g in
                Capsule().fill(.primary.opacity(0.55)).frame(width: max(0, (g.size.width - 40) * e.progresso), height: 2).offset(x: 20, y: g.size.height - 3)
            }
            .allowsHitTesting(false)
        }
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 24))
    }
}

/// A barra de separadores do próprio iOS. É a única forma pública de ter a gota de vidro: ao manter o dedo,
/// ela solta-se, desliza com o dedo por cima dos separadores e abre aquele onde se larga.
@available(iOS 26.0, *)
final class Separadores: UITabBar, UITabBarDelegate {
    private static let partes = [("home", "Home", "house"), ("lib", "Library", "square.stack"), ("pls", "Playlists", "music.note.list"), ("search", "Search", "magnifyingglass")]
    var faz: ((String) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        items = Self.partes.enumerated().map { n, p in
            let i = UITabBarItem(title: p.1, image: UIImage(systemName: p.2), tag: n)
            i.selectedImage = UIImage(systemName: p.2 + ".fill")
            return i
        }
        selectedItem = items?.first
        tintColor = .label
        delegate = self
    }

    required init?(coder: NSCoder) { nil }

    func mostrar(_ parte: String) {
        guard let n = Self.partes.firstIndex(where: { $0.0 == parte }), selectedItem?.tag != n else { return }
        selectedItem = items?[n]
        ultimo = n
    }

    private var ultimo = 0

    func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
        if item.tag != ultimo { Toques.da("selecao") }
        ultimo = item.tag
        faz?("go:" + Self.partes[item.tag].0)
    }
}
