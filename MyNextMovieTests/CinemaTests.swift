import CoreLocation
import MapKit
import Testing

@testable import MyNextMovie

@MainActor
struct CinemaTests {
    @Test func sortsCinemasClosestFirst() {
        let sortedCinemas = cinemasSortedByDistance(testCinemas, from: testUserLocation)

        let expectedNames = [
            "DCF", "Kino Nowe Horyzonty", "Multikino Pasaż Grunwaldzki", "Helios Magnolia",
        ]
        #expect(namesOf(sortedCinemas) == expectedNames)
    }

    @Test func measuresDistanceOfEveryCinema() {
        let sortedCinemas = cinemasSortedByDistance(testCinemas, from: testUserLocation)

        for cinema in sortedCinemas {
            #expect(cinema.distanceInMeters > 0)
        }
        // DCF is about 800 meters from Wrocław Główny.
        #expect(sortedCinemas[0].distanceInMeters > 500)
        #expect(sortedCinemas[0].distanceInMeters < 1000)
    }

    @Test func sortsCinemasAtTheSameDistanceByName() {
        let secondScreen = Cinema(
            id: "dcf-2",
            name: "Aaa Second Screen",
            address: testCinemaDCF.address,
            phoneNumber: "",
            website: "",
            latitude: testCinemaDCF.latitude,
            longitude: testCinemaDCF.longitude
        )
        let sameDistance = [testCinemaDCF, secondScreen]

        let sortedCinemas = cinemasSortedByDistance(sameDistance, from: testUserLocation)

        #expect(namesOf(sortedCinemas) == ["Aaa Second Screen", "DCF"])
    }

    @Test func findsPositionOfCinema() {
        #expect(positionOfCinema(testCinemas, cinemaId: testCinemaDCF.id) == 2)
        #expect(positionOfCinema(testCinemas, cinemaId: "no-such-cinema") == cinemaNotFound)
        #expect(containsCinema(testCinemas, cinemaId: testCinemaHelios.id))
        #expect(!containsCinema(testCinemas, cinemaId: "no-such-cinema"))
    }

    @Test func unknownDistanceIsEmptyText() {
        #expect(formattedDistance(unknownDistance) == "")
        #expect(formattedDistance(850) == "850 m")
        #expect(formattedDistance(2400) == "2.4 km")
    }

    @Test func phoneLinkHasOnlyDigits() {
        #expect(phoneURL(testCinemaNoweHoryzonty)?.absoluteString == "tel:+48717864566")
        #expect(hasPhoneNumber(testCinemaNoweHoryzonty))
        #expect(websiteURL(testCinemaNoweHoryzonty)?.absoluteString == "https://kinonh.pl")
    }

    @Test func noPhoneOrWebsiteMeansNoLink() {
        #expect(phoneURL(testCinemaDCF) == nil)
        #expect(!hasPhoneNumber(testCinemaDCF))
        #expect(websiteURL(testCinemaDCF) == nil)
        #expect(!hasWebsite(testCinemaDCF))
    }
}

@MainActor
struct WroclawCinemasTests {
    @Test func everyCinemaIsOnTheStartMap() {
        for cinema in wroclawCinemas {
            #expect(isInRegion(cinemaCoordinate(cinema), wroclawMapRegion), "\(cinema.name)")
        }
    }

    @Test func idsAreUnique() {
        var ids: [String] = []
        for cinema in wroclawCinemas {
            #expect(!ids.contains(cinema.id))
            ids.append(cinema.id)
        }
    }

    @Test func everyCinemaHasAddressAndWebsite() {
        for cinema in wroclawCinemas {
            #expect(!cinema.address.isEmpty)
            #expect(hasWebsite(cinema))
        }
    }

    @Test func pointOutsideRegionIsNotOnTheMap() {
        let warsaw = CLLocationCoordinate2D(latitude: 52.2297, longitude: 21.0122)
        let movedRegion = regionMoved(wroclawMapRegion, to: warsaw)

        #expect(!isInRegion(warsaw, wroclawMapRegion))
        #expect(isInRegion(warsaw, movedRegion))
        #expect(movedRegion.span.latitudeDelta == wroclawMapRegion.span.latitudeDelta)
    }
}

@MainActor
struct MapKitConversionTests {
    @Test func mapItemForCinemaKeepsNameAndPosition() {
        let mapItem = mapItemForCinema(testCinemaDCF)

        #expect(mapItem.name == testCinemaDCF.name)
        #expect(abs(mapItem.location.coordinate.latitude - testCinemaDCF.latitude) < 0.0001)
        #expect(abs(mapItem.location.coordinate.longitude - testCinemaDCF.longitude) < 0.0001)
    }

    @Test func travelModeBecomesMapKitTransportType() {
        #expect(transportTypeForMapKit(.walking) == .walking)
        #expect(transportTypeForMapKit(.driving) == .automobile)
    }
}
