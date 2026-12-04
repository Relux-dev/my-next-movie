import Foundation
import Testing

@testable import MyNextMovie

/// The year the filter tests pretend is the current one.
let testCurrentYear = 2026

/// "something light with Keanu from the 90s", as the model answers it.
@MainActor
let keanuComedyFilters = MovieFilters(
    genreIds: [genreIdComedy],
    fromYear: 1990,
    toYear: 1999,
    people: ["Keanu Reeves"],
    keywords: [],
    title: ""
)

@MainActor
func makeFilters(
    genreIds: [Int] = [],
    fromYear: Int = noYear,
    toYear: Int = noYear,
    people: [String] = [],
    keywords: [String] = [],
    title: String = ""
) -> MovieFilters {
    return MovieFilters(
        genreIds: genreIds,
        fromYear: fromYear,
        toYear: toYear,
        people: people,
        keywords: keywords,
        title: title
    )
}

@MainActor
struct MovieFiltersValidationTests {
    @Test func keepsValidFilters() {
        let validated = validatedFilters(keanuComedyFilters, currentYear: testCurrentYear)

        #expect(validated == keanuComedyFilters)
    }

    @Test func dropsUnknownAndRepeatedGenres() {
        let filters = makeFilters(genreIds: [genreIdComedy, genreIdUnknownToTMDB, genreIdComedy])

        let validated = validatedFilters(filters, currentYear: testCurrentYear)

        #expect(validated.genreIds == [genreIdComedy])
    }

    @Test func keepsAtMostThreeOfEach() {
        let filters = makeFilters(
            genreIds: [genreIdAction, genreIdComedy, genreIdDrama, genreIdHorror],
            people: ["A", "B", "C", "D"],
            keywords: ["heist", "ghost", "time travel", "robot"]
        )

        let validated = validatedFilters(filters, currentYear: testCurrentYear)

        #expect(validated.genreIds == [genreIdAction, genreIdComedy, genreIdDrama])
        #expect(validated.people == ["A", "B", "C"])
        #expect(validated.keywords == ["heist", "ghost", "time travel"])
    }

    @Test func dropsYearsOutOfRange() {
        let tooEarly = makeFilters(fromYear: 1500, toYear: 2040)
        let lastAllowedYear = makeFilters(fromYear: earliestMovieYear, toYear: 2031)

        let validatedTooEarly = validatedFilters(tooEarly, currentYear: testCurrentYear)
        let validatedLast = validatedFilters(lastAllowedYear, currentYear: testCurrentYear)

        #expect(validatedTooEarly.fromYear == noYear)
        #expect(validatedTooEarly.toYear == noYear)
        #expect(validatedLast.fromYear == earliestMovieYear)
        #expect(validatedLast.toYear == 2031)
    }

    @Test func swapsYearsInWrongOrder() {
        let filters = makeFilters(fromYear: 1999, toYear: 1990)

        let validated = validatedFilters(filters, currentYear: testCurrentYear)

        #expect(validated.fromYear == 1990)
        #expect(validated.toYear == 1999)
    }

    @Test func trimsAndDropsEmptyOrRepeatedNames() {
        let filters = makeFilters(
            people: [" Keanu Reeves ", "", "keanu reeves", "   "],
            keywords: ["heist", " heist"],
            title: "  The Matrix "
        )

        let validated = validatedFilters(filters, currentYear: testCurrentYear)

        #expect(validated.people == ["Keanu Reeves"])
        #expect(validated.keywords == ["heist"])
        #expect(validated.title == "The Matrix")
    }

    @Test func emptyFiltersHaveNoFilter() {
        #expect(!hasAnyFilter(noMovieFilters))
        #expect(hasAnyFilter(keanuComedyFilters))
        #expect(hasAnyFilter(makeFilters(toYear: 1999)))
    }

    @Test func onlyUnknownGenresLeaveNoFilter() {
        let filters = makeFilters(genreIds: [genreIdUnknownToTMDB])

        #expect(!hasAnyFilter(validatedFilters(filters, currentYear: testCurrentYear)))
    }
}

