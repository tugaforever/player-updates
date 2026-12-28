import AppIntents
import SwiftUI
import UIKit
import WidgetKit

struct Momento: TimelineEntry {
    let date = Date()
    var agora: Agora
    var imagem: UIImage? { agora.capa.flatMap(UIImage.init(data:)) }
}

struct Fonte: TimelineProvider {
    private static let ficheiro = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("agora.json")

    private static func guardada() -> Agora {
        (try? Data(contentsOf: ficheiro)).flatMap { try? JSONDecoder().decode(Agora.self, from: $0) } ?? Agora()
    }

    /// Pergunta à app. Se ela não responde é porque está parada: fica a última música, em pausa.
    private static func ler() async -> Agora {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 3
        c.connectionProxyDictionary = [:]
        if let (d, _) = try? await URLSession(configuration: c).data(from: URL(string: "http://127.0.0.1:\(Agora.porta)/")!), let a = try? JSONDecoder().decode(Agora.self, from: d) {
            try? d.write(to: ficheiro, options: .atomic)
            return a
        }
        var a = guardada()
        a.toca = false
        return a
    }

    func placeholder(in context: Context) -> Momento { Momento(agora: Agora(titulo: "Player", artista: "Your music")) }

    func getSnapshot(in context: Context, completion: @escaping (Momento) -> Void) {
        Task {
            var a = await Self.ler()
            if a.titulo.isEmpty { a = Agora(titulo: "Player", artista: "Your music") }
            completion(Momento(agora: a))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Momento>) -> Void) {
        Task {
            let a = await Self.ler()
            // A app avisa a cada mudança; isto só apanha o caso de o iOS a ter fechado.
            completion(Timeline(entries: [Momento(agora: a)], policy: .after(Date().addingTimeInterval(a.toca ? 900 : 21600))))
        }
    }
}

extension Image {
    /// No iOS 18 ou mais recente, a capa mantém as cores mesmo com os ícones em tom único.
    @ViewBuilder func comCor() -> some View {
        if #available(iOS 18.0, *) { widgetAccentedRenderingMode(.fullColor) } else { self }
    }
}

struct Capa: View {
    let imagem: UIImage?
    var body: some View {
        if let i = imagem {
            Image(uiImage: i).resizable().comCor().aspectRatio(contentMode: .fill)
        } else {
            ZStack {
                LinearGradient(colors: [Color(red: 0.23, green: 0.25, blue: 0.33), Color(red: 0.09, green: 0.10, blue: 0.14)], startPoint: .top, endPoint: .bottom)
                Image(systemName: "music.note").font(.system(size: 34, weight: .semibold)).foregroundStyle(.white.opacity(0.35))
            }
        }
    }
}

struct Botao<I: AppIntent>: View {
    let nome: String, icone: String, acao: I
    var lado: CGFloat = 40
    var forte = false
    var body: some View {
        Button(intent: acao) {
            Image(systemName: icone).font(.system(size: lado * 0.42, weight: .semibold)).frame(width: lado, height: lado)
                .background(Circle().fill(.white.opacity(forte ? 0.95 : 0.22)))
                .foregroundStyle(forte ? Color.black.opacity(0.85) : .white)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(nome)
    }
}

struct Vista: View {
    let m: Momento
    @Environment(\.widgetFamily) private var familia
    @Environment(\.showsWidgetContainerBackground) private var comFundo
    private var titulo: String { m.agora.titulo.isEmpty ? "Player" : m.agora.titulo }
    private var artista: String { m.agora.titulo.isEmpty ? "Press play to start" : m.agora.artista }
    private var play: String { m.agora.toca ? "pause.fill" : "play.fill" }
    private var nomePlay: String { m.agora.toca ? "Pause" : "Play" }

    var body: some View {
        switch familia {
        case .accessoryCircular:
            Button(intent: TocarOuPausar()) {
                ZStack { AccessoryWidgetBackground(); Image(systemName: play).font(.system(size: 22, weight: .semibold)) }
            }
            .buttonStyle(.plain).accessibilityLabel(nomePlay)
            .containerBackground(.clear, for: .widget)
        case .accessoryRectangular:
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(titulo).font(.headline).lineLimit(2).widgetAccentable()
                    Text(artista).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                Button(intent: TocarOuPausar()) { Image(systemName: play).font(.system(size: 20, weight: .semibold)).frame(width: 34, height: 34) }.buttonStyle(.plain).accessibilityLabel(nomePlay)
            }
            .containerBackground(.clear, for: .widget)
        case .systemMedium: media
        default: pequena
        }
    }

    private var texto: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(titulo).font(.system(size: 16, weight: .bold)).lineLimit(2).minimumScaleFactor(0.85)
            Text(artista).font(.system(size: 13, weight: .medium)).opacity(0.78).lineLimit(1)
        }
        .foregroundStyle(.white)
        .contentTransition(.opacity)
    }

    private var pequena: some View {
        VStack(alignment: .leading, spacing: 9) {
            // No CarPlay e em StandBy o iOS tira o fundo: a capa passa para dentro.
            if !comFundo { Color.clear.frame(width: 46, height: 46).overlay(Capa(imagem: m.imagem)).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous)) }
            Spacer(minLength: 0)
            texto
            HStack(spacing: 8) {
                Botao(nome: nomePlay, icone: play, acao: TocarOuPausar(), lado: 38, forte: true)
                Botao(nome: "Next song", icone: "forward.fill", acao: MusicaSeguinte(), lado: 38)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .containerBackground(for: .widget) {
            Capa(imagem: m.imagem).overlay(LinearGradient(stops: [.init(color: .black.opacity(0.05), location: 0.2), .init(color: .black.opacity(0.5), location: 0.55), .init(color: .black.opacity(0.8), location: 1)], startPoint: .top, endPoint: .bottom))
        }
    }

    private var media: some View {
        HStack(spacing: 14) {
            Color.clear.aspectRatio(1, contentMode: .fit).overlay(Capa(imagem: m.imagem)).clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            VStack(alignment: .leading, spacing: 0) {
                texto
                Spacer(minLength: 6)
                HStack(spacing: 7) {
                    Botao(nome: "Previous song", icone: "backward.fill", acao: MusicaAnterior(), lado: 36)
                    Botao(nome: nomePlay, icone: play, acao: TocarOuPausar(), lado: 42, forte: true)
                    Botao(nome: "Next song", icone: "forward.fill", acao: MusicaSeguinte(), lado: 36)
                    Spacer(minLength: 0)
                    Botao(nome: "Shuffle favourites", icone: "heart.fill", acao: TocarFavoritas(), lado: 36)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .containerBackground(for: .widget) {
            Color.black.overlay(Capa(imagem: m.imagem).blur(radius: 34, opaque: true).scaleEffect(1.3)).overlay(Color.black.opacity(0.42)).clipped()
        }
    }
}

struct WidgetAgora: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Agora.widget, provider: Fonte()) { Vista(m: $0) }
            .configurationDisplayName("Now Playing")
            .description("The song that's playing, with play and next.")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular])
    }
}

@main
struct Widgets: WidgetBundle {
    var body: some Widget { WidgetAgora() }
}
