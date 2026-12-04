/// Signs in or creates an account and returns the email of the signed in user.
/// An empty string means the account waits for the email confirmation.
typealias AccountRequest = (_ email: String, _ password: String) async throws -> String

/// The account functions the view model needs. Same idea as `MovieLoader`:
/// the app passes the Supabase functions, tests pass closures.
struct AccountService {
    let signedInEmail: @MainActor () -> String
    let signIn: AccountRequest
    let signUp: AccountRequest
    let signOut: () async throws -> Void
}

/// The `saved_movies` table of one account, as functions.
struct SavedMoviesCloud {
    let fetchMovies: () async throws -> [CloudSavedMovie]
    let uploadMovies: (_ cloudMovies: [CloudSavedMovie]) async throws -> Void
    let removeMovie: (_ movieId: Int) async throws -> Void
}
