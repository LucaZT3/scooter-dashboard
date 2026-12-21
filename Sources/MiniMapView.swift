import SwiftUI
import MapKit
import CoreLocation

/// Liefert Position und Fahrtrichtung vom GPS des iPhones.
final class LocationHelper: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    @Published var location: CLLocation?
    @Published var heading: CLLocationDirection = 0
    @Published var status: CLAuthorizationStatus = .notDetermined

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.activityType = .otherNavigation
        manager.distanceFilter = 2
        status = manager.authorizationStatus
    }

    func start() {
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else {
            manager.startUpdatingLocation()
        }
    }

    func stop() { manager.stopUpdatingLocation() }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        status = manager.authorizationStatus
        if status == .authorizedWhenInUse || status == .authorizedAlways {
            manager.startUpdatingLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let l = locations.last else { return }
        location = l
        // Fahrtrichtung nur übernehmen, wenn man sich wirklich bewegt (sonst springt die Karte).
        if l.course >= 0 && l.speed > 1 { heading = l.course }
    }
}

struct MiniMapView: View {
    @StateObject private var loc = LocationHelper()
    @AppStorage("mapDistance") private var mapDistance = 300.0   // Meter Abstand der Kamera: kleiner = näher dran
    @State private var position: MapCameraPosition = .automatic
    @State private var trail: [CLLocationCoordinate2D] = []

    private var denied: Bool { loc.status == .denied || loc.status == .restricted }

    var body: some View {
        ZStack {
            Map(position: $position, interactionModes: []) {
                UserAnnotation()
                if trail.count > 1 {
                    MapPolyline(coordinates: trail).stroke(.blue, lineWidth: 4)
                }
            }
            .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
            .mapControls { }

            if denied {
                Text("Standort erlauben:\nEinstellungen › Datenschutz › Ortungsdienste")
                    .font(.caption2).multilineTextAlignment(.center)
                    .padding(8).background(.ultraThinMaterial)
            } else if loc.location == nil {
                ProgressView()
            }
        }
        .onAppear { loc.start() }
        .onDisappear { loc.stop() }
        .onReceive(loc.$location.compactMap { $0 }) { l in
            trail.append(l.coordinate)
            if trail.count > 300 { trail.removeFirst() }
            updateCamera(l)
        }
        .onChange(of: mapDistance) { _ in
            if let l = loc.location { updateCamera(l) }
        }
    }

    private func updateCamera(_ l: CLLocation) {
        withAnimation(.linear(duration: 0.6)) {
            position = .camera(MapCamera(centerCoordinate: l.coordinate,
                                         distance: mapDistance,
                                         heading: loc.heading,
                                         pitch: 0))
        }
    }
}
