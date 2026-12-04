import SwiftData
import SwiftUI

/// How long to wait after the last keystroke before searching.
private let searchDelayAfterTyping = Duration.milliseconds(300)

private let searchInputKeySeparator = "|"

struct SearchView: View {
    @State private var viewModel: SearchViewModel
    @State private var wishViewModel: WishSearchViewModel
    @State private var isShowingAIResults = false
    @Environment(\.modelContext) private var modelContext
    private let loadDetails: MovieDetailsLoader

    init(
        viewModel: SearchViewModel,
        wishViewModel: WishSearchViewModel,
        loadDetails: @escaping MovieDetailsLoader
    ) {
        _viewModel = State(initialValue: viewModel)
        _wishViewModel = State(initialValue: wishViewModel)
        self.loadDetails = loadDetails
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                genreFilter
                aiLine
                content.frame(maxHeight: .infinity)
            }
            .navigationTitle("Search")
            .searchable(text: $viewModel.query, prompt: "Title, keyword or a wish")
            .onSubmit(of: .search, askAI)
            .onChange(of: viewModel.query) {
                isShowingAIResults = false
            }
            .onChange(of: viewModel.selectedGenreId) {
                isShowingAIResults = false
            }
            .navigationDestination(for: Movie.self, destination: movieDetail)
            .task(id: searchInputKey(viewModel.query, viewModel.selectedGenreId)) {
                await searchAfterPause()
            }
        }
    }

    private func movieDetail(_ movie: Movie) -> some View {
        MovieDetailView(movie: movie, loadDetails: loadDetails)
    }

    private var genreFilter: some View {
        GenreFilter(selectedGenreId: viewModel.selectedGenreId, toggleGenre: viewModel.toggleGenre)
    }

    /// The "Ask AI" button while there is text, and the filters of the model once it answers.
    @ViewBuilder
    private var aiLine: some View {
        if isShowingAIResults {
            AIFiltersLine(wishViewModel: wishViewModel)
        } else if hasQuery {
            Button(action: askAI) {
                Label("Ask AI", systemImage: symbolNameWish)
            }
            .buttonStyle(.bordered)
            .padding(.bottom, spacingSmall)
        }
    }

    @ViewBuilder
    private var content: some View {
        if isShowingAIResults {
            wishResults
        } else {
            plainResults
        }
    }

    @ViewBuilder
    private var plainResults: some View {
        switch viewModel.state {
        case .idle:
            SearchStartView(selectQuery: selectQuery)
        case .loading:
            ProgressView()
        case .loaded:
            SearchResults(movies: viewModel.movies, query: viewModel.query)
        case .failed:
            ErrorView(title: "Search failed", message: viewModel.errorMessage) {
                Task { await viewModel.search() }
            }
        }
    }

    @ViewBuilder
    private var wishResults: some View {
        switch wishViewModel.state {
        case .idle, .loading:
            ProgressView()
        case .loaded:
            SearchResults(movies: wishViewModel.movies, query: wishViewModel.wish)
        case .failed:
            ErrorView(title: "Search failed", message: wishViewModel.errorMessage) {
                Task { await wishViewModel.search() }
            }
        }
    }

    private var hasQuery: Bool {
        return !viewModel.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The button and the Search key both search with the model.
    /// The search is remembered in the history only then, not after every letter.
    private func askAI() {
        if !hasQuery {
            return
        }
        recordSearch(modelContext, query: viewModel.query, now: Date.now)
        wishViewModel.wish = String(viewModel.query.prefix(maxWishLength))
        isShowingAIResults = true
        Task { await wishViewModel.search() }
    }

    /// A tapped entry of the history goes into the search field and back to the top.
    private func selectQuery(_ query: String) {
        viewModel.query = query
        recordSearch(modelContext, query: query, now: Date.now)
    }

    /// Waits until the user stops typing. Every keystroke cancels the previous wait.
    private func searchAfterPause() async {
        try? await Task.sleep(for: searchDelayAfterTyping)
        if Task.isCancelled {
            return
        }
        await viewModel.search()
    }
}

/// Changes whenever the search input changes, which restarts the search task.
private func searchInputKey(_ query: String, _ selectedGenreId: Int) -> String {
    return String(selectedGenreId) + searchInputKeySeparator + query
}

/// A gray line with the filters of the model, or why the sentence was searched as a title.
private struct AIFiltersLine: View {
    let wishViewModel: WishSearchViewModel

    var body: some View {
        Label(text, systemImage: symbolNameWish)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal)
            .padding(.vertical, spacingSmall)
            .background(Color(.secondarySystemBackground))
    }

    private var text: String {
        if wishViewModel.state == .loading {
            return "Asking AI..."
        }
        if wishViewModel.isPlainSearch {
            return "Searched as a title. " + wishViewModel.plainSearchReason
        }
        return filtersSummary(wishViewModel.filters)
    }
}

/// Before the first search: the recent searches, or a hint when there are none.
private struct SearchStartView: View {
    let selectQuery: (String) -> Void

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \SearchHistoryEntry.searchedAt, order: .reverse)
    private var searchHistory: [SearchHistoryEntry]

    @ViewBuilder
    var body: some View {
        if searchHistory.isEmpty {
            ContentUnavailableView(
                "Find a movie",
                systemImage: symbolNameSearch,
                description: Text("Search by title or keyword, pick a genre, or ask AI.")
            )
        } else {
            List {
                historySection
            }
            .listStyle(.plain)
        }
    }

    private var historySection: some View {
        Section {
            historyRows
        } header: {
            historyHeader
        }
    }

    private var historyRows: some View {
        ForEach(searchHistory.prefix(maxSearchHistoryCount)) { entry in
            Button {
                selectQuery(entry.query)
            } label: {
                Label(entry.query, systemImage: symbolNameSearchHistory)
            }
        }
    }

    private var historyHeader: some View {
        HStack {
            Text("Recent Searches")
            Spacer()
            Button("Clear") {
                clearSearchHistory(modelContext)
            }
        }
    }
}

/// Every genre from `genreTable` as a chip in one row that scrolls sideways.
/// Tapping a chip selects its genre, tapping it again clears the selection.
private struct GenreFilter: View {
    let selectedGenreId: Int
    let toggleGenre: (Int) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            chips
        }
    }

    private var chips: some View {
        HStack(spacing: spacingSmall) {
            ForEach(genreTable) { genre in
                genreFilterChip(genre.id)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, spacingSmall)
    }

    private func genreFilterChip(_ genreId: Int) -> some View {
        Button {
            toggleGenre(genreId)
        } label: {
            GenreChip(genreId: genreId, isSelected: genreId == selectedGenreId)
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    SearchView(
        viewModel: SearchViewModel(searchMovies: searchTMDBMovies),
        wishViewModel: WishSearchViewModel(
            parseWish: chosenWishParser(),
            searchByFilters: searchTMDBMoviesByFilters,
            searchByText: searchTMDBMovies
        ),
        loadDetails: fetchMovieDetails
    )
    .modelContainer(for: storedModelTypes, inMemory: true)
}
