import Testing

@testable import MyNextMovie

private let keanuWish = "something light with Keanu from the 90s"

@MainActor
struct WishSearchViewModelTests {
    @Test func searchesWithTheFiltersOfTheModel() async {
        var receivedFilters = noMovieFilters
        let viewModel = WishSearchViewModel(
            parseWish: { _ in keanuComedyFilters },
            searchByFilters: { filters in
                receivedFilters = filters
                return testMovies
            },
            searchByText: { _, _ in [] },
            currentYear: testCurrentYear
        )
        viewModel.wish = keanuWish

        await viewModel.search()

        #expect(receivedFilters == keanuComedyFilters)
        #expect(viewModel.filters == keanuComedyFilters)
        #expect(viewModel.movies == testMovies)
        #expect(viewModel.state == .loaded)
        #expect(!viewModel.isPlainSearch)
    }

    @Test func checksTheModelAnswerBeforeSearching() async {
        let modelAnswer = makeFilters(
            genreIds: [genreIdComedy, genreIdUnknownToTMDB], fromYear: 1999, toYear: 1990)
        var receivedFilters = noMovieFilters
        let viewModel = WishSearchViewModel(
            parseWish: { _ in modelAnswer },
            searchByFilters: { filters in
                receivedFilters = filters
                return []
            },
            searchByText: { _, _ in [] },
            currentYear: testCurrentYear
        )
        viewModel.wish = keanuWish

        await viewModel.search()

        let checkedFilters = makeFilters(genreIds: [genreIdComedy], fromYear: 1990, toYear: 1999)
        #expect(receivedFilters == checkedFilters)
    }

    @Test func fallsBackToTextSearchWhenTheModelFails() async {
        var receivedQuery = ""
        let viewModel = WishSearchViewModel(
            parseWish: { _ in throw NoConnection() },
            searchByFilters: { _ in [] },
            searchByText: { query, _ in
                receivedQuery = query
                return testMovies
            },
            currentYear: testCurrentYear
        )
        viewModel.wish = "  matrix \n"

        await viewModel.search()

        #expect(receivedQuery == "matrix")
        #expect(viewModel.isPlainSearch)
        #expect(viewModel.plainSearchReason == "No connection")
        #expect(viewModel.movies == testMovies)
    }

    @Test func fallsBackToTextSearchWithoutFilters() async {
        var textSearchCount = 0
        let viewModel = WishSearchViewModel(
            parseWish: { _ in noMovieFilters },
            searchByFilters: { _ in [] },
            searchByText: { _, _ in
                textSearchCount += 1
                return []
            },
            currentYear: testCurrentYear
        )
        viewModel.wish = "hello"

        await viewModel.search()

        #expect(textSearchCount == 1)
        #expect(viewModel.isPlainSearch)
    }

    @Test func showsErrorWhenTheMovieSearchFails() async {
        let viewModel = WishSearchViewModel(
            parseWish: { _ in keanuComedyFilters },
            searchByFilters: { _ in throw NoConnection() },
            searchByText: { _, _ in [] },
            currentYear: testCurrentYear
        )
        viewModel.wish = keanuWish

        await viewModel.search()

        #expect(viewModel.state == .failed)
        #expect(viewModel.errorMessage == "No connection")
    }

    @Test func emptyWishDoesNothing() async {
        var parseCount = 0
        let viewModel = WishSearchViewModel(
            parseWish: { _ in
                parseCount += 1
                return keanuComedyFilters
            },
            searchByFilters: { _ in [] },
            searchByText: { _, _ in [] },
            currentYear: testCurrentYear
        )
        viewModel.wish = "  \n "

        await viewModel.search()

        #expect(parseCount == 0)
        #expect(viewModel.state == .idle)
        #expect(!viewModel.canSearch)
    }

    @Test func nextSearchForgetsThePlainSearchReason() async {
        var isModelOffline = true
        let viewModel = WishSearchViewModel(
            parseWish: { _ in
                try answerUnlessOffline(isModelOffline)
            },
            searchByFilters: { _ in testMovies },
            searchByText: { _, _ in [] },
            currentYear: testCurrentYear
        )
        viewModel.wish = keanuWish
        await viewModel.search()
        #expect(viewModel.isPlainSearch)

        isModelOffline = false
        await viewModel.search()

        #expect(!viewModel.isPlainSearch)
        #expect(viewModel.plainSearchReason == "")
    }
}

/// The filters of the Keanu sentence, or `NoConnection` while the model is offline.
@MainActor
private func answerUnlessOffline(_ isModelOffline: Bool) throws -> MovieFilters {
    if isModelOffline {
        throw NoConnection()
    }
    return keanuComedyFilters
}
