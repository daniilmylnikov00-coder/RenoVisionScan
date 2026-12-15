import SwiftUI

/// Заставка при запуске: логотип, название, бегущая линия сканера.
struct SplashView: View {
    @State private var appear = false
    @State private var sweep = false

    var body: some View {
        ZStack {
            RVBackground()

            VStack(spacing: 30) {
                ZStack {
                    ScanBrackets()
                        .stroke(RV.teal, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                        .frame(width: 190, height: 190)

                    RoomGlyph()
                        .frame(width: 128, height: 128)

                    // линия сканера ходит вверх-вниз
                    Rectangle()
                        .fill(LinearGradient(colors: [Color.clear, RV.teal, Color.clear],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: 176, height: 2)
                        .offset(y: sweep ? 78 : -78)
                        .opacity(0.9)
                }
                .frame(width: 190, height: 190)
                .scaleEffect(appear ? 1 : 0.7)
                .opacity(appear ? 1 : 0)

                VStack(spacing: 8) {
                    Text("RenoVision")
                        .font(.system(size: 40, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white)
                    Text("SCAN")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .tracking(9)
                        .foregroundStyle(RV.teal)
                    Text("Увидьте ремонт до его начала")
                        .font(.subheadline)
                        .foregroundStyle(RV.dim)
                        .padding(.top, 10)
                }
                .opacity(appear ? 1 : 0)
                .offset(y: appear ? 0 : 14)
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.8)) { appear = true }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { sweep = true }
        }
    }
}
