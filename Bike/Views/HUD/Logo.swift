import SwiftUI

/// The JONNA wordmark. On appear the letters fade in one by one, a hairline draws in
/// underneath, and a small red square is stamped beside it, then turns slowly like a wheel.
struct Logo: View {
    /// Set once the animation has run, so a re-created Logo (layout change, rotation) shows it settled.
    @Binding var played: Bool
    @Environment(\.theme) private var theme
    @Environment(\.isSnapshot) private var isSnapshot
    @State private var inked = 0          // letters shown
    @State private var lineDrawn = false
    @State private var stamped = false

    private let letters = Array("JONNA")

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 0) {
                    ForEach(letters.indices, id: \.self) { i in
                        let on = i < inked
                        Text(String(letters[i]))
                            .font(theme.numberFont(44))
                            .foregroundStyle(theme.accent)
                            .opacity(on ? 1 : 0)
                            .blur(radius: on ? 0 : 6)
                            .offset(y: on ? 0 : 4)
                    }
                }
                .glow(theme.accent, theme)
                Rectangle()
                    .fill(theme.accent.opacity(0.5))
                    .frame(height: 1)
                    .scaleEffect(x: lineDrawn ? 1 : 0, anchor: .leading)
            }
            .fixedSize()
            // One clockwise turn every 12 s, driven by the clock so it never stutters or resets.
            TimelineView(.animation(paused: isSnapshot)) { context in
                let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 12) / 12
                Rectangle()
                    .fill(theme.markerColor)
                    .frame(width: 12, height: 12)
                    .rotationEffect(.degrees(isSnapshot ? 0 : turn * 360))
            }
            .scaleEffect(stamped ? 1 : 1.6)
            .opacity(stamped ? 1 : 0)
        }
        .onAppear(perform: play)
    }

    private func play() {
        guard !isSnapshot, !played else {
            inked = letters.count; lineDrawn = true; stamped = true
            return
        }
        played = true
        Task { @MainActor in
            for i in 1...letters.count {
                withAnimation(.easeOut(duration: 0.7)) { inked = i }
                try? await Task.sleep(for: .milliseconds(140))
            }
            withAnimation(.easeInOut(duration: 1.1)) { lineDrawn = true }
            try? await Task.sleep(for: .milliseconds(900))
            withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) { stamped = true }
        }
    }
}

/// The wordmark small and still, stamped in the corner of shared ride images.
struct LogoStamp: View {
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text("JONNA")
                    .font(theme.numberFont(20))
                    .foregroundStyle(theme.accent)
                    .glow(theme.accent, theme, scale: 0.5)
                Rectangle()
                    .fill(theme.accent.opacity(0.5))
                    .frame(height: 1)
            }
            .fixedSize()
            Rectangle()
                .fill(theme.markerColor)
                .frame(width: 6, height: 6)
        }
    }
}
