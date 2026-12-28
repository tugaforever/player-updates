import AppIntents
import Foundation

/// O que a Siri e a app Atalhos precisam de saber da biblioteca, mesmo com a app fechada.
/// A página escreve isto sempre que as músicas, as favoritas ou as playlists mudam.
enum Biblioteca {
    struct Lista { let id: String, nome: String, musicas: [String] }

    private static let ficheiro = Pasta.dados.deletingLastPathComponent().appendingPathComponent("atalhos.json")

    static func guardar(_ d: [String: Any]) {
        guard JSONSerialization.isValidJSONObject(d), let b = try? JSONSerialization.data(withJSONObject: d) else { return }
        try? b.write(to: ficheiro, options: .atomic)
        LeitorAtalhos.updateAppShortcutParameters()
    }

    private static func ler() -> [String: Any] {
        guard let b = try? Data(contentsOf: ficheiro) else { return [:] }
        return (try? JSONSerialization.jsonObject(with: b)) as? [String: Any] ?? [:]
    }

    /// Só as que ainda têm ficheiro.
    static func todas() -> [Item] {
        (ler()["todas"] as? [[String: Any]] ?? []).compactMap(Item.init)
    }

    static func favoritas() -> [Item] {
        let f = Set(ler()["favoritas"] as? [String] ?? [])
        return todas().filter { f.contains($0.id) }
    }

    static func listas() -> [Lista] {
        (ler()["listas"] as? [[String: Any]] ?? []).compactMap { l in
            guard let id = l["id"] as? String, let n = l["nome"] as? String else { return nil }
            return Lista(id: id, nome: n, musicas: l["musicas"] as? [String] ?? [])
        }
    }

    static func daLista(_ id: String) -> [Item] {
        guard let l = listas().first(where: { $0.id == id }) else { return [] }
        let m = Dictionary(todas().map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return l.musicas.compactMap { m[$0] }
    }

    static func simples(_ s: String) -> String {
        String(s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased().unicodeScalars.filter(CharacterSet.alphanumerics.contains))
    }
}

struct SemMusica: Error, CustomLocalizedStringResourceConvertible {
    let texto: LocalizedStringResource
    init(texto: LocalizedStringResource) {
        self.texto = texto
        #if DEBUG
        Teste.escrever("SIRI falhou: \(String(localized: texto))")
        #endif
    }
    var localizedStringResource: LocalizedStringResource { texto }
}

// MARK: O que se pode pedir pelo nome

struct Cancao: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Song"
    static var defaultQuery = ProcuraCancoes()
    let id: String
    let titulo: String
    let artista: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(titulo)", subtitle: "\(artista)") }
    init(_ i: Item) { id = i.id; titulo = i.titulo; artista = i.artista }
}

struct ProcuraCancoes: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [Cancao] {
        let s = Set(identifiers)
        return Biblioteca.todas().filter { s.contains($0.id) }.map(Cancao.init)
    }

    func entities(matching string: String) async throws -> [Cancao] {
        let p = Biblioteca.simples(string)
        let l = Biblioteca.todas().map { ($0, Biblioteca.simples($0.titulo)) }.filter { !p.isEmpty && $0.1.contains(p) }
        return l.sorted { ($0.1 == p ? 0 : 1, $0.1.count) < ($1.1 == p ? 0 : 1, $1.1.count) }.map { Cancao($0.0) }
    }

    func suggestedEntities() async throws -> [Cancao] { Biblioteca.todas().map(Cancao.init) }
}

struct ListaDeMusicas: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Playlist"
    static var defaultQuery = ProcuraListas()
    let id: String
    let nome: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(nome)") }
    init(_ l: Biblioteca.Lista) { id = l.id; nome = l.nome }
}

struct ProcuraListas: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [ListaDeMusicas] {
        Biblioteca.listas().filter { identifiers.contains($0.id) }.map(ListaDeMusicas.init)
    }

    func entities(matching string: String) async throws -> [ListaDeMusicas] {
        let p = Biblioteca.simples(string)
        return Biblioteca.listas().filter { !p.isEmpty && Biblioteca.simples($0.nome).contains(p) }.map(ListaDeMusicas.init)
    }

    func suggestedEntities() async throws -> [ListaDeMusicas] { Biblioteca.listas().map(ListaDeMusicas.init) }
}

// MARK: Ações. Correm sem abrir a app.

struct BaralharTudo: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Shuffle All Songs"
    static var description = IntentDescription("Plays your whole library in random order.")

    @MainActor
    func perform() async throws -> some IntentResult {
        let l = Biblioteca.todas()
        guard !l.isEmpty else { throw SemMusica(texto: "There are no songs yet. Open Player and add some.") }
        try Motor.comum.tocarDeFora(l.shuffled(), i: 0, baralhada: true)
        return .result()
    }
}

struct TocarCancao: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Play Song"
    static var description = IntentDescription("Plays one song, then carries on with the rest of your library.")

    @Parameter(title: "Song", requestValueDialog: "Which song?")
    var cancao: Cancao

    static var parameterSummary: some ParameterSummary { Summary("Play \(\.$cancao)") }

    @MainActor
    func perform() async throws -> some IntentResult {
        let l = Biblioteca.todas()
        guard let i = l.firstIndex(where: { $0.id == cancao.id }) else { throw SemMusica(texto: "That song is no longer in your library.") }
        try Motor.comum.tocarDeFora([l[i]] + (l[..<i] + l[(i + 1)...]).shuffled(), i: 0, baralhada: true)
        return .result()
    }
}

struct TocarLista: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Play Playlist"
    static var description = IntentDescription("Plays one of your playlists in order.")

    @Parameter(title: "Playlist", requestValueDialog: "Which playlist?")
    var lista: ListaDeMusicas

    static var parameterSummary: some ParameterSummary { Summary("Play \(\.$lista)") }

    @MainActor
    func perform() async throws -> some IntentResult {
        let l = Biblioteca.daLista(lista.id)
        guard !l.isEmpty else { throw SemMusica(texto: "That playlist is empty.") }
        try Motor.comum.tocarDeFora(l, i: 0, baralhada: false)
        return .result()
    }
}

struct LeitorAtalhos: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TocarFavoritas(), phrases: [
            "Play my favourites in \(.applicationName)", "Play my favorites in \(.applicationName)",
            "Play my favourites on \(.applicationName)", "Play my favorites on \(.applicationName)", "\(.applicationName) favourites",
        ], shortTitle: "Play Favourites", systemImageName: "heart.fill")
        AppShortcut(intent: BaralharTudo(), phrases: [
            "Shuffle \(.applicationName)", "Shuffle my songs in \(.applicationName)", "Play my music in \(.applicationName)",
        ], shortTitle: "Shuffle All", systemImageName: "shuffle")
        AppShortcut(intent: TocarOuPausar(), phrases: [
            "Play or pause \(.applicationName)", "Resume \(.applicationName)", "Pause \(.applicationName)",
        ], shortTitle: "Play or Pause", systemImageName: "playpause.fill")
        AppShortcut(intent: TocarCancao(), phrases: [
            "Play \(\.$cancao) in \(.applicationName)", "Play \(\.$cancao) on \(.applicationName)", "Play a song in \(.applicationName)",
        ], shortTitle: "Play Song", systemImageName: "music.note")
        AppShortcut(intent: TocarLista(), phrases: [
            "Play playlist \(\.$lista) in \(.applicationName)", "Play my \(\.$lista) playlist in \(.applicationName)", "Play a playlist in \(.applicationName)",
        ], shortTitle: "Play Playlist", systemImageName: "music.note.list")
    }
}
