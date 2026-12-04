import Foundation
import SwiftData
import Testing

@testable import MyNextMovie

/// The `saved_movies` table of one account, as an array. A class, so the closures
/// in `SavedMoviesCloud` and the test see the same rows.
@MainActor
private final class TestCloud {
    var movies: [CloudSavedMovie] = []
    var isOffline = false
    var uploadCount = 0

    var cloud: SavedMoviesCloud {
        return SavedMoviesCloud(
            fetchMovies: fetchMovies,
            uploadMovies: uploadMovies,
            removeMovie: removeMovie
        )
    }

    var movieIds: [Int] {
        var ids: [Int] = []
        for movie in movies {
            ids.append(movie.id)
        }
        return ids
    }

    func fetchMovies() throws -> [CloudSavedMovie] {
        try failWhenOffline()
        return movies
    }

    /// Like `upsert` with `ignoreDuplicates`: a row with the same id is left as it is.
    func uploadMovies(_ cloudMovies: [CloudSavedMovie]) throws {
        try failWhenOffline()
        uploadCount += 1
        for cloudMovie in cloudMovies where !movieIds.contains(cloudMovie.id) {
            movies.append(cloudMovie)
        }
    }

    func removeMovie(_ movieId: Int) throws {
        try failWhenOffline()
        movies.removeAll { movie in movie.id == movieId }
    }

    private func failWhenOffline() throws {
        if isOffline {
            throw NoConnection()
        }
    }
}

@MainActor
struct SavedMoviesSyncTests {
    @Test func movieSavedOnDeviceGoesToAccount() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let testCloud = TestCloud()
        toggleSavedMovie(context, testMovies[0], now: testDate(minute: 1))

        try await syncSavedMovies(context, cloud: testCloud.cloud)

        #expect(testCloud.movieIds == [testMovies[0].id])
        #expect(fetchSavedMovies(context, movieId: testMovies[0].id).first?.isInCloud == true)
    }

    @Test func movieIsSentOnlyOnce() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let testCloud = TestCloud()
        toggleSavedMovie(context, testMovies[0], now: testDate(minute: 1))

        try await syncSavedMovies(context, cloud: testCloud.cloud)
        try await syncSavedMovies(context, cloud: testCloud.cloud)

        #expect(testCloud.uploadCount == 1)
    }

    @Test func movieFromAccountComesToDevice() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let testCloud = TestCloud()
        testCloud.movies = [makeCloudMovie(testMovies[1], minute: 5)]

        try await syncSavedMovies(context, cloud: testCloud.cloud)

        let savedCopy = try #require(fetchSavedMovies(context, movieId: testMovies[1].id).first)
        #expect(movieFromSaved(savedCopy) == testMovies[1])
        #expect(savedCopy.isInCloud)
        #expect(savedCopy.savedAt == testDate(minute: 5))
    }

    @Test func deviceAndAccountListsAreMerged() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let testCloud = TestCloud()
        testCloud.movies = [makeCloudMovie(testMovies[1], minute: 1)]
        toggleSavedMovie(context, testMovies[0], now: testDate(minute: 2))

        try await syncSavedMovies(context, cloud: testCloud.cloud)

        let expectedIds = [testMovies[0].id, testMovies[1].id]
        #expect(testCloud.movieIds.sorted() == expectedIds.sorted())
        #expect(savedMovieIds(context).sorted() == expectedIds.sorted())
    }

    @Test func movieRemovedOnDeviceIsRemovedFromAccount() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let testCloud = TestCloud()
        toggleSavedMovie(context, testMovies[0], now: testDate(minute: 1))
        try await syncSavedMovies(context, cloud: testCloud.cloud)

        toggleSavedMovie(context, testMovies[0], now: testDate(minute: 2))
        try await syncSavedMovies(context, cloud: testCloud.cloud)

        #expect(testCloud.movies.isEmpty)
        #expect(removedMovieIds(context).isEmpty)
    }

    @Test func movieRemovedOnAnotherDeviceIsRemovedHere() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let testCloud = TestCloud()
        testCloud.movies = [makeCloudMovie(testMovies[0], minute: 1)]
        try await syncSavedMovies(context, cloud: testCloud.cloud)

        testCloud.movies = []
        try await syncSavedMovies(context, cloud: testCloud.cloud)

        #expect(!isMovieSaved(context, movieId: testMovies[0].id))
    }

    @Test func changesMadeOfflineAreSentWithTheNextSync() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let testCloud = TestCloud()
        toggleSavedMovie(context, testMovies[0], now: testDate(minute: 1))
        try await syncSavedMovies(context, cloud: testCloud.cloud)

        testCloud.isOffline = true
        toggleSavedMovie(context, testMovies[0], now: testDate(minute: 2))
        toggleSavedMovie(context, testMovies[1], now: testDate(minute: 3))
        await #expect(throws: NoConnection.self) {
            try await syncSavedMovies(context, cloud: testCloud.cloud)
        }
        #expect(testCloud.movieIds == [testMovies[0].id])

        testCloud.isOffline = false
        try await syncSavedMovies(context, cloud: testCloud.cloud)
        #expect(testCloud.movieIds == [testMovies[1].id])
    }

    @Test func movieRemovedAndSavedAgainOfflineStays() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let testCloud = TestCloud()
        toggleSavedMovie(context, testMovies[0], now: testDate(minute: 1))
        try await syncSavedMovies(context, cloud: testCloud.cloud)

        toggleSavedMovie(context, testMovies[0], now: testDate(minute: 2))
        toggleSavedMovie(context, testMovies[0], now: testDate(minute: 3))
        try await syncSavedMovies(context, cloud: testCloud.cloud)

        let savedCopy = try #require(fetchSavedMovies(context, movieId: testMovies[0].id).first)
        #expect(testCloud.movieIds == [testMovies[0].id])
        #expect(savedCopy.savedAt == testDate(minute: 3))
        #expect(savedCopy.isInCloud)
        #expect(removedMovieIds(context).isEmpty)
    }
}

@MainActor
struct CloudSavedMovieTests {
    @Test func encodesColumnNamesInSnakeCase() throws {
        let cloudMovie = makeCloudMovie(testMovies[0], minute: 1)

        let json = String(decoding: try JSONEncoder().encode(cloudMovie), as: UTF8.self)

        for column in ["release_date", "poster_path", "vote_average", "genre_ids", "saved_at"] {
            #expect(json.contains("\"\(column)\""))
        }
        #expect(!json.contains("releaseDate"))
    }

    @Test func cloudCopyKeepsEveryMovieField() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let savedMovie = SavedMovie(
            movie: testMovies[0], savedAt: testDate(minute: 1), isInCloud: false)
        context.insert(savedMovie)

        let cloudMovie = cloudMovieFromSaved(savedMovie)

        #expect(movieFromCloud(cloudMovie) == testMovies[0])
        #expect(cloudMovie.savedAt == testDate(minute: 1))
    }
}

@MainActor
private func makeCloudMovie(_ movie: Movie, minute: Int) -> CloudSavedMovie {
    return CloudSavedMovie(
        id: movie.id,
        title: movie.title,
        overview: movie.overview,
        releaseDate: movie.releaseDate,
        posterPath: movie.posterPath,
        voteAverage: movie.voteAverage,
        genreIds: movie.genreIds,
        savedAt: testDate(minute: minute)
    )
}

@MainActor
private func savedMovieIds(_ context: ModelContext) -> [Int] {
    var movieIds: [Int] = []
    for savedMovie in fetchAllSavedMovies(context) {
        movieIds.append(savedMovie.movieId)
    }
    return movieIds
}
