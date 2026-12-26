// Over the map: who the tiles belong to, and why nothing comes outside the regions. The twin of map/MapNotes.kt.
import Network
import SwiftUI

struct MapNotes: View {
    let inset: MapInset
    let state: MapState
    @State private var connected = true

    private var credit: [String] {
        var out: [String] = []
        if state.local { out.append("© OpenStreetMap, Protomaps") }
        if state.online { out.append("OpenFreeMap © OpenMapTiles Data from OpenStreetMap") }
        return out + state.imagery
    }

    var body: some View {
        ZStack {
            if !credit.isEmpty {
                Credit(words: credit.joined(separator: "\n"))
                    .padding(.leading, inset.left + 8)
                    .padding(.trailing, 8)
                    .padding(.bottom, inset.bottom + 4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }
            if (state.online || !state.imagery.isEmpty) && !connected {
                offline
            }
        }
        .task { await watch() }
    }

    private var offline: some View {
        Text(text(state.imagery.isEmpty ? "map_offline" : "map_satellite_offline"))
            .park()
            .foregroundStyle(Sign.ink.color)
            .padding(16)
            .background(Sign.sheetHigh.color, in: RoundedRectangle(cornerRadius: 12))
            .frame(maxWidth: 400)
            .padding(20)
            .padding(.leading, inset.left)
    }

    private func watch() async {
        let monitor = NWPathMonitor()
        let paths = AsyncStream<Bool> { out in
            monitor.pathUpdateHandler = { out.yield($0.status == .satisfied) }
            out.onTermination = { _ in monitor.cancel() }
            monitor.start(queue: DispatchQueue.global())
        }
        for await on in paths { connected = on }
    }
}


/// The attribution the licences ask for: in words for a few seconds, then a small © that brings them back.
private struct Credit: View {
    let words: String
    @State private var taps = 0
    @State private var open = true

    var body: some View {
        Group {
            if open {
                face(words)
            } else {
                // Folded, the touch target is larger than what is seen.
                Button { taps += 1 } label: {
                    face("©").frame(minWidth: 48, minHeight: 48, alignment: .bottomLeading).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(words)
            }
        }
        // Other sources, such as aerial images switched on, are named in words again.
        .task(id: "\(taps) \(words)") {
            open = true
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            open = false
        }
    }

    private func face(_ s: String) -> some View {
        Text(s)
            .font(.caption2)
            .foregroundStyle(Sign.ink.color.opacity(0.75))
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .background(Sign.sheet.color.opacity(0.6), in: RoundedRectangle(cornerRadius: 4))
    }
}
