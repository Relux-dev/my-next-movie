import Foundation
import MapKit
import Observation

/// A class only because SwiftUI's @Observable requires one.
@Observable
final class CinemaMapViewModel {
    /// By name until the app knows where the user is, then the closest first.
    private(set) var cinemas: [Cinema]
    private(set) var userLocation = fallbackUserLocation
    var selectedCinemaId = noCinemaSelected
    private(set) var isLocating = false
    private(set) var hasAskedForLocation = false
    var visibleRegion = wroclawMapRegion

    private let findUserLocation: UserLocationFinder
    private let lastKnownLocation: LastKnownLocationReader

    init(
        cinemas: [Cinema],
        findUserLocation: @escaping UserLocationFinder,
        lastKnownLocation: @escaping LastKnownLocationReader = { fallbackUserLocation }
    ) {
        self.cinemas = cinemas.sorted(by: isCloser)
        self.findUserLocation = findUserLocation
        self.lastKnownLocation = lastKnownLocation
    }

    /// The app asked, but has no location.
    var isLocationUnavailable: Bool {
        return hasAskedForLocation && !isLocating && !userLocation.isKnown
    }

    /// The last known location at once, then a fresh one.
    /// An unknown location does not replace a known one.
    func locateUser() async {
        hasAskedForLocation = true
        isLocating = true
        useLocation(lastKnownLocation())
        useLocation(await findUserLocation())
        isLocating = false
    }

    /// Asks for the location only the first time the screen appears.
    func locateUserIfNeeded() async {
        if !hasAskedForLocation {
            await locateUser()
        }
    }

    /// Selects the cinema, or clears the selection when it is already selected.
    func toggleCinema(_ cinemaId: String) {
        if selectedCinemaId == cinemaId {
            selectedCinemaId = noCinemaSelected
        } else {
            selectedCinemaId = cinemaId
        }
    }

    private func useLocation(_ location: UserLocation) {
        if !location.isKnown {
            return
        }
        userLocation = location
        cinemas = cinemasSortedByDistance(cinemas, from: location)
    }
}
