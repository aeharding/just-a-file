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
        Group {
            if viewModel.isUnlocked {
                VaultListView(viewModel: viewModel)
            } else {
                LockScreenView(viewModel: viewModel)
            }
        }
        .jafToast(viewModel.toastMessage)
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
        .sheet(item: $viewModel.activeHandoff) { handoff in
            HandoffExportSheet(handoff: handoff, viewModel: viewModel)
                #if os(iOS)
                .presentationSizing(.page)
                #endif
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
