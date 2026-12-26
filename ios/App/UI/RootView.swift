import SwiftUI

struct RootView: View {
    @Bindable var model: AppModel
    @State var showRegions = false

    var body: some View {
        GeometryReader { screen in
            ZStack {
                MapView(regions: model.mapFiles, routes: model.drawn, camera: model.camera,
                        following: model.guide != nil, showsUser: model.location.allowed && !model.mapFiles.isEmpty,
                        inset: model.panelHeight)
                    .ignoresSafeArea()
                if let guide = model.guide {
                    GuideView(guide: guide, panelHeight: $model.panelHeight) { model.stopGuide() }
                } else {
                    HomeView(model: model, height: screen.size.height) { showRegions = true }
                }
            }
        }
        .sheet(isPresented: $showRegions) { RegionsView(store: model.regions) }
        .task {
            model.location.start()
            model.home()
        }
        // The first fix.
        .onChange(of: model.location.last != nil) { model.home() }
    }
}
