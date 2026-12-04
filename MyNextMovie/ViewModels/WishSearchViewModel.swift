import Foundation
import Observation

let noFiltersReason = "The AI found no filters in this sentence."

/// The "I'm in the mood for..." search. A class only because SwiftUI's @Observable requires one.
@Observable
final class WishSearchViewModel {
    var wish = ""
    private(set) var state = LoadState.idle
    private(set) var movies: [Movie] = []
    private(set) var errorMessage = ""
    private(set) var filters = noMovieFilters
    /// Why the sentence was searched as a plain title, empty after a search by filters.
    private(set) var plainSearchReason = ""

    private let parseWish: MovieWishParser
    private let searchByFilters: FilteredMovieSearch
    private let searchByText: MovieSearch
    private let currentYear: Int

    init(
        parseWish: @escaping MovieWishParser,
        searchByFilters: @escaping FilteredMovieSearch,
        searchByText: @escaping MovieSearch,
        currentYear: Int = yearOfToday()
    ) {
        self.parseWish = parseWish
        self.searchByFilters = searchByFilters
        self.searchByText = searchByText
        self.currentYear = currentYear
    }

    var isPlainSearch: Bool {
        return !plainSearchReason.isEmpty
    }

    var canSearch: Bool {
        return !trimmedWish.isEmpty && state != .loading
    }

    private var trimmedWish: String {
        return wish.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Asks the model for filters and searches by them.
    /// When the model fails or finds no filters, searches the sentence as a plain title.
    func search() async {
        let searchedWish = trimmedWish
        if searchedWish.isEmpty {
            return
        }
        state = .loading
        filters = noMovieFilters
        plainSearchReason = ""
        do {
            movies = try await findMovies(searchedWish)
            state = .loaded
        } catch {
            errorMessage = error.localizedDescription
            state = .failed
        }
    }

    private func findMovies(_ searchedWish: String) async throws -> [Movie] {
        do {
            let modelFilters = try await parseWish(searchedWish)
            filters = validatedFilters(modelFilters, currentYear: currentYear)
        } catch {
            plainSearchReason = error.localizedDescription
            return try await searchByText(searchedWish, noGenreId)
        }
        if !hasAnyFilter(filters) {
            plainSearchReason = noFiltersReason
            return try await searchByText(searchedWish, noGenreId)
        }
        return try await searchByFilters(filters)
    }
}
