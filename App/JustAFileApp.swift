import AuthenticationServices
import SwiftUI

#if os(macOS)
import AppKit

@MainActor
final class MacAppDelegate: NSObject, NSApplicationDelegate {
    static var pendingUserActivityHandler: ((NSUserActivity) -> Void)?
    static var queuedUserActivity: NSUserActivity?

    func application(
        _ application: NSApplication,
        continue userActivity: NSUserActivity,
        restorationHandler: @escaping ([any NSUserActivityRestoring]) -> Void
    ) -> Bool {
        guard userActivity.activityType == ASCredentialExchangeActivity else {
            return false
        }
        if let handler = Self.pendingUserActivityHandler {
            handler(userActivity)
        } else {
            Self.queuedUserActivity = userActivity
        }
        return true
    }
}
#endif

@main
struct JustAFileApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var appDelegate
    #endif

    @State private var viewModel = VaultViewModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootContainerView(viewModel: viewModel)
                #if os(macOS)
                .frame(minWidth: 780, minHeight: 540)
                #endif
        }
        #if os(macOS)
        .defaultSize(width: 960, height: 660)
        #endif
        .onChange(of: scenePhase) { _, newPhase in
            viewModel.handleScenePhaseChange(newPhase)
        }
    }
}

private struct RootContainerView: View {
    @Bindable var viewModel: VaultViewModel
    @Environment(\.credentialImportManager) private var credentialImportManager

    var body: some View {
        ZStack {
            if viewModel.isUnlocked {
                VaultListView(viewModel: viewModel)
            } else {
                LockScreenView(viewModel: viewModel)
            }

            if let toast = viewModel.toastMessage {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.regularMaterial, in: Capsule())
                        .shadow(color: .black.opacity(0.14), radius: 10, y: 4)
                        .padding(.bottom, 24)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                .animation(.snappy, value: viewModel.toastMessage)
                .allowsHitTesting(false)
            }
        }
        .onContinueUserActivity(ASCredentialExchangeActivity) { userActivity in
            viewModel.handleIncomingCredentialExchange(
                userActivity: userActivity,
                importManager: credentialImportManager
            )
        }
        .onAppear {
            #if os(macOS)
            MacAppDelegate.pendingUserActivityHandler = { activity in
                Task { @MainActor in
                    viewModel.handleIncomingCredentialExchange(
                        userActivity: activity,
                        importManager: credentialImportManager
                    )
                }
            }
            if let queued = MacAppDelegate.queuedUserActivity {
                MacAppDelegate.queuedUserActivity = nil
                viewModel.handleIncomingCredentialExchange(
                    userActivity: queued,
                    importManager: credentialImportManager
                )
            }
            #endif
        }
        .sheet(item: Binding(
            get: { viewModel.activeImportSummary.map(ImportSummaryBox.init) },
            set: { if $0 == nil { viewModel.activeImportSummary = nil } }
        )) { box in
            ImportSummarySheet(summary: box.summary)
        }
        .alert(
            "Notice",
            isPresented: Binding(
                get: { viewModel.errorBannerMessage != nil },
                set: { if !$0 { viewModel.errorBannerMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {
                viewModel.errorBannerMessage = nil
            }
        } message: {
            Text(viewModel.errorBannerMessage ?? "")
        }
    }
}

private struct ImportSummaryBox: Identifiable {
    let id = UUID()
    let summary: VaultImportSummary
}
