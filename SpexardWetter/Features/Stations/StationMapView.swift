import MapKit
import SwiftUI
import UIKit

/// One station on the map: the number on the colour of its class.
struct StationPlate: Equatable {
    let id: String
    let latitude: Double
    let longitude: Double
    let text: String
    /// "#rrggbb", nil = dark plate (no colour scale, or a value the scale does not draw).
    let color: String?
    /// Measured at another time than the rest of the map.
    let otherTime: Bool
    /// 0...1, the plates with the higher rank stay when two collide.
    let rank: Double
}

final class StationAnnotation: NSObject, MKAnnotation {
    let coordinate: CLLocationCoordinate2D
    let plate: StationPlate

    init(_ plate: StationPlate) {
        self.plate = plate
        coordinate = CLLocationCoordinate2D(latitude: plate.latitude, longitude: plate.longitude)
        super.init()
    }
}

/// The number plate; MapKit hides plates that would cover a more important one and shows them again
/// on a closer zoom.
final class StationPlateView: MKAnnotationView {
    private let label = UILabel()

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        label.font = .monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        label.textAlignment = .center
        addSubview(label)
        layer.cornerRadius = 6
        collisionMode = .rectangle
        canShowCallout = false
        isAccessibilityElement = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("not used")
    }

    func show(_ plate: StationPlate) {
        label.text = plate.text
        label.sizeToFit()
        let size = CGSize(width: max(label.frame.width + 10, 24), height: label.frame.height + 6)
        frame = CGRect(origin: frame.origin, size: size)
        label.frame = CGRect(origin: .zero, size: size)

        if let hex = plate.color, let rgb = MapProbe.rgb(hex) {
            backgroundColor = UIColor(red: rgb.r / 255, green: rgb.g / 255, blue: rgb.b / 255, alpha: plate.otherTime ? 0.72 : 1)
            // black or white, whichever reads better
            label.textColor = StationPlateView.luminance(rgb) > 0.18 ? .black : .white
        } else {
            backgroundColor = UIColor(red: 0.12, green: 0.17, blue: 0.27, alpha: 0.92)
            label.textColor = .white
        }
        layer.borderWidth = plate.otherTime ? 1.5 : 0.5
        layer.borderColor = plate.otherTime ? UIColor.systemOrange.cgColor : UIColor.black.withAlphaComponent(0.5).cgColor
        displayPriority = MKFeatureDisplayPriority(rawValue: Float(300 + 690 * min(max(plate.rank, 0), 1)))
    }

    private static func luminance(_ c: MapProbe.RGB) -> Double {
        func channel(_ v: Double) -> Double {
            let x = v / 255
            return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b)
    }
}

/// Apple map with the plates of all stations; a tap on a plate reports the station.
struct StationMapView: UIViewRepresentable {
    let size: CGSize
    let bounds: RadarResponse.Bounds
    /// The part of `bounds` that is visible at first.
    let focus: RadarResponse.Bounds
    let plates: [StationPlate]
    let home: MapMark?
    let accessibilityText: String
    let onSelect: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: CGRect(origin: .zero, size: size))
        map.delegate = context.coordinator
        map.preferredConfiguration = MKStandardMapConfiguration(emphasisStyle: .muted)
        map.pointOfInterestFilter = .excludingAll
        map.showsCompass = false
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        map.showsUserLocation = false
        map.overrideUserInterfaceStyle = .dark
        map.register(StationPlateView.self, forAnnotationViewWithReuseIdentifier: "station")

        let rect = RadarOverlay(bounds: bounds).boundingMapRect
        let pad = rect.width * 0.2
        map.cameraBoundary = MKMapView.CameraBoundary(mapRect: rect.insetBy(dx: -pad, dy: -pad))
        map.cameraZoomRange = MKMapView.CameraZoomRange(minCenterCoordinateDistance: 12_000, maxCenterCoordinateDistance: 2_500_000)
        let first = RadarOverlay(bounds: focus).boundingMapRect
        map.setVisibleMapRect(first, edgePadding: UIEdgeInsets(top: 14, left: 18, bottom: 14, right: 18), animated: false)
        map.isAccessibilityElement = true
        map.accessibilityLabel = accessibilityText
        context.coordinator.onSelect = onSelect
        context.coordinator.show(plates, home: home, on: map)
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        context.coordinator.onSelect = onSelect
        context.coordinator.show(plates, home: home, on: map)
        map.accessibilityLabel = accessibilityText
    }

    @MainActor
    final class Coordinator: NSObject, MKMapViewDelegate {
        var onSelect: ((String) -> Void)?
        private var plates: [StationPlate] = []
        private var home: MapMark?

        func show(_ new: [StationPlate], home newHome: MapMark?, on map: MKMapView) {
            if new != plates {
                plates = new
                map.removeAnnotations(map.annotations.filter { $0 is StationAnnotation })
                map.addAnnotations(new.map { StationAnnotation($0) })
            }
            if newHome != home {
                home = newHome
                map.removeAnnotations(map.annotations.filter { $0 is MapMarkAnnotation })
                if let newHome { map.addAnnotation(MapMarkAnnotation(newHome)) }
            }
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if let station = annotation as? StationAnnotation {
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: "station", for: station)
                (view as? StationPlateView)?.show(station.plate)
                return view
            }
            if let point = annotation as? MapMarkAnnotation {
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: "mark") ?? MKAnnotationView(annotation: point, reuseIdentifier: "mark")
                view.annotation = point
                MapMarkDrawing.fill(view, with: point.mark, on: mapView)
                return view
            }
            return nil
        }

        func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
            guard let station = view.annotation as? StationAnnotation else { return }
            mapView.deselectAnnotation(station, animated: false)
            onSelect?(station.plate.id)
        }
    }
}
