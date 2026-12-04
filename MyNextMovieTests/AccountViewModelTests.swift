import Testing

@testable import MyNextMovie

private let testEmail = "neo@matrix.test"
private let longPassword = "redpill"
private let shortPassword = "red"

/// An account without Supabase and without the network.
@MainActor
private final class TestAccount {
    var signedInEmail = ""
    var isOffline = false
    var needsEmailConfirmation = false
    var isSyncFailing = false
    var syncCount = 0
    var clearCount = 0
    /// What happened, in order: "sync", "signOut", "clear".
    var events: [String] = []

    func makeViewModel() -> AccountViewModel {
        let account = AccountService(
            signedInEmail: { self.signedInEmail },
            signIn: signIn,
            signUp: signUp,
            signOut: signOut
        )
        return AccountViewModel(account: account, syncSavedMovies: sync, clearSavedMovies: clear)
    }

    func signIn(email: String, password: String) throws -> String {
        if isOffline {
            throw NoConnection()
        }
        signedInEmail = email
        return email
    }

    func signUp(email: String, password: String) throws -> String {
        if isOffline {
            throw NoConnection()
        }
        if needsEmailConfirmation {
            return ""
        }
        signedInEmail = email
        return email
    }

    func signOut() {
        signedInEmail = ""
        events.append("signOut")
    }

    func sync() throws {
        syncCount += 1
        events.append("sync")
        if isSyncFailing {
            throw NoConnection()
        }
    }

    func clear() {
        clearCount += 1
        events.append("clear")
    }
}

@MainActor
struct AccountViewModelTests {
    @Test func startsSignedOut() {
        let viewModel = TestAccount().makeViewModel()

        #expect(!viewModel.isSignedIn)
        #expect(viewModel.signedInEmail == "")
    }

    @Test func newAccountNeedsLongEnoughPassword() {
        let viewModel = TestAccount().makeViewModel()
        viewModel.email = testEmail

        viewModel.password = shortPassword
        #expect(viewModel.canSignIn)
        #expect(!viewModel.canSignUp)

        viewModel.password = longPassword
        #expect(viewModel.canSignUp)
    }

    @Test func signInTrimsEmailClearsPasswordAndSyncs() async {
        let testAccount = TestAccount()
        let viewModel = testAccount.makeViewModel()
        viewModel.email = "  \(testEmail) "
        viewModel.password = longPassword

        await viewModel.signIn()

        #expect(viewModel.signedInEmail == testEmail)
        #expect(viewModel.isSignedIn)
        #expect(viewModel.password == "")
        #expect(testAccount.syncCount == 1)
    }

    @Test func showsErrorWhenSignInFails() async {
        let testAccount = TestAccount()
        testAccount.isOffline = true
        let viewModel = testAccount.makeViewModel()
        viewModel.email = testEmail
        viewModel.password = longPassword

        await viewModel.signIn()

        #expect(viewModel.state == .failed)
        #expect(viewModel.errorMessage == "No connection")
        #expect(!viewModel.isSignedIn)
    }

    @Test func signUpSignsInWhenNoConfirmationIsNeeded() async {
        let viewModel = TestAccount().makeViewModel()
        viewModel.email = testEmail
        viewModel.password = longPassword

        await viewModel.signUp()

        #expect(viewModel.isSignedIn)
        #expect(!viewModel.isWaitingForEmailConfirmation)
    }

    @Test func signUpWaitsForEmailConfirmation() async {
        let testAccount = TestAccount()
        testAccount.needsEmailConfirmation = true
        let viewModel = testAccount.makeViewModel()
        viewModel.email = testEmail
        viewModel.password = longPassword

        await viewModel.signUp()

        #expect(viewModel.isWaitingForEmailConfirmation)
        #expect(!viewModel.isSignedIn)
    }

    @Test func userFromLastTimeIsSignedInAtOnce() {
        let testAccount = TestAccount()
        testAccount.signedInEmail = testEmail

        let viewModel = testAccount.makeViewModel()

        #expect(viewModel.isSignedIn)
        #expect(viewModel.signedInEmail == testEmail)
    }

    @Test func doesNotSyncWhenSignedOut() async {
        let testAccount = TestAccount()
        let viewModel = testAccount.makeViewModel()

        await viewModel.syncSavedMovies()

        #expect(testAccount.syncCount == 0)
        #expect(viewModel.syncState == .idle)
    }

    @Test func showsErrorWhenSyncFails() async {
        let testAccount = TestAccount()
        testAccount.signedInEmail = testEmail
        testAccount.isSyncFailing = true
        let viewModel = testAccount.makeViewModel()

        await viewModel.syncSavedMovies()

        #expect(viewModel.syncState == .failed)
        #expect(viewModel.syncErrorMessage == "No connection")
    }

    @Test func syncWorksAgainAfterFailure() async {
        let testAccount = TestAccount()
        testAccount.signedInEmail = testEmail
        testAccount.isSyncFailing = true
        let viewModel = testAccount.makeViewModel()
        await viewModel.syncSavedMovies()

        testAccount.isSyncFailing = false
        await viewModel.syncSavedMovies()

        #expect(viewModel.syncState == .loaded)
        #expect(testAccount.syncCount == 2)
    }

    @Test func signOutSyncsThenClearsDevice() async {
        let testAccount = TestAccount()
        testAccount.signedInEmail = testEmail
        let viewModel = testAccount.makeViewModel()

        await viewModel.signOut()

        #expect(testAccount.events == ["sync", "signOut", "clear"])
        #expect(testAccount.clearCount == 1)
        #expect(!viewModel.isSignedIn)
    }
}
