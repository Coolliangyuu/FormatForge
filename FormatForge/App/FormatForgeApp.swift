import SwiftUI

@main
struct FormatForgeApp: App {
    @StateObject private var store = AppStore()
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .tint(ForgeStyle.mint)
                .preferredColorScheme(.dark)
                .onOpenURL { url in Task { _ = await store.importFiles([url]); store.selectedTab = 1 } }
                .onChange(of: scenePhase) { _, phase in store.setForeground(phase == .active) }
                .alert("提示", isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })) {
                    Button("知道了") { store.errorMessage = nil }
                } message: { Text(store.errorMessage ?? "") }
        }
    }
}
