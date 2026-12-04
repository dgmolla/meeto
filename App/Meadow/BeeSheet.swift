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
#endif
