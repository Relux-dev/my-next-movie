import CoreLocation

/// How long the app waits for a fresh location.
nonisolated let locationTimeout = Duration.seconds(10)

/// A fresh location. After a refusal or after 10 seconds `fallbackUserLocation`.
/// Has the type `UserLocationFinder`.
func findUserLocation() async -> UserLocation {
    return await withTaskGroup(of: UserLocation.self) { group in
        group.addTask {
            await liveUserLocation()
        }
        group.addTask {
            try? await Task.sleep(for: locationTimeout)
            return fallbackUserLocation
        }
        let firstLocation = await group.next() ?? fallbackUserLocation
        group.cancelAll()
        return firstLocation
    }
}

/// The last location the phone knows, at once. Has the type `LastKnownLocationReader`.
func lastKnownUserLocation() -> UserLocation {
    guard let location = CLLocationManager().location else {
        return fallbackUserLocation
    }
    return userLocationFrom(location)
}

/// The first location from Core Location, `fallbackUserLocation` after a refusal.
private func liveUserLocation() async -> UserLocation {
    let session = CLServiceSession(authorization: .whenInUse)
    defer { session.invalidate() }
    do {
        for try await update in CLLocationUpdate.liveUpdates() {
            if update.authorizationDenied {
                return fallbackUserLocation
            }
            if let location = update.location {
                return userLocationFrom(location)
            }
        }
    } catch {
        return fallbackUserLocation
    }
    return fallbackUserLocation
}

private func userLocationFrom(_ location: CLLocation) -> UserLocation {
    return UserLocation(
        latitude: location.coordinate.latitude,
        longitude: location.coordinate.longitude,
        isKnown: true
    )
}
