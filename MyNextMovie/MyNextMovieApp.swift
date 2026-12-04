import SwiftData
import SwiftUI

@main
struct MyNextMovieApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(for: storedModelTypes)
    }
}

/// Has the SwiftData context and wraps with it the functions that need it:
/// the TMDB cache and the sync. View models get plain function types.
private struct RootView: View {
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        AppTabs(
            account: makeAccountViewModel(),
            loadMovies: loadPopularMoviesWithCache,
            loadDetails: loadDetailsWithCache
        )
    }

    private func makeAccountViewModel() -> AccountViewModel {
        let viewModel = AccountViewModel(
            account: supabaseAccountService,
            syncSavedMovies: syncWithAccount,
            clearSavedMovies: clearDevice
        )
        #if DEBUG
            viewModel.email = testAccountEmail
            viewModel.password = testAccountPassword
        #endif
        return viewModel
    }

    /// Has the type `MovieLoader`.
    private func loadPopularMoviesWithCache() async throws -> [Movie] {
        return try await loadPopularMovies(cache: modelContext)
    }

    /// Has the type `MovieDetailsLoader`.
    private func loadDetailsWithCache(movieId: Int) async throws -> MovieDetails {
        return try await loadTMDBMovieDetails(movieId: movieId, cache: modelContext)
    }

    private func syncWithAccount() async throws {
        try await syncSavedMovies(modelContext, cloud: supabaseSavedMoviesCloud)
    }

    private func clearDevice() {
        clearSavedMovies(modelContext)
    }
}

/// The sign in screen, or the tabs once the user is signed in.
private struct AppTabs: View {
    @State private var account: AccountViewModel
    @Environment(\.scenePhase) private var scenePhase
    @Query(filter: #Predicate<SavedMovie> { savedMovie in !savedMovie.isInCloud })
    private var moviesNotInCloud: [SavedMovie]
    @Query private var removedMovies: [RemovedSavedMovie]

    private let loadMovies: MovieLoader
    private let loadDetails: MovieDetailsLoader

    init(
        account: AccountViewModel,
        loadMovies: @escaping MovieLoader,
        loadDetails: @escaping MovieDetailsLoader
    ) {
        _account = State(initialValue: account)
        self.loadMovies = loadMovies
        self.loadDetails = loadDetails
    }

    var body: some View {
        if account.isSignedIn {
            tabs
        } else {
            SignInView(viewModel: account)
        }
    }

    private var tabs: some View {
        TabView {
            Tab("Movies", systemImage: symbolNameMovies) {
                movieList
            }
            Tab("Saved", systemImage: symbolNameSaved) {
                SavedMoviesView(loadDetails: loadDetails)
            }
            Tab("Cinemas", systemImage: symbolNameCinema) {
                cinemaMap
            }
            Tab("Account", systemImage: symbolNameAccount) {
                AccountView(viewModel: account)
            }
            Tab("Search", systemImage: symbolNameSearch, role: .search) {
                search
            }
        }
        .task { await account.syncSavedMovies() }
        .onChange(of: scenePhase, syncWhenActive)
        .onChange(of: unsentChangeCount, syncWhenMoreChanges)
    }

    private var movieList: some View {
        MovieListView(
            viewModel: MovieListViewModel(loadMovies: loadMovies),
            loadDetails: loadDetails
        )
    }

    private var cinemaMap: some View {
        let viewModel = CinemaMapViewModel(
            cinemas: wroclawCinemas,
            findUserLocation: findUserLocation,
            lastKnownLocation: lastKnownUserLocation
        )
        return CinemaMapView(viewModel: viewModel, findRoute: findMapKitRoute, placement: .tab)
    }

    private var search: some View {
        let viewModel = SearchViewModel(searchMovies: searchTMDBMovies)
        let wishViewModel = WishSearchViewModel(
            parseWish: chosenWishParser(),
            searchByFilters: searchTMDBMoviesByFilters,
            searchByText: searchTMDBMovies
        )
        return SearchView(
            viewModel: viewModel,
            wishViewModel: wishViewModel,
            loadDetails: loadDetails
        )
    }

    /// Saved movies the account does not have yet, and removals it does not know of.
    private var unsentChangeCount: Int {
        return moviesNotInCloud.count + removedMovies.count
    }

    private func syncWhenActive(_ oldPhase: ScenePhase, _ newPhase: ScenePhase) {
        if newPhase == .active {
            startSync()
        }
    }

    /// A save or a removal raises the count. A drop is the result of a sync, which needs no other.
    private func syncWhenMoreChanges(_ oldCount: Int, _ newCount: Int) {
        if newCount > oldCount {
            startSync()
        }
    }

    private func startSync() {
        Task { await account.syncSavedMovies() }
    }
}
