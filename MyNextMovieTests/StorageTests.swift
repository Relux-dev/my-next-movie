import Foundation
import SwiftData
import Testing

@testable import MyNextMovie

/// An empty database in memory, a new one for every test.
@MainActor
func makeTestContainer() throws -> ModelContainer {
    let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
    return try ModelContainer(for: Schema(storedModelTypes), configurations: [configuration])
}

/// A fixed date in the tests, so they know which date is newer.
@MainActor
func testDate(minute: Int) -> Date {
    return Date(timeIntervalSince1970: 0).addingTimeInterval(60 * Double(minute))
}

@MainActor
struct SavedMovieTests {
    @Test func toggleSavesThenRemoves() throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        toggleSavedMovie(context, testMovies[0], now: testDate(minute: 1))
        #expect(isMovieSaved(context, movieId: testMovies[0].id))

        toggleSavedMovie(context, testMovies[0], now: testDate(minute: 2))
        #expect(!isMovieSaved(context, movieId: testMovies[0].id))
    }

    @Test func savedCopyKeepsEveryField() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let movieWithoutPoster = Movie(
            id: 1,
            title: "No Poster",
            overview: "",
            releaseDate: "",
            posterPath: nil,
            voteAverage: 0,
            genreIds: []
        )

        toggleSavedMovie(context, testMovies[0], now: testDate(minute: 1))
        toggleSavedMovie(context, movieWithoutPoster, now: testDate(minute: 2))
        let savedMovies = try context.fetch(
            FetchDescriptor<SavedMovie>(sortBy: [SortDescriptor(\SavedMovie.savedAt)])
        )

        #expect(moviesFromSaved(savedMovies) == [testMovies[0], movieWithoutPoster])
    }

    @Test func removingMovieTheAccountHasLeavesAMark() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        insertMovieTheAccountHas(context, testMovies[0])

        toggleSavedMovie(context, testMovies[0], now: testDate(minute: 2))

        #expect(!isMovieSaved(context, movieId: testMovies[0].id))
        #expect(removedMovieIds(context) == [testMovies[0].id])
    }

    @Test func removingMovieOnlyOnDeviceLeavesNoMark() throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        toggleSavedMovie(context, testMovies[0], now: testDate(minute: 1))
        toggleSavedMovie(context, testMovies[0], now: testDate(minute: 2))

        #expect(try context.fetchCount(FetchDescriptor<RemovedSavedMovie>()) == 0)
    }

    @Test func clearRemovesMoviesAndMarks() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        insertMovieTheAccountHas(context, testMovies[0])
        toggleSavedMovie(context, testMovies[1], now: testDate(minute: 2))
        toggleSavedMovie(context, testMovies[0], now: testDate(minute: 3))

        clearSavedMovies(context)

        #expect(try context.fetchCount(FetchDescriptor<SavedMovie>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<RemovedSavedMovie>()) == 0)
    }
}

@MainActor
struct SearchHistoryTests {
    @Test func newestSearchComesFirst() throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        recordSearch(context, query: "matrix", now: testDate(minute: 1))
        recordSearch(context, query: "alien", now: testDate(minute: 2))

        #expect(queriesOf(recentSearches(context)) == ["alien", "matrix"])
    }

    @Test func repeatedSearchMovesToTop() throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        recordSearch(context, query: "matrix", now: testDate(minute: 1))
        recordSearch(context, query: "alien", now: testDate(minute: 2))
        recordSearch(context, query: "matrix", now: testDate(minute: 3))

        #expect(queriesOf(recentSearches(context)) == ["matrix", "alien"])
    }

    @Test func emptyAndSpacesAreNotRecorded() throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        recordSearch(context, query: "", now: testDate(minute: 1))
        recordSearch(context, query: "   ", now: testDate(minute: 2))
        recordSearch(context, query: "  dune  ", now: testDate(minute: 3))

        #expect(queriesOf(recentSearches(context)) == ["dune"])
    }

    @Test func keepsOnlyRecentSearches() throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        for minute in 1...13 {
            recordSearch(context, query: "search \(minute)", now: testDate(minute: minute))
        }

        let searchCount = try context.fetchCount(FetchDescriptor<SearchHistoryEntry>())
        #expect(searchCount == maxSearchHistoryCount)
        #expect(recentSearches(context).first?.query == "search 13")
    }

    @Test func clearRemovesEverything() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        recordSearch(context, query: "matrix", now: testDate(minute: 1))
        recordSearch(context, query: "alien", now: testDate(minute: 2))

        clearSearchHistory(context)

        #expect(recentSearches(context).isEmpty)
    }
}

private let popularKey = "popular"

@MainActor
struct ResponseCacheTests {
    @Test func missingKeyGivesEmptyData() throws {
        let container = try makeTestContainer()

        #expect(cachedResponseData(container.mainContext, key: popularKey).isEmpty)
    }

    @Test func storingAgainReplacesData() throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        storeCachedResponse(
            context, key: popularKey, data: Data("old".utf8), now: testDate(minute: 1))
        storeCachedResponse(
            context, key: popularKey, data: Data("new".utf8), now: testDate(minute: 2))

        #expect(cachedResponseData(context, key: popularKey) == Data("new".utf8))
        #expect(try context.fetchCount(FetchDescriptor<CachedResponse>()) == 1)
    }

    @Test func freshAnswerIsReturnedAndCached() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        let data = try await fetchWithCacheFallback(context, key: popularKey) {
            Data("fresh".utf8)
        }

        #expect(data == Data("fresh".utf8))
        #expect(cachedResponseData(context, key: popularKey) == Data("fresh".utf8))
    }

    @Test func cachedAnswerIsReturnedWhenOffline() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        storeCachedResponse(
            context, key: popularKey, data: Data("saved".utf8), now: testDate(minute: 1))

        let data = try await fetchWithCacheFallback(context, key: popularKey) {
            throw NoConnection()
        }

        #expect(data == Data("saved".utf8))
    }

    @Test func errorIsRethrownWhenNothingCached() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        await #expect(throws: NoConnection.self) {
            try await fetchWithCacheFallback(context, key: popularKey) {
                throw NoConnection()
            }
        }
    }
}

/// A saved movie the account already has, as after a sync.
@MainActor
func insertMovieTheAccountHas(_ context: ModelContext, _ movie: Movie) {
    context.insert(SavedMovie(movie: movie, savedAt: testDate(minute: 0), isInCloud: true))
}

@MainActor
private func queriesOf(_ entries: [SearchHistoryEntry]) -> [String] {
    var queries: [String] = []
    for entry in entries {
        queries.append(entry.query)
    }
    return queries
}
