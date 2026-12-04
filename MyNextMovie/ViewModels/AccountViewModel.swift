import Foundation
import Observation

/// A class only because SwiftUI's @Observable requires one.
@Observable
final class AccountViewModel {
    var email = ""
    var password = ""
    /// Empty when nobody is signed in.
    private(set) var signedInEmail = ""
    private(set) var state = LoadState.idle
    private(set) var errorMessage = ""
    private(set) var isWaitingForEmailConfirmation = false
    private(set) var syncState = LoadState.idle
    private(set) var syncErrorMessage = ""

    private let account: AccountService
    private let syncWithAccount: () async throws -> Void
    private let clearDevice: @MainActor () -> Void
    private var isSyncing = false
    private var isSyncRequestedAgain = false

    init(
        account: AccountService,
        syncSavedMovies: @escaping () async throws -> Void,
        clearSavedMovies: @escaping @MainActor () -> Void
    ) {
        self.account = account
        self.syncWithAccount = syncSavedMovies
        self.clearDevice = clearSavedMovies
        // Read at once, so a signed in user never sees the sign in screen, not even for a moment.
        self.signedInEmail = account.signedInEmail()
    }

    var isSignedIn: Bool {
        return !signedInEmail.isEmpty
    }

    var canSignIn: Bool {
        return !trimmedEmail.isEmpty && !password.isEmpty && state != .loading
    }

    var canSignUp: Bool {
        return canSignIn && password.count >= minimumPasswordLength
    }

    private var trimmedEmail: String {
        return email.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func signIn() async {
        await submit(account.signIn)
    }

    func signUp() async {
        await submit(account.signUp)
    }

    /// Syncs the saved movies. Does nothing when nobody is signed in.
    /// A call during another sync does not start a second one at the same time:
    /// the running sync runs once more when it ends.
    func syncSavedMovies() async {
        if !isSignedIn {
            return
        }
        if isSyncing {
            isSyncRequestedAgain = true
            return
        }
        isSyncing = true
        repeat {
            isSyncRequestedAgain = false
            await syncOnce()
        } while isSyncRequestedAgain && isSignedIn
        isSyncing = false
    }

    /// Sends the last changes first, then signs out and clears the device.
    func signOut() async {
        await syncSavedMovies()
        try? await account.signOut()
        signedInEmail = ""
        state = .idle
        syncState = .idle
        syncErrorMessage = ""
        clearDevice()
    }

    /// Signing in and creating an account are the same path with a different request.
    private func submit(_ request: AccountRequest) async {
        state = .loading
        isWaitingForEmailConfirmation = false
        do {
            let accountEmail = try await request(trimmedEmail, password)
            password = ""
            state = .loaded
            if accountEmail.isEmpty {
                isWaitingForEmailConfirmation = true
                return
            }
            signedInEmail = accountEmail
            await syncSavedMovies()
        } catch {
            errorMessage = error.localizedDescription
            state = .failed
        }
    }

    private func syncOnce() async {
        syncState = .loading
        do {
            try await syncWithAccount()
            syncState = .loaded
        } catch {
            syncErrorMessage = error.localizedDescription
            syncState = .failed
        }
    }
}
