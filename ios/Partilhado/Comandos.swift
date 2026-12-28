import AppIntents
import Foundation

/// Ações que a Siri, os Atalhos e o widget partilham. O iOS corre-as sempre dentro da app,
/// mesmo quando o botão está no widget; ali só precisam de existir.

struct TocarFavoritas: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Play Favourites"
    static var description = IntentDescription("Shuffles the songs you marked with a heart.")

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !WIDGET
        let l = Biblioteca.favoritas()
        guard !l.isEmpty else { throw SemMusica(texto: "You have no favourites yet. Open Player and tap the heart on a song.") }
        try Motor.comum.tocarDeFora(l.shuffled(), i: 0, baralhada: true)
        #endif
        return .result()
    }
}

struct TocarOuPausar: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Play or Pause"
    static var description = IntentDescription("Pauses the music, or carries on where you left off.")

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !WIDGET
        try Motor.comum.alternarDeFora()
        #endif
        return .result()
    }
}

struct MusicaSeguinte: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Next Song"
    static var description = IntentDescription("Skips to the next song.")

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !WIDGET
        try Motor.comum.saltarDeFora(1)
        #endif
        return .result()
    }
}

struct MusicaAnterior: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Previous Song"
    static var description = IntentDescription("Goes back to the start of the song, or to the one before.")

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !WIDGET
        try Motor.comum.saltarDeFora(-1)
        #endif
        return .result()
    }
}

/// O que o widget mostra. A app entrega-o por dentro do próprio iPhone (127.0.0.1): com uma conta Apple grátis
/// não é certo que a app e o widget possam partilhar uma pasta.
struct Agora: Codable, Equatable {
    static let porta: UInt16 = 47616
    static let widget = "agora"
    var titulo = ""
    var artista = ""
    var toca = false
    var capa: Data?
}
