// The twin of live/CameraLaw.kt.
import Foundation

enum CameraUse: Sendable { case fixedOnly, prohibited, unsubstantiated }

struct CameraLawEntry: Sendable {
    let country: String
    let use: CameraUse
    let source: String?
    let checked: String?
}

/// Without proof the warning stays off by default. Section control counts as a fixed installation.
enum CameraLaw {
    private static let checked = "2026-12-25"

    private static let entries: [CameraLawEntry] = [
        entry("DE", .prohibited, "StVO §23(1c), https://www.gesetze-im-internet.de/stvo_2013/__23.html"),
        entry("FR", .prohibited, "Code de la route R413-15, https://www.legifrance.gouv.fr/affichCodeArticle.do?idArticle=LEGIARTI000006842205"),
        entry("CH", .prohibited, "SVG Art. 98a, https://www.fedlex.admin.ch/eli/cc/1959/679_705_685/de"),
        entry("IT", .prohibited, "Codice della Strada Art. 45(9-bis, 9-ter), https://www.normattiva.it/uri-res/N2Ls?urn:nir:stato:decreto.legislativo:1992-04-30;285!vig="),
        entry("ES", .fixedOnly, "DGT, 2019-08-06, https://www-pr.dgt.es/es/reportajes/2019/08AGOSTO/0806-Avisar-legal-detectar-no.shtml"),
        entry("GB", .fixedOnly, "Ask the Police, https://www.askthe.police.uk/faq/?id=11a6b302-4475-ec11-8943-0022480702b6"),
        entry("NL", .fixedOnly, "Besluit voertuigen Art. 3, https://zoek.officielebekendmakingen.nl/stb-2009-143.html"),
        // Only New York is proven; other states are not checked.
        entry("US", .fixedOnly, "New York VTL §397-a, https://www.nysenate.gov/legislation/laws/VAT/397-A"),
    ]

    private static func entry(_ country: String, _ use: CameraUse, _ source: String) -> CameraLawEntry {
        CameraLawEntry(country: country, use: use, source: source, checked: checked)
    }

    static func forCountry(_ iso: String) -> CameraLawEntry {
        let code = iso.uppercased()
        return entries.first { $0.country == code } ?? CameraLawEntry(country: code, use: .unsubstantiated, source: nil, checked: nil)
    }

    static func enabledByDefault(_ iso: String) -> Bool { forCountry(iso).use == .fixedOnly }
}
