// A wish in words, the twin of ui/welcome/Wish.kt, with the waiting line and the description of a way.
import SwiftUI

struct WishPage: View {
    let model: AppModel
    @State private var words = ""
    @State private var state = WishState.idle
    @State private var job: Task<Void, Never>? = nil

    private var service: Service? {
        guard let account = model.modelAccount else { return nil }
        return Service.allCases.first { $0.holds(account) }
    }

    var body: some View {
        ListPage(title: text("ai_wish_title")) {
            VStack(alignment: .leading, spacing: 14) {
                if let service {
                    asking(service)
                } else {
                    Text(text("ai_wish_no_key")).park()
                    PlainButton(action: { model.open(.keys) }) { Text(text("ai_setup")).frame(maxWidth: .infinity) }
                }
            }
            .padding(.horizontal, 4)
        }
        .onDisappear {
            job?.cancel()
            if state == .busy { state = .idle }
        }
        .onChange(of: words) {
            if words.count > 500 { words = String(words.prefix(500)) }
            cancel()
        }
    }

    private func cancel(_ next: WishState = .idle) {
        job?.cancel()
        state = next
    }

    @ViewBuilder private func asking(_ service: Service) -> some View {
        Text(text("ai_wish_label")).park(.headline, 700)
        HStack(alignment: .top, spacing: 4) {
            TextField(text("ai_wish_example"), text: $words, axis: .vertical)
                .lineLimit(3...8)
                .park()
                .padding(14)
                .background(Sign.sheet.color, in: RoundedRectangle(cornerRadius: 12))
                .accessibilityLabel(text("ai_wish_label"))
                .accessibilityIdentifier("wish.words")
            SpeechButton { words = String($0.prefix(500)) }
        }
        Text(text("ai_wish_sends", text(service.title))).park(.subheadline).foregroundStyle(Sign.post.color)
        PlainButton(action: send) { Text(text("ai_wish_send")).frame(maxWidth: .infinity) }
            .disabled(words.trimmingCharacters(in: .whitespaces).isEmpty || state == .busy)
        switch state {
        case .idle: EmptyView()
        case .busy: AiWaiting { cancel() }
        case .failed(let error): Text(text(error.textKey)).park(.headline, 700).foregroundStyle(Sign.rowan.color)
        case .ready(let ready): preview(ready)
        }
    }

    private func send() {
        guard let account = model.modelAccount else { return }
        cancel(.busy)
        let asked = words
        job = Task {
            do {
                let ready = try await model.planWish(account, asked)
                if !Task.isCancelled { state = .ready(ready) }
            } catch let failed as AiException {
                if !Task.isCancelled { state = .failed(failed.error) }
            } catch {
                if !Task.isCancelled { state = .idle }
            }
        }
    }

    @ViewBuilder private func preview(_ ready: WishReady) -> some View {
        let w = ready.wish
        let unsaid = text("ai_wish_unsaid")
        let likes = Like.allCases.filter { w.likes.contains($0) }.map { text($0.label) }.joined(separator: "\n")
        Text(text("ai_wish_understood")).park(.title2, 800).accessibilityAddTraits(.isHeader)
        fact("ai_wish_mode", w.profile.map { text($0.label) } ?? unsaid)
        fact("ai_wish_time", w.minutes.map { text("ai_wish_minutes", $0) } ?? unsaid)
        fact("ai_wish_to", w.destination ?? unsaid)
        fact("ai_wish_likes", likes.isEmpty ? unsaid : likes)
        stops(ready)
        if w.goal == .nothing {
            Text(text("ai_wish_nothing")).park()
        } else if w.goal == .place && ready.place == nil {
            Text(text("ai_wish_not_found")).park()
            PlainButton(action: {
                model.searchText = w.destination
                model.open(.search())
            }) { Text(text("ai_wish_search")).frame(maxWidth: .infinity) }
        } else {
            if let place = ready.place {
                fact("ai_wish_found", [place.name, place.area].filter { !$0.isEmpty }.joined(separator: ", "))
            }
            Button { model.confirmWish(ready) } label: {
                Plate {
                    Text(text(w.goal == .round ? "ai_wish_round" : "ai_wish_go")).park(.title3, 750)
                }
            }
            .buttonStyle(PlateStyle())
        }
    }

    @ViewBuilder private func stops(_ ready: WishReady) -> some View {
        let numbers = ready.wish.via.filter { ready.stops[$0] != nil }
        if !numbers.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text(text("ai_wish_stops")).park(.footnote, 700).foregroundStyle(Sign.post.color)
                ForEach(numbers, id: \.self) { n in
                    let name = ready.stops[n]?.name ?? ""
                    HStack {
                        Text(name).park(.headline, 700).frame(maxWidth: .infinity, alignment: .leading)
                        Button {
                            var next = ready
                            next.wish.via.removeAll { $0 == n }
                            state = .ready(next)
                        } label: {
                            Icon("ic_close", 26).frame(width: 48, height: 48).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(text("ai_wish_remove_stop", name))
                    }
                }
            }
        }
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(text(label)).park(.footnote, 700).foregroundStyle(Sign.post.color)
            Text(value).park(.headline, 700)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Counts the seconds and lets one cancel.
struct AiWaiting: View {
    let cancel: () -> Void
    @State private var seconds = 0

    var body: some View {
        // With large type the button goes below instead of breaking the words.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                Waiting()
                counting.lineLimit(1)
                stop
            }
            VStack(alignment: .leading, spacing: 8) {
                Waiting()
                counting
                stop
            }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if !Task.isCancelled { seconds += 1 }
            }
        }
    }

    /// Read out is only that one waits, not every second.
    private var counting: some View {
        Text(text("ai_waiting_s", seconds)).park(.headline, 700).accessibilityLabel(text("ai_waiting"))
    }

    private var stop: some View { PlainButton(action: cancel) { Text(text("cancel")) } }
}

/// A description only on a tap. The answer is foreign text and only shown.
struct DescribeWay: View {
    let model: AppModel
    let route: Route
    @State private var said: String? = nil
    @State private var error: AiError? = nil
    @State private var busy = false
    @State private var job: Task<Void, Never>? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if said == nil {
                if busy {
                    AiWaiting { job?.cancel(); busy = false }
                } else {
                    PlainButton(action: ask) { Text(text("ai_describe")).frame(maxWidth: .infinity) }
                }
                Text(text("ai_describe_sends")).park(.footnote).foregroundStyle(Sign.post.color)
            }
            if let said {
                Text(said).park()
                Text(text("ai_describe_from")).park(.footnote).foregroundStyle(Sign.post.color)
            }
            if let error { Text(text(error.textKey)).park(.headline, 700).foregroundStyle(Sign.rowan.color) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: route) {
            job?.cancel()
            said = nil
            error = nil
            busy = false
        }
    }

    private func ask() {
        busy = true
        error = nil
        job = Task {
            do {
                let answer = try await model.describeWay(route)
                if !Task.isCancelled { said = answer }
            } catch let failed as AiException {
                if !Task.isCancelled { error = failed.error }
            } catch {}
            if !Task.isCancelled { busy = false }
        }
    }
}
