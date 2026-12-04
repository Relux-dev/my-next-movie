import Foundation
import SwiftData

// TMDB API address parts.
// See https://developer.themoviedb.org/reference/intro/getting-started
let tmdbScheme = "https"
let tmdbHost = "api.themoviedb.org"
let tmdbPopularPath = "/3/movie/popular"
let tmdbSearchPath = "/3/search/movie"
let tmdbDiscoverPath = "/3/discover/movie"
/// Movie id goes after it: "/3/movie/603".
let tmdbMovieDetailsPathPrefix = "/3/movie/"

// Names of the query parameters.
let tmdbParameterAPIKey = "api_key"
let tmdbParameterQuery = "query"
let tmdbParameterWithGenres = "with_genres"
let tmdbParameterAppendToResponse = "append_to_response"
let tmdbParameterWithPeople = "with_people"
let tmdbParameterWithKeywords = "with_keywords"
let tmdbParameterReleasedFrom = "primary_release_date.gte"
let tmdbParameterReleasedUntil = "primary_release_date.lte"

// Paths of the AI search.
let tmdbPathDiscoverMovies = "/3/discover/movie"
let tmdbPathSearchPeople = "/3/search/person"
let tmdbPathSearchKeywords = "/3/search/keyword"

/// Stands for "TMDB found nothing" when a name is turned into an id.
let noTMDBId = 0

/// `|` in a TMDB parameter means any of the ids, `,` means every one of them.
let tmdbAnyOfSeparator = "|"
let tmdbEveryOfSeparator = ","
let firstDayOfYear = "-01-01"
let lastDayOfYear = "-12-31"

// Keys of the responses saved on the device.
let cacheKeyPopular = "popular"
/// Movie id goes after it: "movie/603".
let cacheKeyMovieDetailsPrefix = "movie/"

/// Parts that the details request adds to the movie, in one response.
let tmdbDetailsAppendedParts = "credits,videos,release_dates,watch/providers,recommendations"

let httpStatusOK = 200
let httpStatusUnauthorized = 401

let missingAPIKeyMessage = "Missing TMDB API key. Add it to Config/Secrets.xcconfig."
let unauthorizedMessage = "TMDB rejected the API key. Check it in Config/Secrets.xcconfig."
let invalidAddressMessage = "Could not build the TMDB address."
let unexpectedResponseMessage = "TMDB sent an unexpected response."

/// A TMDB request as a struct, so tests can check it without the network.
nonisolated struct TMDBRequest: Equatable {
    let path: String
    let parameters: [URLQueryItem]
}

/// Any function that sends a TMDB request and returns the response body.
typealias TMDBFetch =
    @MainActor (_ request: TMDBRequest) async throws -> Data

/// One result of `/search/person` or `/search/keyword`, only its id is needed.
nonisolated struct TMDBIdResult: Decodable {
    let id: Int
}

nonisolated struct TMDBIdPage: Decodable {
    let results: [TMDBIdResult]
}

/// One page of a TMDB movie list.
nonisolated struct TMDBMoviePage: Decodable {
    let results: [Movie]
}

/// A TMDB error with a message for the user.
/// `error.localizedDescription` gives the message, so view models show it as it is.
nonisolated struct TMDBError: LocalizedError {
    let message: String

    var errorDescription: String? {
        return message
    }
}

/// TMDB address with `api_key` as the first parameter, then `parameters`.
func tmdbURL(path: String, parameters: [URLQueryItem], apiKey: String) -> URL? {
    var components = URLComponents()
    components.scheme = tmdbScheme
    components.host = tmdbHost
    components.path = path
    components.queryItems = [URLQueryItem(name: tmdbParameterAPIKey, value: apiKey)] + parameters
    return components.url
}

func tmdbPopularURL(apiKey: String) -> URL? {
    return tmdbURL(path: tmdbPopularPath, parameters: [], apiKey: apiKey)
}

/// With text: `/search/movie` with `query`. Without text: `/discover/movie` with `with_genres`.
/// `/search/movie` cannot filter by genre, so `searchTMDBMovies` filters its results.
func tmdbSearchURL(query: String, genreId: Int, apiKey: String) -> URL? {
    if query.isEmpty {
        let genreParameter = URLQueryItem(name: tmdbParameterWithGenres, value: String(genreId))
        return tmdbURL(path: tmdbDiscoverPath, parameters: [genreParameter], apiKey: apiKey)
    }
    let queryParameter = URLQueryItem(name: tmdbParameterQuery, value: query)
    return tmdbURL(path: tmdbSearchPath, parameters: [queryParameter], apiKey: apiKey)
}

