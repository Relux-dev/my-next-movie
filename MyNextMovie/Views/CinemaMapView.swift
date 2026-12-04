import MapKit
import SwiftUI

/// Share of the screen height for the map, the list takes the rest.
private let mapHeightShare: CGFloat = 0.45
private let selectedRowOpacity = 0.15
private let locationOffMessage = "Turn on location to see distances and routes."

/// Where the map is shown. Only the sheet has a "Done" button.
nonisolated enum CinemaMapPlacement {
    case tab
    case sheet
}

/// The cinemas of Wrocław on a map and in a list, the closest first.
struct CinemaMapView: View {
    @State private var viewModel: CinemaMapViewModel
    @State private var cameraPosition = MapCameraPosition.region(wroclawMapRegion)
    @State private var navigationPath: [Cinema] = []
    @Environment(\.dismiss) private var dismiss

    private let findRoute: CinemaRouteFinder
    private let placement: CinemaMapPlacement

    init(
        viewModel: CinemaMapViewModel,
        findRoute: @escaping CinemaRouteFinder,
        placement: CinemaMapPlacement
    ) {
        _viewModel = State(initialValue: viewModel)
        self.findRoute = findRoute
        self.placement = placement
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ScrollViewReader(content: mapAndList)
                .navigationTitle("Cinemas")
                .navigationBarTitleDisplayMode(.inline)
                .navigationDestination(for: Cinema.self, destination: cinemaDetail)
                .toolbar { doneButton }
                .task { await viewModel.locateUserIfNeeded() }
        }
    }

    private func mapAndList(_ scrollProxy: ScrollViewProxy) -> some View {
        VStack(spacing: 0) {
            cinemaMap
            locationNotice
            cinemaList
        }
        .onChange(of: viewModel.selectedCinemaId) {
            scrollToSelectedCinema(scrollProxy)
        }
    }

    private var cinemaMap: some View {
        Map(position: $cameraPosition, selection: mapSelection) {
            UserAnnotation()
            ForEach(viewModel.cinemas, content: cinemaMarker)
        }
        .mapStyle(.standard(emphasis: .muted, pointsOfInterest: .excludingAll))
        .mapControls {
            MapUserLocationButton()
            MapCompass()
        }
        .onMapCameraChange(rememberRegion)
        .containerRelativeFrame(.vertical) { height, _ in
            height * mapHeightShare
        }
    }

    private func cinemaMarker(_ cinema: Cinema) -> some MapContent {
        Marker(cinema.name, systemImage: symbolNameCinema, coordinate: cinemaCoordinate(cinema))
            .tag(cinema.id)
    }

    /// A tapped pin selects the row of its cinema.
    private var mapSelection: Binding<String?> {
        Binding(
            get: { selectedIdOrNil(viewModel.selectedCinemaId) },
            set: { cinemaId in viewModel.selectedCinemaId = cinemaId ?? noCinemaSelected }
        )
    }

    @ViewBuilder
    private var locationNotice: some View {
        if viewModel.isLocationUnavailable {
            Label(locationOffMessage, systemImage: symbolNameLocationOff)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, spacingSmall)
                .background(Color(.secondarySystemBackground))
        }
    }

    private var cinemaList: some View {
        List(viewModel.cinemas) { cinema in
            CinemaRow(
                cinema: cinema,
                isSelected: cinema.id == viewModel.selectedCinemaId,
                select: { selectCinema(cinema) },
                showDetails: { navigationPath.append(cinema) }
            )
            .id(cinema.id)
        }
        .listStyle(.plain)
    }

    @ViewBuilder
    private var doneButton: some View {
        if placement == .sheet {
            Button("Done") { dismiss() }
        }
    }

    private func cinemaDetail(_ cinema: Cinema) -> some View {
        let detailViewModel = CinemaDetailViewModel(
            cinema: cinema,
            userLocation: viewModel.userLocation,
            findRoute: findRoute
        )
        return CinemaDetailView(viewModel: detailViewModel)
    }

    /// A tapped row selects the cinema and moves the map to it.
    private func selectCinema(_ cinema: Cinema) {
        viewModel.toggleCinema(cinema.id)
        if viewModel.selectedCinemaId == cinema.id {
            let movedRegion = regionMoved(viewModel.visibleRegion, to: cinemaCoordinate(cinema))
            withAnimation {
                cameraPosition = .region(movedRegion)
            }
        }
    }

    private func scrollToSelectedCinema(_ scrollProxy: ScrollViewProxy) {
        if viewModel.selectedCinemaId == noCinemaSelected {
            return
        }
        withAnimation {
            scrollProxy.scrollTo(viewModel.selectedCinemaId, anchor: .center)
        }
    }

    private func rememberRegion(_ context: MapCameraUpdateContext) {
        viewModel.visibleRegion = context.region
    }
}

/// The map selection uses nil for "nothing selected".
private func selectedIdOrNil(_ cinemaId: String) -> String? {
    if cinemaId == noCinemaSelected {
        return nil
    }
    return cinemaId
}

/// Name, address and distance. The info button opens the screen of the cinema.
private struct CinemaRow: View {
    let cinema: Cinema
    let isSelected: Bool
    let select: () -> Void
    let showDetails: () -> Void

    var body: some View {
        HStack(spacing: spacingMedium) {
            Button(action: select) {
                rowText
            }
            .buttonStyle(.plain)
            Button(action: showDetails) {
                Image(systemName: symbolNameDetails).font(.title3)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Details of \(cinema.name)")
        }
        .listRowBackground(isSelected ? Color.accentColor.opacity(selectedRowOpacity) : nil)
    }

    private var rowText: some View {
        HStack {
            nameAndAddress
            Spacer()
            Text(formattedDistance(cinema.distanceInMeters))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .contentShape(Rectangle())
    }

    private var nameAndAddress: some View {
        VStack(alignment: .leading, spacing: spacingExtraSmall) {
            Text(cinema.name)
                .font(.headline)
            Text(cinema.address)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    CinemaMapView(
        viewModel: CinemaMapViewModel(cinemas: wroclawCinemas, findUserLocation: findUserLocation),
        findRoute: findMapKitRoute,
        placement: .tab
    )
}
