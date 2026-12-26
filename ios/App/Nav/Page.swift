// The pages over the map, `Page` of ui/AppModel.kt. `home` is the map itself.
import Foundation

enum Page: Hashable {
    case home
    /// `start` = the start point is searched, else the destination; `spot` = that saved place is set.
    case search(start: Bool = false, spot: Spot? = nil)
    case walks
    case walkDetail(id: Int)
    case regions
    case settings
    case sources
    /// One source with its licence text, by name.
    case source(String)
    /// Report a problem; `route` = profile and kind of the route it is about.
    case report(route: String? = nil)
    /// `id` from the region, or only a hit without details.
    case place(id: String = "", hit: Hit? = nil)
    case drive
    case keys
    /// One service of the keys page.
    case keyService(Service)
    case wish
    case egg
    case space
}
