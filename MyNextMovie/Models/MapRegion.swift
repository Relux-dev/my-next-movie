import MapKit

/// The area where all the cinemas of Wrocław are on the map.
let wroclawMapRegion = MKCoordinateRegion(
    center: CLLocationCoordinate2D(
        latitude: 51.0956, longitude: 17.0230),
    latitudinalMeters: 15500,
    longitudinalMeters: 14000)

/// The same size of the region, with a new center.
func regionMoved(_ region: MKCoordinateRegion, to center: CLLocationCoordinate2D)
    -> MKCoordinateRegion
{
    return MKCoordinateRegion(center: center, span: region.span)
}

func isInRegion(_ coordinate: CLLocationCoordinate2D, _ region: MKCoordinateRegion) -> Bool {
    let latitudeDistance = abs(coordinate.latitude - region.center.latitude)
    let longitudeDistance = abs(coordinate.longitude - region.center.longitude)
    return latitudeDistance <= region.span.latitudeDelta / 2
        && longitudeDistance <= region.span.longitudeDelta / 2
}
