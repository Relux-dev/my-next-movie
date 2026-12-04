import SwiftData
import SwiftUI

/// The Saved tab: the watch later list, the newest movie first.
struct SavedMoviesView: View {
    @Query(sort: \SavedMovie.savedAt, order: .reverse) private var savedMovies: [SavedMovie]
    private let loadDetails: MovieDetailsLoader

    init(loadDetails: @escaping MovieDetailsLoader) {
        self.loadDetails = loadDetails
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Saved")
                .navigationDestination(for: Movie.self, destination: movieDetail)
        }
    }

    private func movieDetail(_ movie: Movie) -> some View {
        MovieDetailView(movie: movie, loadDetails: loadDetails)
    }

    @ViewBuilder
    private var content: some View {
        if savedMovies.isEmpty {
            ContentUnavailableView(
                "No saved movies",
                systemImage: symbolNameSaved,
                description: Text("Save a movie with the bookmark on its details screen.")
            )
        } else {
            MovieGrid(title: "Watch Later", movies: moviesFromSaved(savedMovies))
        }
    }
}

/// The bookmark on the details screen. Filled when the movie is saved.
struct SaveMovieButton: View {
    let movie: Movie

    @Environment(\.modelContext) private var modelContext
    @Query private var savedCopies: [SavedMovie]

    init(movie: Movie) {
        self.movie = movie
        let movieId = movie.id
        _savedCopies = Query(filter: #Predicate { savedMovie in savedMovie.movieId == movieId })
    }

    var body: some View {
        Button {
            toggleSavedMovie(modelContext, movie, now: Date.now)
        } label: {
            Label(title, systemImage: symbolName)
        }
    }

    private var isSaved: Bool {
        return !savedCopies.isEmpty
    }

    private var title: String {
        return isSaved ? "Remove from Saved" : "Save"
    }

    private var symbolName: String {
        return isSaved ? symbolNameSavedFill : symbolNameSaved
    }
}

#Preview {
    SavedMoviesView(loadDetails: fetchMovieDetails)
        .modelContainer(for: storedModelTypes, inMemory: true)
}