func tmdbMovieDetailsURL(movieId: Int, apiKey: String) -> URL? {
    let appendParameter = URLQueryItem(
        name: tmdbParameterAppendToResponse,
        value: tmdbDetailsAppendedParts
    )
    let path = tmdbMovieDetailsPathPrefix + String(movieId)
    return tmdbURL(path: path, parameters: [appendParameter], apiKey: apiKey)
}

/// TMDB JSON keys are snake_case, Swift properties camelCase.
private func makeTMDBDecoder() -> JSONDecoder {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return decoder
}

func decodeTMDBMovies(_ data: Data) throws -> [Movie] {
    let moviePage = try makeTMDBDecoder().decode(TMDBMoviePage.self, from: data)
    return moviePage.results
}

func decodeTMDBMovieDetails(_ data: Data) throws -> MovieDetails {
    return try makeTMDBDecoder().decode(MovieDetails.self, from: data)
}

/// `URLSession` does not throw for error status codes, so this checks them.
func checkTMDBResponse(_ response: URLResponse) throws {
    guard let httpResponse = response as? HTTPURLResponse else {
        throw TMDBError(message: unexpectedResponseMessage)
    }
    if httpResponse.statusCode == httpStatusUnauthorized {
        throw TMDBError(message: unauthorizedMessage)
    }
    if httpResponse.statusCode != httpStatusOK {
        throw TMDBError(message: "TMDB responded with status \(httpResponse.statusCode).")
    }
}

/// Has the type `MovieLoader`.
func fetchPopularMovies() async throws -> [Movie] {
    let apiKey = try requireTMDBAPIKey()
    let data = try await fetchTMDBData(tmdbPopularURL(apiKey: apiKey))
    return try decodeTMDBMovies(data)
}

/// Has the type `MovieSearch`.
func searchTMDBMovies(query: String, genreId: Int) async throws -> [Movie] {
    let apiKey = try requireTMDBAPIKey()
    let trimmedQuery = query.trimmingCharacters(in: .whitespaces)
    let address = tmdbSearchURL(query: trimmedQuery, genreId: genreId, apiKey: apiKey)
    let foundMovies = try decodeTMDBMovies(try await fetchTMDBData(address))
    return filterMovies(foundMovies, query: "", genreId: genreId)
}

/// Has the type `MovieDetailsLoader`.
func fetchMovieDetails(movieId: Int) async throws -> MovieDetails {
    let apiKey = try requireTMDBAPIKey()
    let address = tmdbMovieDetailsURL(movieId: movieId, apiKey: apiKey)
    return try decodeTMDBMovieDetails(try await fetchTMDBData(address))
}

/// Has the type `MovieLoader` once the app gives it the context.
/// The response is saved, so the list shows without the network.
func loadPopularMovies(cache: ModelContext) async throws -> [Movie] {
    let data = try await fetchWithCacheFallback(cache, key: cacheKeyPopular) {
        let apiKey = try requireTMDBAPIKey()
        return try await fetchTMDBData(tmdbPopularURL(apiKey: apiKey))
    }
    return try decodeTMDBMovies(data)
}

/// Has the type `MovieDetailsLoader` once the app gives it the context.
func loadTMDBMovieDetails(movieId: Int, cache: ModelContext) async throws -> MovieDetails {
    let cacheKey = cacheKeyMovieDetailsPrefix + String(movieId)
    let data = try await fetchWithCacheFallback(cache, key: cacheKey) {
        let apiKey = try requireTMDBAPIKey()
        return try await fetchTMDBData(tmdbMovieDetailsURL(movieId: movieId, apiKey: apiKey))
    }
    return try decodeTMDBMovieDetails(data)
}

// MARK: - AI search

/// Has the type `TMDBFetch`.
func fetchTMDBRequest(_ request: TMDBRequest) async throws -> Data {
    let apiKey = try requireTMDBAPIKey()
    let address = tmdbURL(path: request.path, parameters: request.parameters, apiKey: apiKey)
    return try await fetchTMDBData(address)
}

/// Has the type `FilteredMovieSearch`.
func searchTMDBMoviesByFilters(_ filters: MovieFilters) async throws -> [Movie] {
    return try await searchMoviesByFilters(filters, fetch: fetchTMDBRequest)
}

