// A wish in words about a planned way, the twin of data/WayWish.kt.
import Foundation

/// The wish of data/Ai.kt; the service that fills it comes with the AI features.
struct Wish: Equatable, Sendable {
    var profile: Profile? = nil
    var minutes: Int? = nil
    var destination: String? = nil
    var likes: Set<Like> = []
    /// Numbers of the places sent along, from 1.
    var via: [Int] = []
}

/// Carries no answer text on purpose: error messages can mirror the key.
enum AiError: String, Error {
    case address, net, busy, key, limit, model, refused, cut, answer
    var textKey: String { "ai_err_\(rawValue)" }
}

/// Where a point lies beside a way: `share` of the way's length from its start, `offM` to the side.
struct Along: Equatable {
    let share: Double
    let offM: Double
}

func along(_ line: [LatLon], _ p: LatLon) -> Along {
    guard let near = nearest(line, p) else { return Along(share: 0, offM: 0) }
    let length = running(line).last ?? 0
    return Along(share: length > 0 ? near.m / length : 0, offM: near.off)
}

/// The stops in the order one passes them, without those that would make the straight hops from start
/// over the stops to the destination more than twice as long as the direct line.
func fitVia(_ line: [LatLon], _ stops: [Hit]) -> [Hit] {
    guard let from = line.first, let to = line.last else { return [] }
    var kept = stops.map { (stop: $0, share: along(line, $0.at).share) }.sorted { $0.share < $1.share }.map(\.stop)
    func length(_ via: [Hit]) -> Double {
        let points = [from] + via.map(\.at) + [to]
        return zip(points, points.dropFirst()).reduce(0) { $0 + meters($1.0, $1.1) }
    }
    while !kept.isEmpty, length(kept) > 2 * meters(from, to) {
        var best = 0
        var shortest = Double.greatestFiniteMagnitude
        for i in kept.indices {
            var rest = kept
            rest.remove(at: i)
            let l = length(rest)
            if l < shortest { (best, shortest) = (i, l) }
        }
        kept.remove(at: best)
    }
    return kept
}

// Simple wishes without an AI service, in the ten languages of the app. A word matches whole, with a
// trailing * as a beginning. Accents are dropped on both sides.
private let words: [(Like, String)] = [
    (.sea, "meer* meeres* kuste* strand* ufer* wasser* seeufer* fluss* bach am+see zum+see sea seaside seafront seashore ocean* coast* beach* shore* water* river* lake* " +
        "promenade* mar mare mer playa* platja platges plage* spiaggia* spiagge praia* costa litoral* littoral* orilla* agua* aigua* acqua eau rio riu fiume* riviere* maritim* lungomare " +
        "lago* lac llac zee* kust kustlijn rivier* oever* morz* morsk* plazy plaze plazami plazach wybrzez* woda wody wodzie wode rzek* jezior* deniz* sahil* kıyı* kiyi* plaj* nehir* golun gole"),
    (.green, "grun grune* grunes natur natura nature natuur naturpark wald* walder* park parks parkanlage* baume* green* forest* wood woods woodland* trees " +
        "verde verdes verdi verd bosque* parque* arboles bosc* parc parcs foret* bois verdure bosco* boschi parco parchi bos bossen groen* lasem lesie lasy lasu przez+las zielen* " +
        "przyrod* floresta* orman* yesil* doga doganin agaclik*"),
    (.historic, "altstadt* historisch* alte+stadt alten+stadt burg old+town historic* history casco+antiguo casco+viejo casc+antic nucli+antic centre+historique vieille+ville " +
        "historique* centro+storico storic* oude+stad oude+centrum binnenstad starowk* stare+miasto starym+miescie zabytk* historyczn* cidade+velha eski+sehir tarih*"),
    (.view, "aussicht* ausblick* panoram* view* scenic vista vistas mirador* vistes vue vues belvedere veduta* uitzicht* widok* miradour* manzara*"),
    (.quiet, "ruhig* ruhe leise* stille abgelegen* abseits quiet* peaceful calm calmo calma tranquil* silencios* calme* paisible* silenzios* rustig* spokoj* cich* sossegad* sakin* sessiz* huzurlu"),
    (.shade, "schatten* schattig* shade* shady shadow* sombra* ombra* ombre* ombrag* schaduw* cien cieniu cienist* golge*"),
]

