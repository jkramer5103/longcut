// The map underneath, the controls of the current mode above it, and full pages on top: ui/Root.kt.
import SwiftUI

/// What the controls over the map are for.
private enum Mode { case browse, plan, guide }

struct RootView: View {
    @Bindable var model: AppModel
    @Environment(\.openURL) var openURL

    private var mode: Mode { model.guide != nil ? .guide : model.plan != nil ? .plan : .browse }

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
        .alert(text("guide_needs_location"), isPresented: asking) {
            Button(text("home_app_settings")) {
                model.locationAsk = .none
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            Button(text("cancel"), role: .cancel) { model.locationAsk = .none }
        }
    }

    private var asking: Binding<Bool> {
        Binding(get: { model.locationAsk == .denied }, set: { if !$0 { model.locationAsk = .none } })
    }

    private var home: some View {
        GeometryReader { screen in
            ZStack {
                MapView(regions: model.mapFiles, routes: model.mapRoutes, marks: model.mapMarks,
                        reveal: model.plan?.status == .ready, camera: model.camera,
                        following: model.guide != nil, showsUser: model.location.allowed && !model.mapFiles.isEmpty,
                        inset: model.mapInset)
                    .ignoresSafeArea()
                controls(height: screen.size.height)
            }
        }
    }

    @ViewBuilder private func controls(height: CGFloat) -> some View {
        switch mode {
        case .browse:
            HomeView(model: model, height: height)
        case .plan:
            if let plan = model.plan { PlanView(model: model, plan: plan) }
        case .guide:
            if let guide = model.guide {
                GuideView(guide: guide, panelHeight: $model.mapInset.bottom) { model.stopGuide() }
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
