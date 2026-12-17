import SwiftUI

@main
struct OrbitNodeApp: App {
    @StateObject private var viewModel = OrbitViewModel()
    @StateObject private var billingViewModel = CloudBillingViewModel()
    @StateObject private var languageManager = LanguageManager()

    var body: some Scene {
        WindowGroup {
            OrbitLaunchContainer {
                MainGlobeView(viewModel: viewModel, billingViewModel: billingViewModel)
            }
            .environmentObject(languageManager)
            .environment(\.locale, languageManager.effectiveLocale)
            .preferredColorScheme(.dark)
        }
    }
}
