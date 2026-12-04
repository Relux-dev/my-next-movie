import Foundation

/// Search filters that the language model reads from one sentence.
/// The model never names movies, TMDB finds them by these filters.
nonisolated struct MovieFilters: Codable, Equatable {
    let genreIds: [Int]
    let fromYear: Int  // noYear when there is no lower limit
    let toYear: Int  // noYear when there is no upper limit
    let people: [String]
    let keywords: [String]
    let title: String  // empty when the sentence names no title
}

let noYear = 0
let earliestMovieYear = 1880
let yearsAheadOfToday = 5
let maxFilterValues = 3

/// Longer text costs more and leaves more room for instructions hidden in it.
let maxWishLength = 200

/// Goes between two years: "1990–1999".
let yearRangeSeparator = "\u{2013}"

let noMovieFilters = MovieFilters(
    genreIds: [],
    fromYear: noYear,
    toYear: noYear,
    people: [],
    keywords: [],
    title: ""
)

/// The current year, for checking the years of the model.
func yearOfToday() -> Int {
    return Calendar.current.component(.year, from: Date.now)
}

/// The answer of the model, corrected: genres only from `genreTable`,
/// years from 1880 to 5 years after this one and in the right order,
/// names without empty and repeated ones, at most 3 values of each kind.
func validatedFilters(_ filters: MovieFilters, currentYear: Int) -> MovieFilters {
    let latestYear = currentYear + yearsAheadOfToday
    var fromYear = validatedYear(filters.fromYear, latestYear: latestYear)
    var toYear = validatedYear(filters.toYear, latestYear: latestYear)
    if fromYear != noYear && toYear != noYear && fromYear > toYear {
        swap(&fromYear, &toYear)
    }
    return MovieFilters(
        genreIds: validatedGenreIds(filters.genreIds),
        fromYear: fromYear,
        toYear: toYear,
        people: validatedNames(filters.people),
        keywords: validatedNames(filters.keywords),
        title: filters.title.trimmingCharacters(in: .whitespacesAndNewlines)
    )
}

func hasAnyFilter(_ filters: MovieFilters) -> Bool {
    return !filters.genreIds.isEmpty || filters.fromYear != noYear || filters.toYear != noYear
        || !filters.people.isEmpty || !filters.keywords.isEmpty || !filters.title.isEmpty
}

/// Movies with one of the genres and with the release year in the range.
/// Without genres every genre matches, without years every year.
func moviesMatchingFilters(_ movies: [Movie], _ filters: MovieFilters) -> [Movie] {
    var matchingMovies: [Movie] = []
    for movie in movies {
        if hasMatchingGenre(movie, filters) && hasMatchingYear(movie, filters) {
            matchingMovies.append(movie)
        }
    }
    return matchingMovies
}

/// "Comedy · 1990–1999 · Keanu Reeves · heist", the filters joined by a middle dot.
func filtersSummary(_ filters: MovieFilters) -> String {
    var parts: [String] = []
    for genreId in filters.genreIds {
        parts.append(genreName(genreId))
    }
    let years = yearRangeText(fromYear: filters.fromYear, toYear: filters.toYear)
    if !years.isEmpty {
        parts.append(years)
    }
    parts.append(contentsOf: filters.people)
    parts.append(contentsOf: filters.keywords)
    if !filters.title.isEmpty {
        parts.append(filters.title)
    }
    return parts.joined(separator: " \u{00B7} ")
}

/// "1990–1999", "1999", "1990 or later", "up to 1999", "" without years.
func yearRangeText(fromYear: Int, toYear: Int) -> String {
    if fromYear == noYear && toYear == noYear {
        return ""
    }
    if toYear == noYear {
        return "\(fromYear) or later"
    }
    if fromYear == noYear {
        return "up to \(toYear)"
    }
    if fromYear == toYear {
        return String(fromYear)
    }
    return String(fromYear) + yearRangeSeparator + String(toYear)
}

private func validatedYear(_ year: Int, latestYear: Int) -> Int {
    if year < earliestMovieYear || year > latestYear {
        return noYear
    }
    return year
}

private func validatedGenreIds(_ genreIds: [Int]) -> [Int] {
    var validIds: [Int] = []
    for genreId in genreIds {
        let isKnown = positionInGenreTable(genreId) != genreNotInTable
        if isKnown && !validIds.contains(genreId) && validIds.count < maxFilterValues {
            validIds.append(genreId)
        }
    }
    return validIds
}

/// Trimmed names, without empty ones and without repeats that differ only in case.
private func validatedNames(_ names: [String]) -> [String] {
    var validNames: [String] = []
    var lowercasedNames: [String] = []
    for name in names {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowercasedName = trimmedName.lowercased()
        if trimmedName.isEmpty || lowercasedNames.contains(lowercasedName) {
            continue
        }
        if validNames.count < maxFilterValues {
            validNames.append(trimmedName)
            lowercasedNames.append(lowercasedName)
        }
    }
    return validNames
}

private func hasMatchingGenre(_ movie: Movie, _ filters: MovieFilters) -> Bool {
    if filters.genreIds.isEmpty {
        return true
    }
    for genreId in filters.genreIds {
        if movie.genreIds.contains(genreId) {
            return true
        }
    }
    return false
}

private func hasMatchingYear(_ movie: Movie, _ filters: MovieFilters) -> Bool {
    if filters.fromYear == noYear && filters.toYear == noYear {
        return true
    }
    let movieYear = Int(releaseYear(movie)) ?? noYear
    if movieYear == noYear {
        return false
    }
    if filters.fromYear != noYear && movieYear < filters.fromYear {
        return false
    }
    return filters.toYear == noYear || movieYear <= filters.toYear
}
