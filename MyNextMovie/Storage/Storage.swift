import Foundation
import SwiftData

// Every function gets the context as a parameter and the current date as `now`.
// The app passes its own context and `Date.now`, tests an in-memory database and fixed dates.

let maxSearchHistoryCount = 10

// MARK: - Saved movies

/// Saved copies of the movie: an empty array or one copy.
func fetchSavedMovies(_ context: ModelContext, movieId: Int) -> [SavedMovie] {
    let descriptor = FetchDescriptor<SavedMovie>(
        predicate: #Predicate { savedMovie in savedMovie.movieId == movieId }
    )
    return (try? context.fetch(descriptor)) ?? []
}

/// Every saved movie, the newest first.
func fetchAllSavedMovies(_ context: ModelContext) -> [SavedMovie] {
    let descriptor = FetchDescriptor<SavedMovie>(
        sortBy: [SortDescriptor(\SavedMovie.savedAt, order: .reverse)]
    )
    return (try? context.fetch(descriptor)) ?? []
}

func isMovieSaved(_ context: ModelContext, movieId: Int) -> Bool {
    return !fetchSavedMovies(context, movieId: movieId).isEmpty
}

/// Saves the movie, or removes it when it is already saved.
/// Removing a movie the account has leaves a `RemovedSavedMovie`,
/// so the next sync removes it from the account too.
func toggleSavedMovie(_ context: ModelContext, _ movie: Movie, now: Date) {
    let savedCopies = fetchSavedMovies(context, movieId: movie.id)
    if savedCopies.isEmpty {
        deleteRemovalMarks(context, movieId: movie.id)
        context.insert(SavedMovie(movie: movie, savedAt: now, isInCloud: false))
        return
    }
    for savedMovie in savedCopies {
        if savedMovie.isInCloud {
            insertRemovalMark(context, movieId: savedMovie.movieId)
        }
        context.delete(savedMovie)
    }
}

/// Removes every saved movie and every removal mark from the device, after signing out.
/// The account keeps its movies.
func clearSavedMovies(_ context: ModelContext) {
    for savedMovie in fetchAllSavedMovies(context) {
        context.delete(savedMovie)
    }
    for removedMovie in fetchRemovalMarks(context) {
        context.delete(removedMovie)
    }
}

func movieFromSaved(_ savedMovie: SavedMovie) -> Movie {
    return Movie(
        id: savedMovie.movieId,
        title: savedMovie.title,
        overview: savedMovie.overview,
        releaseDate: savedMovie.releaseDate,
        posterPath: savedMovie.posterPath,
        voteAverage: savedMovie.voteAverage,
        genreIds: savedMovie.genreIds
    )
}

func moviesFromSaved(_ savedMovies: [SavedMovie]) -> [Movie] {
    var movies: [Movie] = []
    for savedMovie in savedMovies {
        movies.append(movieFromSaved(savedMovie))
    }
    return movies
}

// MARK: - Removal marks

func fetchRemovalMarks(_ context: ModelContext) -> [RemovedSavedMovie] {
    return (try? context.fetch(FetchDescriptor<RemovedSavedMovie>())) ?? []
}

/// Ids of the movies removed on the device but not yet from the account.
func removedMovieIds(_ context: ModelContext) -> [Int] {
    var movieIds: [Int] = []
    for removedMovie in fetchRemovalMarks(context) {
        movieIds.append(removedMovie.movieId)
    }
    return movieIds
}

func insertRemovalMark(_ context: ModelContext, movieId: Int) {
    if removedMovieIds(context).contains(movieId) {
        return
    }
    context.insert(RemovedSavedMovie(movieId: movieId))
}

func deleteRemovalMarks(_ context: ModelContext, movieId: Int) {
    for removedMovie in fetchRemovalMarks(context) where removedMovie.movieId == movieId {
        context.delete(removedMovie)
    }
}

// MARK: - Search history

/// Remembers the search. Text already in the history only gets the new date.
func recordSearch(_ context: ModelContext, query: String, now: Date) {
    let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmedQuery.isEmpty {
        return
    }
    let descriptor = FetchDescriptor<SearchHistoryEntry>(
        predicate: #Predicate { entry in entry.query == trimmedQuery }
    )
    let existingEntries = (try? context.fetch(descriptor)) ?? []
    if existingEntries.isEmpty {
        context.insert(SearchHistoryEntry(query: trimmedQuery, searchedAt: now))
    }
    for entry in existingEntries {
        entry.searchedAt = now
    }
    removeOldSearches(context)
}

/// The newest searches first, at most `maxSearchHistoryCount`.
func recentSearches(_ context: ModelContext) -> [SearchHistoryEntry] {
    let allEntries = allSearchesNewestFirst(context)
    return Array(allEntries.prefix(maxSearchHistoryCount))
}

func clearSearchHistory(_ context: ModelContext) {
    for entry in allSearchesNewestFirst(context) {
        context.delete(entry)
    }
}

/// Keeps the `maxSearchHistoryCount` newest entries and deletes the older ones.
private func removeOldSearches(_ context: ModelContext) {
    var position = 0
    for entry in allSearchesNewestFirst(context) {
        if position >= maxSearchHistoryCount {
            context.delete(entry)
        }
        position += 1
    }
}

private func allSearchesNewestFirst(_ context: ModelContext) -> [SearchHistoryEntry] {
    let descriptor = FetchDescriptor<SearchHistoryEntry>(
        sortBy: [SortDescriptor(\SearchHistoryEntry.searchedAt, order: .reverse)]
    )
    return (try? context.fetch(descriptor)) ?? []
}

// MARK: - Response cache

/// Saves the JSON under the key. One key holds one response, a new one replaces the old one.
func storeCachedResponse(_ context: ModelContext, key: String, data: Data, now: Date) {
    let cachedResponses = fetchCachedResponses(context, key: key)
    if cachedResponses.isEmpty {
        context.insert(CachedResponse(key: key, data: data, fetchedAt: now))
    }
    for cachedResponse in cachedResponses {
        cachedResponse.data = data
        cachedResponse.fetchedAt = now
    }
}

/// The saved JSON, an empty `Data()` when there is none.
func cachedResponseData(_ context: ModelContext, key: String) -> Data {
    let cachedResponses = fetchCachedResponses(context, key: key)
    if cachedResponses.isEmpty {
        return Data()
    }
    return cachedResponses[0].data
}

/// Calls `fetch`, saves and returns its result. When `fetch` throws, returns the saved JSON.
/// When there is none, throws the same error.
@MainActor
func fetchWithCacheFallback(
    _ context: ModelContext,
    key: String,
    fetch: @MainActor () async throws -> Data
) async throws -> Data {
    do {
        let freshData = try await fetch()
        storeCachedResponse(context, key: key, data: freshData, now: Date.now)
        return freshData
    } catch {
        let cachedData = cachedResponseData(context, key: key)
        if cachedData.isEmpty {
            throw error
        }
        return cachedData
    }
}

private func fetchCachedResponses(_ context: ModelContext, key: String) -> [CachedResponse] {
    let descriptor = FetchDescriptor<CachedResponse>(
        predicate: #Predicate { cachedResponse in cachedResponse.key == key }
    )
    return (try? context.fetch(descriptor)) ?? []
}
