import MapKit
import SwiftUI

private let cinemaMapHeight: CGFloat = 260
private let lookAroundHeight: CGFloat = 220
private let routeLineWidth: CGFloat = 5

/// The screen of one cinema: the map with the way there, the address,
/// the travel time, links and Look Around.
struct CinemaDetailView: View {
    @State private var viewModel: CinemaDetailViewModel
    @State private var lookAroundScene: MKLookAroundScene?

    init(viewModel: CinemaDetailViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        List {
            mapSection
            addressSection
            wayThereSection
            linksSection
            lookAroundSection
        }
        .navigationTitle(viewModel.cinema.name)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: viewModel.travelMode) { await viewModel.loadRoute() }
        .task { lookAroundScene = await findLookAroundScene(viewModel.cinema) }
    }

    private var mapSection: some View {
        Section {
            CinemaRouteMap(viewModel: viewModel)
                .frame(height: cinemaMapHeight)
                .listRowInsets(EdgeInsets())
        }
    }

    private var addressSection: some View {
        Section {
            Text(viewModel.cinema.address)
            distanceText
        }
    }

    @ViewBuilder
    private var distanceText: some View {
        let distance = formattedDistance(viewModel.cinema.distanceInMeters)
        if !distance.isEmpty {
            Text("\(distance) in a straight line")
                .foregroundStyle(.secondary)
        }
    }

    private var wayThereSection: some View {
        Section("Way There") {
            Picker("Travel mode", selection: $viewModel.travelMode) {
                Label("Walk", systemImage: symbolNameWalking).tag(TravelMode.walking)
                Label("Drive", systemImage: symbolNameDriving).tag(TravelMode.driving)
            }
            .pickerStyle(.segmented)
            routeStatus
        }
    }

    @ViewBuilder
    private var routeStatus: some View {
        if viewModel.canFindRoute {
            routeResult
        } else {
            Text("Turn on location to see the way there.")
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var routeResult: some View {
        switch viewModel.routeState {
        case .idle, .loading:
            ProgressView()
        case .loaded:
            Text(routeSummary(viewModel.route))
        case .failed:
            Text(viewModel.errorMessage)
                .foregroundStyle(.secondary)
        }
    }

    private var linksSection: some View {
        Section {
            Button(action: openInMaps) {
                Label("Directions in Maps", systemImage: symbolNameDirections)
            }
            if let phoneAddress = phoneURL(viewModel.cinema) {
                linkRow(viewModel.cinema.phoneNumber, symbolNamePhone, phoneAddress)
            }
            if let websiteAddress = websiteURL(viewModel.cinema) {
                linkRow("Website", symbolNameWebsite, websiteAddress)
            }
        }
    }

    @ViewBuilder
    private var lookAroundSection: some View {
        if let lookAroundScene {
            Section("Look Around") {
                lookAroundPreview(lookAroundScene)
            }
        }
    }

    private func lookAroundPreview(_ scene: MKLookAroundScene) -> some View {
        LookAroundPreview(initialScene: scene)
            .frame(height: lookAroundHeight)
            .listRowInsets(EdgeInsets())
    }

    private func linkRow(_ title: String, _ symbolName: String, _ address: URL) -> some View {
        Link(destination: address) {
            Label(title, systemImage: symbolName)
        }
    }

    private func openInMaps() {
        openCinemaInMaps(viewModel.cinema, travelMode: viewModel.travelMode)
    }
}

/// The pin of the cinema, the user and the way there, once it is known.
private struct CinemaRouteMap: View {
    let viewModel: CinemaDetailViewModel

    var body: some View {
        Map(initialPosition: .automatic) {
            Marker(viewModel.cinema.name, systemImage: symbolNameCinema, coordinate: cinemaPoint)
            UserAnnotation()
            if viewModel.routeState == .loaded {
                MapPolyline(viewModel.route.line).stroke(.blue, lineWidth: routeLineWidth)
            }
        }
        .mapStyle(.standard(emphasis: .muted, pointsOfInterest: .excludingAll))
    }

    private var cinemaPoint: CLLocationCoordinate2D {
        return cinemaCoordinate(viewModel.cinema)
    }
}

#Preview {
    NavigationStack {
        CinemaDetailView(
            viewModel: CinemaDetailViewModel(
                cinema: wroclawCinemas[0],
                userLocation: fallbackUserLocation,
                findRoute: findMapKitRoute
            )
        )
    }
}
