import Foundation
import SwiftData

// SwiftData is the source for the screens, the account in Supabase is the copy in the cloud.
// The user may save or remove a movie during every `await`, so after each one
// the functions read the database again and carry only movie ids across it.

/// Makes the device and the account have the same movies, in three steps:
/// 1. movies removed on the device are removed from the account,
/// 2. movies from the account come to the device, movies gone from the account leave it,
/// 3. new movies from the device go to the account.
/// Throws when a request fails. Unsent changes stay marked and go with the next sync.
@MainActor
func syncSavedMovies(_ context: ModelContext, cloud: SavedMoviesCloud) async throws {
    try await sendRemovals(context, cloud: cloud)
    try await mergeAccountMovies(context, cloud: cloud)
    try await uploadNewMovies(context, cloud: cloud)
}

func cloudMovieFromSaved(_ savedMovie: SavedMovie) -> CloudSavedMovie {
    return CloudSavedMovie(
        id: savedMovie.movieId,
        title: savedMovie.title,
        overview: savedMovie.overview,
        releaseDate: savedMovie.releaseDate,
        posterPath: savedMovie.posterPath,
        voteAverage: savedMovie.voteAverage,
        genreIds: savedMovie.genreIds,
        savedAt: savedMovie.savedAt
    )
}

func movieFromCloud(_ cloudMovie: CloudSavedMovie) -> Movie {
    return Movie(
        id: cloudMovie.id,
        title: cloudMovie.title,
        overview: cloudMovie.overview,
        releaseDate: cloudMovie.releaseDate,
        posterPath: cloudMovie.posterPath,
        voteAverage: cloudMovie.voteAverage,
        genreIds: cloudMovie.genreIds
    )
}

/// Step 1: every `RemovedSavedMovie` is removed from the account, then the mark goes.
private func sendRemovals(_ context: ModelContext, cloud: SavedMoviesCloud) async throws {
    for movieId in removedMovieIds(context) {
        try await cloud.removeMovie(movieId)
        deleteRemovalMarks(context, movieId: movieId)
    }
}

/// Step 2: the account is the pattern for the device.
private func mergeAccountMovies(_ context: ModelContext, cloud: SavedMoviesCloud) async throws {
    let cloudMovies = try await cloud.fetchMovies()
    var cloudMovieIds: [Int] = []
    for cloudMovie in cloudMovies {
        cloudMovieIds.append(cloudMovie.id)
    }
    removeMoviesGoneFromAccount(context, cloudMovieIds: cloudMovieIds)
    let removedIds = removedMovieIds(context)
    for cloudMovie in cloudMovies where !removedIds.contains(cloudMovie.id) {
        addMovieFromAccount(context, cloudMovie)
    }
}

/// A movie the account had, but has no longer, was removed on another device.
private func removeMoviesGoneFromAccount(_ context: ModelContext, cloudMovieIds: [Int]) {
    for savedMovie in fetchAllSavedMovies(context) where savedMovie.isInCloud {
        if !cloudMovieIds.contains(savedMovie.movieId) {
            context.delete(savedMovie)
        }
    }
}

private func addMovieFromAccount(_ context: ModelContext, _ cloudMovie: CloudSavedMovie) {
    let savedCopies = fetchSavedMovies(context, movieId: cloudMovie.id)
    if savedCopies.isEmpty {
        let movie = movieFromCloud(cloudMovie)
        context.insert(SavedMovie(movie: movie, savedAt: cloudMovie.savedAt, isInCloud: true))
    }
    for savedMovie in savedCopies {
        savedMovie.isInCloud = true
    }
}

/// Step 3: every movie the account does not have yet goes in one request.
private func uploadNewMovies(_ context: ModelContext, cloud: SavedMoviesCloud) async throws {
    var cloudMovies: [CloudSavedMovie] = []
    for savedMovie in fetchAllSavedMovies(context) where !savedMovie.isInCloud {
        cloudMovies.append(cloudMovieFromSaved(savedMovie))
    }
    if cloudMovies.isEmpty {
        return
    }
    try await cloud.uploadMovies(cloudMovies)
    for cloudMovie in cloudMovies {
        markAsInCloud(context, movieId: cloudMovie.id)
    }
}

/// A movie removed while it was being sent gets a removal mark,
/// so it leaves the account too with the next sync.
private func markAsInCloud(_ context: ModelContext, movieId: Int) {
    let savedCopies = fetchSavedMovies(context, movieId: movieId)
    if savedCopies.isEmpty {
        insertRemovalMark(context, movieId: movieId)
    }
    for savedMovie in savedCopies {
        savedMovie.isInCloud = true
    }
}
