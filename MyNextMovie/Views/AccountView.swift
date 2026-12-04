import SwiftUI

/// The Account tab: who is signed in, the state of the sync and signing out.
struct AccountView: View {
    let viewModel: AccountViewModel

    var body: some View {
        NavigationStack {
            Form {
                emailSection
                syncSection
                signOutSection
            }
            .navigationTitle("Account")
        }
    }

    private var emailSection: some View {
        Section("Signed in as") {
            Text(viewModel.signedInEmail)
        }
    }

    private var syncSection: some View {
        Section("Saved movies") {
            syncStatus
        }
    }

    @ViewBuilder
    private var syncStatus: some View {
        switch viewModel.syncState {
        case .idle, .loading:
            HStack(spacing: spacingMedium) {
                ProgressView()
                Text("Syncing with your account")
            }
        case .loaded:
            Label("In sync with your account", systemImage: symbolNameSynced)
        case .failed:
            Label(viewModel.syncErrorMessage, systemImage: symbolNameSyncFailed)
                .foregroundStyle(.red)
            Button("Try again", action: syncAgain)
        }
    }

    private var signOutSection: some View {
        Section {
            Button("Sign Out", role: .destructive, action: signOut)
        } footer: {
            Text("Your saved movies stay in your account and disappear from this device.")
        }
    }

    private func syncAgain() {
        Task { await viewModel.syncSavedMovies() }
    }

    private func signOut() {
        Task { await viewModel.signOut() }
    }
}

#Preview {
    AccountView(viewModel: previewAccountViewModel(signedInEmail: testAccountEmail))
}