/// With a title: `/search/movie`, then only the movies matching the genres and years.
/// Without one: names of people and keywords become ids, all at once,
/// then one `/discover/movie` request. An unknown person finds nothing,
/// and so do filters of which nothing is left, because `/discover/movie`
/// without filters returns the popular movies.
func searchMoviesByFilters(_ filters: MovieFilters, fetch: @escaping TMDBFetch) async throws
    -> [Movie]
{
    if !filters.title.isEmpty {
        let titleRequest = tmdbNameSearchRequest(path: tmdbSearchPath, name: filters.title)
        let foundMovies = try decodeTMDBMovies(try await fetch(titleRequest))
        return moviesMatchingFilters(foundMovies, filters)
    }
    async let personIds = lookUpTMDBIds(filters.people, path: tmdbPathSearchPeople, fetch: fetch)
    async let keywordIds = lookUpTMDBIds(
        filters.keywords, path: tmdbPathSearchKeywords, fetch: fetch)
    let foundPersonIds = try await personIds
    let foundKeywordIds = try await keywordIds
    if foundPersonIds.contains(noTMDBId) {
        return []
    }
    let knownKeywordIds = foundKeywordIds.filter { keywordId in keywordId != noTMDBId }
    let hasYears = filters.fromYear != noYear || filters.toYear != noYear
    if filters.genreIds.isEmpty && foundPersonIds.isEmpty && knownKeywordIds.isEmpty && !hasYears {
        return []
    }
    let discoverRequest = tmdbDiscoverRequest(
        filters, personIds: foundPersonIds, keywordIds: knownKeywordIds)
    return try decodeTMDBMovies(try await fetch(discoverRequest))
}

/// `/discover/movie` with the filters. Any of the genres and keywords, every person.
func tmdbDiscoverRequest(_ filters: MovieFilters, personIds: [Int], keywordIds: [Int])
    -> TMDBRequest
{
    var parameters: [URLQueryItem] = []
    if !filters.genreIds.isEmpty {
        let genres = joinedIds(filters.genreIds, separator: tmdbAnyOfSeparator)
        parameters.append(URLQueryItem(name: tmdbParameterWithGenres, value: genres))
    }
    if !personIds.isEmpty {
        let people = joinedIds(personIds, separator: tmdbEveryOfSeparator)
        parameters.append(URLQueryItem(name: tmdbParameterWithPeople, value: people))
    }
    if !keywordIds.isEmpty {
        let keywords = joinedIds(keywordIds, separator: tmdbAnyOfSeparator)
        parameters.append(URLQueryItem(name: tmdbParameterWithKeywords, value: keywords))
    }
    if filters.fromYear != noYear {
        let firstDay = String(filters.fromYear) + firstDayOfYear
        parameters.append(URLQueryItem(name: tmdbParameterReleasedFrom, value: firstDay))
    }
    if filters.toYear != noYear {
        let lastDay = String(filters.toYear) + lastDayOfYear
        parameters.append(URLQueryItem(name: tmdbParameterReleasedUntil, value: lastDay))
    }
    return TMDBRequest(path: tmdbPathDiscoverMovies, parameters: parameters)
}

/// Searching a person, a keyword or a title by name.
func tmdbNameSearchRequest(path: String, name: String) -> TMDBRequest {
    let nameParameter = URLQueryItem(name: tmdbParameterQuery, value: name)
    return TMDBRequest(path: path, parameters: [nameParameter])
}

/// The id of the first result, the best match. `noTMDBId` when there are no results.
func decodeFirstTMDBId(_ data: Data) throws -> Int {
    let idPage = try makeTMDBDecoder().decode(TMDBIdPage.self, from: data)
    return idPage.results.first?.id ?? noTMDBId
}

/// Ids of the names in the same order, `noTMDBId` for a name TMDB does not know.
/// Every name is looked up at the same time.
private func lookUpTMDBIds(_ names: [String], path: String, fetch: @escaping TMDBFetch) async throws
    -> [Int]
{
    return try await withThrowingTaskGroup(of: (Int, Int).self) { group in
        for (position, name) in names.enumerated() {
            group.addTask {
                let foundId = try await lookUpTMDBId(name, path: path, fetch: fetch)
                return (position, foundId)
            }
        }
        var foundIds = Array(repeating: noTMDBId, count: names.count)
        for try await (position, foundId) in group {
            foundIds[position] = foundId
        }
        return foundIds
    }
}

private func lookUpTMDBId(_ name: String, path: String, fetch: TMDBFetch) async throws -> Int {
    let data = try await fetch(tmdbNameSearchRequest(path: path, name: name))
    return try decodeFirstTMDBId(data)
}

private func joinedIds(_ ids: [Int], separator: String) -> String {
    var idTexts: [String] = []
    for id in ids {
        idTexts.append(String(id))
    }
    return idTexts.joined(separator: separator)
}

private func requireTMDBAPIKey() throws -> String {
    let apiKey = tmdbAPIKey()
    if apiKey.isEmpty {
        throw TMDBError(message: missingAPIKeyMessage)
    }
    return apiKey
}

/// Sends a GET request, checks the status code and returns the response body.
private func fetchTMDBData(_ address: URL?) async throws -> Data {
    guard let address else {
        throw TMDBError(message: invalidAddressMessage)
    }
    let (data, response) = try await URLSession.shared.data(from: address)
    try checkTMDBResponse(response)
    return data
}
