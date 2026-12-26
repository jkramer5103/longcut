// The map underneath, the controls of the current mode above it, and full pages on top: ui/Root.kt.
import SwiftUI

/// What the controls over the map are for.
private enum Mode { case browse, guide }

struct RootView: View {
    @Bindable var model: AppModel

    private var mode: Mode { model.guide == nil ? .browse : .guide }

    var body: some View {
        NavigationStack(path: $model.path) {
            home
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: Page.self) { page($0) }
        }
        .task {
            model.location.start()
            model.home()
        }
        // The first fix.
        .onChange(of: model.location.last != nil) { model.home() }
    }

    private var home: some View {
        GeometryReader { screen in
            ZStack {
                MapView(regions: model.mapFiles, routes: model.drawn, camera: model.camera,
                        following: model.guide != nil, showsUser: model.location.allowed && !model.mapFiles.isEmpty,
                        inset: model.panelHeight)
                    .ignoresSafeArea()
                controls(height: screen.size.height)
            }
        }
    }

    @ViewBuilder private func controls(height: CGFloat) -> some View {
        switch mode {
        case .browse:
            HomeView(model: model, height: height) { model.open(.regions) }
        case .guide:
            if let guide = model.guide {
                GuideView(guide: guide, panelHeight: $model.panelHeight) { model.stopGuide() }
            }
        }
    }

    /// The one place where a full page is added.
    @ViewBuilder private func page(_ page: Page) -> some View {
        switch page {
        case .regions: RegionsView(store: model.regions)
        default: EmptyView()  // not built yet, nothing opens them
        }
    }
}