/// The answer of the movie-filters function for the Keanu sentence.
private let functionAnswerJSON = """
    {"genreIds": [35], "fromYear": 1990, "toYear": 1999,
     "people": ["Keanu Reeves"], "keywords": [], "title": ""}
    """

@MainActor
struct MovieFiltersTextTests {
    @Test func summaryListsEveryFilter() {
        let filters = makeFilters(
            genreIds: [genreIdComedy],
            fromYear: 1990,
            toYear: 1999,
            people: ["Keanu Reeves"],
            keywords: ["heist"],
            title: "Speed"
        )

        let summary = filtersSummary(filters)

        let parts = ["Comedy", "1990\u{2013}1999", "Keanu Reeves", "heist", "Speed"]
        #expect(summary == parts.joined(separator: " \u{00B7} "))
    }

    @Test func yearRangeTextCoversEveryCase() {
        #expect(yearRangeText(fromYear: 1990, toYear: 1999) == "1990\u{2013}1999")
        #expect(yearRangeText(fromYear: 1990, toYear: noYear) == "1990 or later")
        #expect(yearRangeText(fromYear: noYear, toYear: 1999) == "up to 1999")
        #expect(yearRangeText(fromYear: 1999, toYear: 1999) == "1999")
        #expect(yearRangeText(fromYear: noYear, toYear: noYear) == "")
    }

    @Test func decodesAnswerOfTheFunction() throws {
        let answer = Data(functionAnswerJSON.utf8)

        let filters = try JSONDecoder().decode(MovieFilters.self, from: answer)

        #expect(filters == keanuComedyFilters)
    }

    @Test func errorAnswerShowsItsMessage() {
        let limitAnswer = Data(#"{"message": "You can ask 50 times a day."}"#.utf8)

        let limitMessage = functionErrorMessage(statusCode: 429, data: limitAnswer)

        #expect(limitMessage == "You can ask 50 times a day.")
        #expect(functionErrorMessage(statusCode: 502, data: Data()).contains("502"))
    }
}

@MainActor
struct DiscoverRequestTests {
    @Test func withoutFiltersHasNoParameters() {
        let request = tmdbDiscoverRequest(noMovieFilters, personIds: [], keywordIds: [])

        #expect(request.path == tmdbPathDiscoverMovies)
        #expect(request.parameters.isEmpty)
    }

    @Test func anyGenreAndKeywordButEveryPerson() {
        let filters = makeFilters(genreIds: [genreIdComedy, genreIdAction])

        let request = tmdbDiscoverRequest(
            filters, personIds: [6384, 2975], keywordIds: [10051, 9748])

        #expect(parameterValue(request, "with_genres") == "35|28")
        #expect(parameterValue(request, "with_people") == "6384,2975")
        #expect(parameterValue(request, "with_keywords") == "10051|9748")
    }

    @Test func yearsCoverWholeYears() {
        let request = tmdbDiscoverRequest(
            makeFilters(fromYear: 1990, toYear: 1999), personIds: [], keywordIds: [])

        #expect(parameterValue(request, "primary_release_date.gte") == "1990-01-01")
        #expect(parameterValue(request, "primary_release_date.lte") == "1999-12-31")
    }

    @Test func nameSearchSendsTheName() {
        let request = tmdbNameSearchRequest(path: tmdbPathSearchPeople, name: "Keanu Reeves")

        #expect(request.path == "/3/search/person")
        #expect(request.parameters == [URLQueryItem(name: "query", value: "Keanu Reeves")])
    }

    @Test func firstIdIsTheBestMatch() throws {
        let people = Data(#"{"results": [{"id": 6384}, {"id": 1}]}"#.utf8)
        let nobody = Data(#"{"results": []}"#.utf8)

        #expect(try decodeFirstTMDBId(people) == 6384)
        #expect(try decodeFirstTMDBId(nobody) == noTMDBId)
    }
}

/// The value of the parameter of the request, nil when it has none.
@MainActor
func parameterValue(_ request: TMDBRequest, _ name: String) -> String? {
    for parameter in request.parameters where parameter.name == name {
        return parameter.value
    }
    return nil
}
