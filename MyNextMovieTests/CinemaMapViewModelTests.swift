import Foundation
import MapKit
import Testing

@testable import MyNextMovie

@MainActor
struct CinemaMapViewModelTests {
    @Test func showsCinemasAtOnceByName() {
        let viewModel = makeMapViewModel(findUserLocation: { testUserLocation })

        let expectedNames = [
            "DCF", "Helios Magnolia", "Kino Nowe Horyzonty", "Multikino Pasaż Grunwaldzki",
        ]
        #expect(namesOf(viewModel.cinemas) == expectedNames)
    }

    @Test func sortsByDistanceOnceUserIsFound() async {
        let viewModel = makeMapViewModel(findUserLocation: { testUserLocation })

        await viewModel.locateUser()

        #expect(viewModel.cinemas[0].id == testCinemaDCF.id)
        #expect(viewModel.userLocation == testUserLocation)
    }

    @Test func lastKnownLocationIsUsedWhenNoFreshOneComes() async {
        let viewModel = CinemaMapViewModel(
            cinemas: testCinemas,
            findUserLocation: { fallbackUserLocation },
            lastKnownLocation: { testUserLocation }
        )

        await viewModel.locateUser()

        #expect(viewModel.userLocation == testUserLocation)
        #expect(!viewModel.isLocationUnavailable)
    }

    @Test func freshLocationReplacesLastKnownOne() async {
        let heliosEntrance = UserLocation(latitude: 51.1188, longitude: 16.9906, isKnown: true)
        let viewModel = CinemaMapViewModel(
            cinemas: testCinemas,
            findUserLocation: { heliosEntrance },
            lastKnownLocation: { testUserLocation }
        )

        await viewModel.locateUser()

        #expect(viewModel.userLocation == heliosEntrance)
        #expect(viewModel.cinemas[0].id == testCinemaHelios.id)
    }

    @Test func saysWhenLocationIsUnavailable() async {
        let viewModel = makeMapViewModel(findUserLocation: { fallbackUserLocation })
        #expect(!viewModel.isLocationUnavailable)

        await viewModel.locateUser()

        #expect(viewModel.isLocationUnavailable)
        #expect(namesOf(viewModel.cinemas)[0] == "DCF")
    }

    @Test func asksForLocationOnlyOnce() async {
        var askCount = 0
        let viewModel = CinemaMapViewModel(
            cinemas: testCinemas,
            findUserLocation: {
                askCount += 1
                return testUserLocation
            })

        await viewModel.locateUserIfNeeded()
        await viewModel.locateUserIfNeeded()

        #expect(askCount == 1)
    }

    @Test func togglesSelection() {
        let viewModel = makeMapViewModel(findUserLocation: { testUserLocation })

        viewModel.toggleCinema(testCinemaDCF.id)
        #expect(viewModel.selectedCinemaId == testCinemaDCF.id)

        viewModel.toggleCinema(testCinemaDCF.id)
        #expect(viewModel.selectedCinemaId == noCinemaSelected)
    }
}

@MainActor
private func makeMapViewModel(findUserLocation: @escaping UserLocationFinder)
    -> CinemaMapViewModel
{
    return CinemaMapViewModel(cinemas: testCinemas, findUserLocation: findUserLocation)
}

/// A route of 950 meters, 12 minutes on foot.
@MainActor
private let testRoute = CinemaRoute(line: MKPolyline(), distanceInMeters: 950, travelTime: 720)

@MainActor
struct CinemaDetailViewModelTests {
    @Test func findsNoRouteWithoutLocation() async {
        var askCount = 0
        let viewModel = CinemaDetailViewModel(
            cinema: testCinemaDCF,
            userLocation: fallbackUserLocation,
            findRoute: { _, _, _ in
                askCount += 1
                return testRoute
            })

        await viewModel.loadRoute()

        #expect(!viewModel.canFindRoute)
        #expect(askCount == 0)
        #expect(viewModel.routeState == .idle)
    }

    @Test func findsRouteForSelectedTravelMode() async {
        var receivedTravelMode = TravelMode.walking
        let viewModel = CinemaDetailViewModel(
            cinema: testCinemaDCF,
            userLocation: testUserLocation,
            findRoute: { _, _, travelMode in
                receivedTravelMode = travelMode
                return testRoute
            })
        viewModel.travelMode = .driving

        await viewModel.loadRoute()

        #expect(receivedTravelMode == .driving)
        #expect(viewModel.routeState == .loaded)
        #expect(viewModel.route.distanceInMeters == 950)
    }

    @Test func showsErrorWhenRouteFails() async {
        let viewModel = CinemaDetailViewModel(
            cinema: testCinemaDCF,
            userLocation: testUserLocation,
            findRoute: { _, _, _ in throw NoRouteFound() })

        await viewModel.loadRoute()

        #expect(viewModel.routeState == .failed)
        #expect(viewModel.errorMessage == "Maps found no way to this cinema.")
    }

    @Test func routeSummaryHasTimeAndDistance() {
        #expect(routeSummary(testRoute) == "12 min \u{00B7} 950 m")
        #expect(formattedTravelTime(720) == "12 min")
    }
}