/// Said with a "no", and still a wish for something.
private let unless: [(Like, String)] = [
    (.quiet, "weg+vom+verkehr fern+vom+verkehr abseits+vom+verkehr kein+verkehr keinen+verkehr wenig+verkehr ohne+verkehr keine+autos ohne+autos no+traffic less+traffic little+traffic " +
        "without+traffic away+from+traffic away+from+the+traffic no+cars without+cars away+from+cars away+from+the+cars sin+trafico sin+coches lejos+del+trafico sense+transit sense+cotxes " +
        "lluny+del+transit sans+voitures sans+voiture sans+circulation loin+de+la+circulation loin+du+trafic senza+traffico senza+auto lontano+dal+traffico geen+verkeer zonder+verkeer " +
        "weinig+verkeer weg+van+verkeer weg+van+het+verkeer geen+auto zonder+auto bez+samochodow bez+ruchu z+dala+od+ruchu sem+transito sem+carros longe+do+transito trafiksiz trafikten+uzak arabasız arabasiz"),
    (.shade, "no+sun out+of+the+sun nicht+in+der+sonne keine+sonne ohne+sonne aus+der+sonne sin+sol sense+sol sans+soleil senza+sole niet+in+de+zon uit+de+zon bez+słonca sem+sol gunessiz"),
]

/// A clause with one of these asks for nothing, wherever it stands: "am Meer will ich nicht", "denizden uzak".
private let notWords = "nicht keins keines niet nie not never pas jamais non mai nunca ni nao degil istemiyorum istemem olmasin olmadan uzak " +
    "weg+vom weg+von away lejos loin lontano longe lluny"
/// These refuse only what follows: "by the sea without stairs".
private let withoutWords = "kein keine keinen keiner keinem ohne no without avoid sin evitar sense sans eviter senza evita evitare geen zonder vermijd bez unikaj omijaj sem"
/// Splitting here keeps "not through town but by the sea".
private let butWords = "but aber sondern doch pero sino mais ma maar ale lecz tylko porem mas ama fakat"

private func plain(_ s: String) -> String {
    s.decomposedStringWithCanonicalMapping.replacingOccurrences(of: "\\p{Mn}+", with: "", options: .regularExpression).lowercased()
}

/// Matches between spaces, which stay for the neighbour.
private struct Pattern: @unchecked Sendable {
    private let regex: NSRegularExpression

    init(_ words: String) {
        let any = words.split(separator: " ").map { w in
            plain(String(w)).replacingOccurrences(of: "+", with: " ").replacingOccurrences(of: "*", with: "\\p{L}*")
        }.joined(separator: "|")
        regex = try! NSRegularExpression(pattern: "(?<= )(?:\(any))(?= )")
    }

    private func all(_ s: String) -> [Range<String.Index>] {
        regex.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { Range($0.range, in: s) }
    }

    func first(_ s: String) -> Range<String.Index>? { all(s).first }
    func removed(_ s: String) -> String { regex.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: "") }

    func split(_ s: String) -> [String] {
        var parts: [String] = []
        var from = s.startIndex
        for r in all(s) {
            parts.append(String(s[from..<r.lowerBound]))
            from = r.upperBound
        }
        parts.append(String(s[from...]))
        return parts
    }
}

private let wordPatterns = words.map { ($0.0, Pattern($0.1)) }
private let unlessPatterns = unless.map { ($0.0, Pattern($0.1)) }
private let notPattern = Pattern(notWords)
private let withoutPattern = Pattern(withoutWords)
private let butPattern = Pattern(butWords)

/// The likes named in `words`; `language` is the app's, where a word means something else in it.
func likesIn(_ words: String, _ language: String) -> Set<Like> {
    var found: Set<Like> = []
    let text = plain(words).replacingOccurrences(of: "n['’]t\\b", with: " not", options: .regularExpression)
    for sentence in text.components(separatedBy: CharacterSet(charactersIn: ",.;:!?\n")) {
        let letters = sentence.replacingOccurrences(of: "[^\\p{L}]+", with: " ", options: .regularExpression)
        let spaced = " " + letters.split(separator: " ").joined(separator: " ") + " "
        for part in butPattern.split(spaced) {
            var clause = " \(part.trimmingCharacters(in: .whitespaces)) "
            // Portuguese "no" is "in the"; Dutch "meer" is "more".
            if language == "nl" { clause = clause.replacingOccurrences(of: " meer ", with: " ") }
            for (like, p) in unlessPatterns where p.first(clause) != nil {
                found.insert(like)
                clause = p.removed(clause)
            }
            if language == "pt" { clause = clause.replacingOccurrences(of: " no ", with: " ") }
            if notPattern.first(clause) != nil { continue }
            let asked = withoutPattern.first(clause).map { String(clause[..<$0.lowerBound]) } ?? clause
            for (like, p) in wordPatterns where p.first(asked) != nil { found.insert(like) }
        }
    }
    return found
}

/// What a wish means for a planned way: the answer of the AI service if there is one, else the simple
/// words. nil = nothing understood without a service; its error is thrown if the words say nothing either.
func understandWay(_ words: String, _ language: String, _ ai: (() async throws -> Wish)?) async throws -> Wish? {
    let found = likesIn(words, language)
    let simple: Wish? = found.isEmpty ? nil : Wish(likes: found)
    guard let ai else { return simple }
    do { return try await ai() } catch {
        if let simple { return simple }
        throw error
    }
}
