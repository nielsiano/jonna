// Renders the Jonna app icon. Run: swift design/AppIcon.swift design/icons
import SwiftUI
import AppKit

func rgb(_ hex: UInt32, _ a: Double = 1) -> Color {
    Color(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
          blue: Double(hex & 0xFF) / 255, opacity: a)
}

/// macOS-style tile: 824 pt rounded square inside a 1024 canvas.
struct Tile<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ZStack {
            content
                .frame(width: 1024, height: 1024)
                .mask(RoundedRectangle(cornerRadius: 185, style: .continuous).frame(width: 824, height: 824))
                .shadow(color: .black.opacity(0.35), radius: 20, y: 10)
        }
        .frame(width: 1024, height: 1024)
    }
}

// Chainring with a lightning bolt.
struct ChainringBolt: View {
    var body: some View {
        Tile {
            ZStack {
                rgb(0x121212)
                ForEach(0..<36, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 6).fill(rgb(0xFFD21F))
                        .frame(width: 34, height: 60)
                        .offset(y: -300)
                        .rotationEffect(.degrees(Double(i) * 10))
                }
                Circle().fill(rgb(0xFFD21F)).frame(width: 560, height: 560)
                Circle().fill(rgb(0x121212)).frame(width: 400, height: 400)
                Path { p in
                    p.move(to: CGPoint(x: 560, y: 330))
                    p.addLine(to: CGPoint(x: 440, y: 530))
                    p.addLine(to: CGPoint(x: 515, y: 530))
                    p.addLine(to: CGPoint(x: 470, y: 700))
                    p.addLine(to: CGPoint(x: 600, y: 480))
                    p.addLine(to: CGPoint(x: 522, y: 480))
                    p.closeSubpath()
                }.fill(rgb(0xFFD21F))
            }
        }
    }
}


@MainActor func png<V: View>(_ view: V, _ size: CGSize, _ path: String) {
    let r = ImageRenderer(content: view.frame(width: size.width, height: size.height))
    r.scale = 1
    let rep = NSBitmapImageRep(data: r.nsImage!.tiffRepresentation!)!
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

MainActor.assumeIsolated {
    let dir = CommandLine.arguments[1]
    png(ChainringBolt(), CGSize(width: 1024, height: 1024), "\(dir)/app-icon-1024.png")
    png(ChainringBolt().scaleEffect(0.5).frame(width: 512, height: 512), CGSize(width: 512, height: 512), "\(dir)/app-icon-512.png")
}
