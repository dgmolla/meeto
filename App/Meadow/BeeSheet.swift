#if DEBUG
import SwiftUI

/// Debug only: the guide bee at the smallest, a middle and the largest size it is used at, on the meadow sky.
struct BeeSheet: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.skyTop, Theme.skyLow], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 36) {
                ForEach([26, 52, 110], id: \.self) { size in
                    VStack(spacing: 6) {
                        GuideView(size: CGFloat(size))
                        Text("\(size) pt").font(.caption).foregroundColor(Theme.ink)
                    }
                }
            }
        }
    }
}

/// Debug only: the shared look's parts on the meadow sky, at the default and a half-done state.
struct PartsSheet: View {
    @State private var helped = false
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.skyTop, Theme.skyLow], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 24) {
                BudsBar(total: 9, done: 3).accessibilityIdentifier("partsBuds")
                BudsBar(total: 9, done: 0).accessibilityIdentifier("partsBudsStart")
                BeeHelpButton { helped = true }
                Text(helped ? "helped" : "waiting").accessibilityIdentifier("partsHelpState")
                // "ßam": uppercasing ß gives two letters, which once crashed the face; keep a name like it here.
                HStack { ForEach(Array(["Maya", "ßam", "Aaliyah-Rose"].enumerated()), id: \.offset) { i, n in KidAvatar(nickname: n, index: i, chosen: i == 0) } }
                Text("A paper card").roundedFont(20, .heavy).padding(24).paperCard()
            }.padding(20)
        }
    }
}
#endif
