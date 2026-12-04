import Foundation
import Testing

@testable import MyNextMovie

private let keanuReevesId = 6384
private let heistKeywordId = 10051

private let keanuSearchJSON = #"{"results": [{"id": 6384}]}"#
private let heistSearchJSON = #"{"results": [{"id": 10051}]}"#
private let nothingFoundJSON = #"{"results": []}"#

/// Speed (1994) and The Matrix (1999), as `/discover/movie` or `/search/movie` returns them.
private let keanuMoviesJSON = """
    {"results": [
      {"id": 1637, "title": "Speed", "overview": "", "release_date": "1994-06-09",
       "poster_path": null, "vote_average": 7.1, "genre_ids": [28, 53]},
      {"id": 603, "title": "The Matrix", "overview": "", "release_date": "1999-03-31",
       "poster_path": null, "vote_average": 8.2, "genre_ids": [28, 878]}
    ]}
    """

/// Pretends to be TMDB: remembers every request and answers with ready JSON.
@MainActor
private final class TestTMDB {
    var requests: [TMDBRequest] = []
    /// The answer for a name search, by the searched name. Other names find nothing.
    var nameAnswers: [String: String] = [:]
    var moviesAnswer = keanuMoviesJSON

    func fetch(_ request: TMDBRequest) async throws -> Data {
        requests.append(request)
        let isMovieList = request.path == tmdbPathDiscoverMovies || request.path == tmdbSearchPath
        if isMovieList {
            return Data(moviesAnswer.utf8)
        }
        let name = request.parameters.first?.value ?? ""
        return Data((nameAnswers[name] ?? nothingFoundJSON).utf8)
    }

    func sentRequests(to path: String) -> [TMDBRequest] {
        var matchingRequests: [TMDBRequest] = []
        for request in requests where request.path == path {
            matchingRequests.append(request)
        }
        return matchingRequests
    }
}

@MainActor
struct FilteredSearchTests {
    @Test func namesBecomeIdsInOneDiscoverRequest() async throws {
        let testTMDB = TestTMDB()
        testTMDB.nameAnswers = ["Keanu Reeves": keanuSearchJSON, "heist": heistSearchJSON]
        let filters = makeFilters(
            genreIds: [genreIdAction], people: ["Keanu Reeves"], keywords: ["heist"])

        let movies = try await searchMoviesByFilters(filters, fetch: testTMDB.fetch)

        let discoverRequests = testTMDB.sentRequests(to: tmdbPathDiscoverMovies)
        #expect(discoverRequests.count == 1)
        let expectedRequest = tmdbDiscoverRequest(
            filters, personIds: [keanuReevesId], keywordIds: [heistKeywordId])
        #expect(discoverRequests.first == expectedRequest)
        #expect(movies.count == 2)
    }

    @Test func looksUpEveryNameAtOnce() async throws {
        let testTMDB = TestTMDB()
        testTMDB.nameAnswers = [
            "Keanu Reeves": keanuSearchJSON,
            "Carrie-Anne Moss": #"{"results": [{"id": 530}]}"#,
            "heist": heistSearchJSON,
        ]
        let filters = makeFilters(
            people: ["Keanu Reeves", "Carrie-Anne Moss"], keywords: ["heist"])

        _ = try await searchMoviesByFilters(filters, fetch: testTMDB.fetch)

        #expect(testTMDB.sentRequests(to: tmdbPathSearchPeople).count == 2)
        #expect(testTMDB.sentRequests(to: tmdbPathSearchKeywords).count == 1)
        #expect(testTMDB.requests.last?.path == tmdbPathDiscoverMovies)
        let discoverRequest = try #require(testTMDB.sentRequests(to: tmdbPathDiscoverMovies).first)
        #expect(parameterValue(discoverRequest, "with_people") == "6384,530")
    }

    @Test func unknownPersonFindsNothing() async throws {
        let testTMDB = TestTMDB()
        let filters = makeFilters(genreIds: [genreIdComedy], people: ["Nobody Known"])

        let movies = try await searchMoviesByFilters(filters, fetch: testTMDB.fetch)

        #expect(movies.isEmpty)
        #expect(testTMDB.sentRequests(to: tmdbPathDiscoverMovies).isEmpty)
    }

    @Test func onlyUnknownKeywordsFindNothing() async throws {
        let testTMDB = TestTMDB()

        let movies = try await searchMoviesByFilters(
            makeFilters(keywords: ["zzz"]), fetch: testTMDB.fetch)

        #expect(movies.isEmpty)
        #expect(testTMDB.sentRequests(to: tmdbPathDiscoverMovies).isEmpty)
    }

    @Test func unknownKeywordNextToGenreStillSearches() async throws {
        let testTMDB = TestTMDB()
        let filters = makeFilters(genreIds: [genreIdAction], keywords: ["zzz"])

        let movies = try await searchMoviesByFilters(filters, fetch: testTMDB.fetch)

        let discoverRequest = try #require(testTMDB.sentRequests(to: tmdbPathDiscoverMovies).first)
        #expect(parameterValue(discoverRequest, "with_keywords") == nil)
        #expect(parameterValue(discoverRequest, "with_genres") == String(genreIdAction))
        #expect(movies.count == 2)
    }

    @Test func titleSearchKeepsYearsAndGenres() async throws {
        let testTMDB = TestTMDB()
        let filters = makeFilters(
            genreIds: [genreIdAction], fromYear: 1990, toYear: 1995, title: "Speed")

        let movies = try await searchMoviesByFilters(filters, fetch: testTMDB.fetch)

        #expect(testTMDB.requests.count == 1)
        #expect(testTMDB.requests.first?.path == tmdbSearchPath)
        #expect(testTMDB.requests.first?.parameters.first?.value == "Speed")
        #expect(movies.map(\.title) == ["Speed"])
    }
}

@MainActor
struct MoviesMatchingFiltersTests {
    @Test func withoutGenresAndYearsAllMatch() {
        #expect(moviesMatchingFilters(testMovies, noMovieFilters) == testMovies)
    }

    @Test func anyOfTheGenresMatches() {
        let filters = makeFilters(genreIds: [genreIdAnimation, genreIdRomance])

        let titles = moviesMatchingFilters(testMovies, filters).map(\.title)

        #expect(titles == ["Spirited Away", "Titanic"])
    }

    @Test func movieWithoutYearDoesNotMatchYears() {
        let filters = makeFilters(fromYear: 1990)

        #expect(moviesMatchingFilters([makeMovie(releaseDate: "")], filters).isEmpty)
        #expect(moviesMatchingFilters([makeMovie(releaseDate: "")], noMovieFilters).count == 1)
    }

    @Test func yearsIncludeBothEnds() {
        let filters = makeFilters(fromYear: 1994, toYear: 1999)

        let titles = moviesMatchingFilters(testMovies, filters).map(\.title)

        #expect(titles == ["The Matrix", "Pulp Fiction", "Titanic"])
    }
}
