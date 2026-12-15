import SwiftUI

@main
struct RenoVisionScanApp: App {
    @StateObject private var store = ProjectStore()
    @State private var showSplash = true

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootView()
                    .environmentObject(store)

                if showSplash {
                    SplashView()
                        .transition(.opacity)
                        .zIndex(1)
                }
            }
            .preferredColorScheme(.dark)
            .task {
                // Заставка держится около двух секунд, затем плавно исчезает
                try? await Task.sleep(nanoseconds: 1_900_000_000)
                withAnimation(.easeInOut(duration: 0.5)) { showSplash = false }
            }
        }
    }
}
