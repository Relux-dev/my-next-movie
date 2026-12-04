import CoreLocation
import Foundation

/// Distance of a cinema before the app knows where the user is.
nonisolated let unknownDistance: CLLocationDistance = -1

/// A cinema in Wrocław, a plain struct,
/// so the views and tests do not depend on `MKMapItem`.
nonisolated struct Cinema: Identifiable, Hashable {
    let id: String
    let name: String
    let address: String  // empty when unknown
    let phoneNumber: String  // empty when unknown
    let website: String  // empty when unknown
    let latitude: CLLocationDegrees
    let longitude: CLLocationDegrees
    var distanceInMeters = unknownDistance
}

/// Where the user is. `isKnown` is false when the app does not know it.
nonisolated struct UserLocation: Equatable {
    let latitude: CLLocationDegrees
    let longitude: CLLocationDegrees
    let isKnown: Bool
}

let noCinemaSelected = ""
let cinemaNotFound = -1

/// Distances under it are shown in meters, longer ones in kilometers.
let metersPerKilometer: CLLocationDistance = 1000
let phoneURLScheme = "tel:"

/// The market square, used when the location is unknown.
nonisolated let fallbackCoordinate = CLLocationCoordinate2D(
    latitude: 51.1100, longitude: 17.0320)
nonisolated let fallbackUserLocation = UserLocation(
    latitude: fallbackCoordinate.latitude,
    longitude: fallbackCoordinate.longitude,
    isKnown: false)

func cinemaCoordinate(_ cinema: Cinema) -> CLLocationCoordinate2D {
    return CLLocationCoordinate2D(latitude: cinema.latitude, longitude: cinema.longitude)
}

func userCoordinate(_ userLocation: UserLocation) -> CLLocationCoordinate2D {
    return CLLocationCoordinate2D(
        latitude: userLocation.latitude,
        longitude: userLocation.longitude
    )
}

/// Distance in a straight line, in meters.
func distanceInMeters(from userLocation: UserLocation, to cinema: Cinema) -> CLLocationDistance {
    let userPoint = CLLocation(latitude: userLocation.latitude, longitude: userLocation.longitude)
    let cinemaPoint = CLLocation(latitude: cinema.latitude, longitude: cinema.longitude)
    return userPoint.distance(from: cinemaPoint)
}

/// The cinemas with their distance from the user, the closest first.
func cinemasSortedByDistance(_ cinemas: [Cinema], from userLocation: UserLocation) -> [Cinema] {
    var measuredCinemas: [Cinema] = []
    for cinema in cinemas {
        var measuredCinema = cinema
        measuredCinema.distanceInMeters = distanceInMeters(from: userLocation, to: cinema)
        measuredCinemas.append(measuredCinema)
    }
    return measuredCinemas.sorted(by: isCloser)
}

/// The closer cinema first, by name when both are as far.
/// Without known distances it sorts the cinemas by name.
func isCloser(_ firstCinema: Cinema, _ secondCinema: Cinema) -> Bool {
    if firstCinema.distanceInMeters != secondCinema.distanceInMeters {
        return firstCinema.distanceInMeters < secondCinema.distanceInMeters
    }
    return firstCinema.name < secondCinema.name
}

/// Position of the cinema in the list, `cinemaNotFound` when it is not there.
func positionOfCinema(_ cinemas: [Cinema], cinemaId: String) -> Int {
    for position in 0..<cinemas.count {
        if cinemas[position].id == cinemaId {
            return position
        }
    }
    return cinemaNotFound
}

func containsCinema(_ cinemas: [Cinema], cinemaId: String) -> Bool {
    return positionOfCinema(cinemas, cinemaId: cinemaId) != cinemaNotFound
}

/// "850 m", "2.4 km", "" for `unknownDistance`.
func formattedDistance(_ distance: CLLocationDistance) -> String {
    if distance < 0 {
        return ""
    }
    if distance < metersPerKilometer {
        return "\(Int(distance.rounded())) m"
    }
    return String(format: "%.1f km", distance / metersPerKilometer)
}

/// A tel: link with only the digits and the plus, nil without a phone number.
func phoneURL(_ cinema: Cinema) -> URL? {
    var dialedNumber = ""
    for character in cinema.phoneNumber {
        if character.isNumber || character == "+" {
            dialedNumber.append(character)
        }
    }
    if dialedNumber.isEmpty {
        return nil
    }
    return URL(string: phoneURLScheme + dialedNumber)
}

func hasPhoneNumber(_ cinema: Cinema) -> Bool {
    return phoneURL(cinema) != nil
}

func websiteURL(_ cinema: Cinema) -> URL? {
    if cinema.website.isEmpty {
        return nil
    }
    return URL(string: cinema.website)
}

func hasWebsite(_ cinema: Cinema) -> Bool {
    return websiteURL(cinema) != nil
}
