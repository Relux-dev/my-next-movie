import Foundation
import Supabase

// Names in the database, see supabase/migrations.
let supabaseTableSavedMovies = "saved_movies"
let supabaseColumnId = "id"
let supabaseColumnSavedAt = "saved_at"
/// The primary key of `saved_movies`: one user has a movie at most once.
let supabaseSavedMoviesKey = "user_id,id"

let minimumPasswordLength = 6

/// The account from supabase/seed.sql.
let testAccountEmail = "test@test.test"
let testAccountPassword = "test"

let missingSupabaseKeysMessage = "Missing Supabase keys. Add them to Config/Secrets.xcconfig."

/// A Supabase error with a message for the user.
nonisolated struct SupabaseError: LocalizedError {
    let message: String

    var errorDescription: String? {
        return message
    }
}

/// One row of `saved_movies`. Without `user_id`, the database fills it in.
nonisolated struct CloudSavedMovie: Codable, Equatable {
    let id: Int
    let title: String
    let overview: String
    let releaseDate: String
    let posterPath: String?
    let voteAverage: Double
    let genreIds: [Int]
    let savedAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case overview
        case releaseDate = "release_date"
        case posterPath = "poster_path"
        case voteAverage = "vote_average"
        case genreIds = "genre_ids"
        case savedAt = "saved_at"
    }
}

// MARK: - AI search

let supabaseFunctionMovieFilters = "movie-filters"

nonisolated struct MovieWishRequest: Encodable {
    let wish: String
}

/// The body of an error answer of the function: {"message": "..."}.
nonisolated struct FunctionErrorAnswer: Decodable {
    let message: String
}

/// Has the type `MovieWishParser`. Asks the movie-filters function, which asks the model.
func parseWishWithAI(_ wish: String) async throws -> MovieFilters {
    let client = try requireSupabaseClient()
    let options = FunctionInvokeOptions(body: MovieWishRequest(wish: wish))
    do {
        return try await client.functions.invoke(supabaseFunctionMovieFilters, options: options)
    } catch FunctionsError.httpError(let status, let data) {
        throw SupabaseError(message: functionErrorMessage(statusCode: status, data: data))
    }
}

/// The message from the error answer of the function, e.g. about the daily limit.
/// A text with the status code when the answer has no message.
func functionErrorMessage(statusCode: Int, data: Data) -> String {
    let answer = try? JSONDecoder().decode(FunctionErrorAnswer.self, from: data)
    let message = answer?.message ?? ""
    if message.isEmpty {
        return "The AI search failed with status \(statusCode)."
    }
    return message
}

// MARK: - Client

/// One client for the whole app, created with the first request.
private var supabaseClient: SupabaseClient?

private func requireSupabaseClient() throws -> SupabaseClient {
    if let supabaseClient {
        return supabaseClient
    }
    let anonKey = supabaseAnonKey()
    guard let projectAddress = URL(string: supabaseURL()), projectAddress.host() != nil else {
        throw SupabaseError(message: missingSupabaseKeysMessage)
    }
    if anonKey.isEmpty {
        throw SupabaseError(message: missingSupabaseKeysMessage)
    }
    let client = SupabaseClient(supabaseURL: projectAddress, supabaseKey: anonKey)
    supabaseClient = client
    return client
}

// MARK: - Account

/// The client keeps the session in the keychain, so this works without the network.
/// "" when nobody is signed in or there are no keys.
func supabaseSignedInEmail() -> String {
    guard let client = try? requireSupabaseClient() else {
        return ""
    }
    return client.auth.currentUser?.email ?? ""
}

func signInToSupabase(email: String, password: String) async throws -> String {
    let client = try requireSupabaseClient()
    let session = try await client.auth.signIn(email: email, password: password)
    return session.user.email ?? email
}

/// "" when the account waits for the email confirmation.
func signUpToSupabase(email: String, password: String) async throws -> String {
    let client = try requireSupabaseClient()
    let response = try await client.auth.signUp(email: email, password: password)
    if response.session == nil {
        return ""
    }
    return response.user.email ?? email
}

/// A server error is left out, so signing out works without the network too.
func signOutOfSupabase() async throws {
    let client = try requireSupabaseClient()
    try? await client.auth.signOut()
}

let supabaseAccountService = AccountService(
    signedInEmail: supabaseSignedInEmail,
    signIn: signInToSupabase,
    signUp: signUpToSupabase,
    signOut: signOutOfSupabase
)

// MARK: - Saved movies

/// Rows of the table, the newest first. RLS returns only the rows of the signed in user.
func fetchCloudSavedMovies() async throws -> [CloudSavedMovie] {
    let client = try requireSupabaseClient()
    let cloudMovies: [CloudSavedMovie] =
        try await client
        .from(supabaseTableSavedMovies)
        .select()
        .order(supabaseColumnSavedAt, ascending: false)
        .execute()
        .value
    return cloudMovies
}

/// Adds the rows. A row with the same key is left as it is.
func uploadCloudSavedMovies(_ cloudMovies: [CloudSavedMovie]) async throws {
    if cloudMovies.isEmpty {
        return
    }
    let client = try requireSupabaseClient()
    try await client
        .from(supabaseTableSavedMovies)
        .upsert(
            cloudMovies,
            onConflict: supabaseSavedMoviesKey,
            returning: .minimal,
            ignoreDuplicates: true
        )
        .execute()
}

func removeCloudSavedMovie(movieId: Int) async throws {
    let client = try requireSupabaseClient()
    try await client
        .from(supabaseTableSavedMovies)
        .delete(returning: .minimal)
        .eq(supabaseColumnId, value: movieId)
        .execute()
}

let supabaseSavedMoviesCloud = SavedMoviesCloud(
    fetchMovies: fetchCloudSavedMovies,
    uploadMovies: uploadCloudSavedMovies,
    removeMovie: removeCloudSavedMovie
)
