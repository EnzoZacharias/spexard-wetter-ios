import MapKit
import SwiftUI
import UIKit

/// One hour of arrival on the map: a dot where that air is now.
struct AirDot: Equatable {
    let index: Int
    let spot: AirPathShape.Spot
    /// It rains or snows there right now.
    let wet: Bool
    /// "12 Uhr", "Do 0 Uhr" for the main hours.
    let label: String?
    /// 0 = most important label.
    let rank: Int
}

/// The air of the chosen hour: its place, the way to here and how sure the place is.
struct AirChoice: Equatable {
    let index: Int
    let spot: AirPathShape.Spot
    let way: [AirPathShape.Spot]
    let uncertainKm: Double
    /// "23 Uhr"
    let label: String
}

/// Apple map with the path of the air. A tap on a dot chooses its hour; a chosen place outside the
/// visible part moves the map.
struct AirPathMapView: UIViewRepresentable {
    let size: CGSize
    let bounds: RadarResponse.Bounds
    /// The part of `bounds` that is visible at first.
    let opening: RadarResponse.Bounds
    let home: MapMark?
    /// The path of the chosen height.
    let path: [[AirPathShape.Spot]]
    /// The paths of the other heights.
    let others: [[AirPathShape.Spot]]
    let dots: [AirDot]
    let choice: AirChoice?
    let accessibilityText: String
    let onSelect: (Int) -> Void

    final class PathLine: MKPolyline {}
    final class OtherLine: MKPolyline {}
    final class WayLine: MKPolyline {}
    final class DoubtCircle: MKCircle {}

    final class DotAnnotation: NSObject, MKAnnotation {
        let coordinate: CLLocationCoordinate2D
        let dot: AirDot

        init(_ dot: AirDot) {
            self.dot = dot
            coordinate = AirPathMapView.coordinate(dot.spot)
            super.init()
        }
    }

    /// The hour next to a dot, or of the chosen dot.
    final class LabelAnnotation: NSObject, MKAnnotation {
        let coordinate: CLLocationCoordinate2D
        let text: String
        /// Nil = the chosen hour.
        let rank: Int?
        /// Below the dot instead of above.
        let below: Bool

        init(_ text: String, at spot: AirPathShape.Spot, rank: Int?, below: Bool = false) {
            self.text = text
            self.rank = rank
            self.below = below
            coordinate = AirPathMapView.coordinate(spot)
            super.init()
        }
    }

    static let line = UIColor(red: 1.0, green: 0.85, blue: 0.35, alpha: 1)
    static let rain = UIColor(red: 0.38, green: 0.68, blue: 1.0, alpha: 1)
    static let dark = UIColor(red: 0.03, green: 0.07, blue: 0.16, alpha: 1)

    nonisolated static func coordinate(_ spot: AirPathShape.Spot) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: spot.lat, longitude: spot.lon)
    }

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
        map.register(AirDotView.self, forAnnotationViewWithReuseIdentifier: "dot")
        map.register(AirLabelView.self, forAnnotationViewWithReuseIdentifier: "hour")

        map.cameraBoundary = MKMapView.CameraBoundary(mapRect: RadarOverlay(bounds: bounds).boundingMapRect)
        map.cameraZoomRange = MKMapView.CameraZoomRange(minCenterCoordinateDistance: 60_000, maxCenterCoordinateDistance: 9_000_000)
        map.setVisibleMapRect(RadarOverlay(bounds: opening).boundingMapRect, edgePadding: Self.padding, animated: false)
        map.isAccessibilityElement = true
        map.accessibilityLabel = accessibilityText
        if let home { map.addAnnotation(MapMarkAnnotation(home)) }
        context.coordinator.onSelect = onSelect
        context.coordinator.show(path: path, others: others, dots: dots, on: map)
        context.coordinator.show(choice, home: home, on: map, animated: false)
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        context.coordinator.onSelect = onSelect
        context.coordinator.show(path: path, others: others, dots: dots, on: map)
        context.coordinator.show(choice, home: home, on: map, animated: true)
        map.accessibilityLabel = accessibilityText
    }

    static let padding = UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)

    @MainActor
    final class Coordinator: NSObject, MKMapViewDelegate {
        var onSelect: ((Int) -> Void)?
        private var path: [[AirPathShape.Spot]] = []
        private var others: [[AirPathShape.Spot]] = []
        private var dots: [AirDot] = []
        private var choice: AirChoice?

        /// The lines and dots of a height; nothing happens while they stay the same.
        func show(path newPath: [[AirPathShape.Spot]], others newOthers: [[AirPathShape.Spot]], dots newDots: [AirDot], on map: MKMapView) {
            guard newPath != path || newOthers != others || newDots != dots else { return }
            (path, others, dots) = (newPath, newOthers, newDots)
            // the choice is drawn again above the new lines
            choice = nil
            map.removeOverlays(map.overlays)
            map.removeAnnotations(map.annotations.filter { !($0 is MapMarkAnnotation) })
            for line in newOthers {
                let points = line.map { AirPathMapView.coordinate($0) }
                map.addOverlay(OtherLine(coordinates: points, count: points.count), level: .aboveLabels)
            }
            for line in newPath {
                let points = line.map { AirPathMapView.coordinate($0) }
                map.addOverlay(PathLine(coordinates: points, count: points.count), level: .aboveLabels)
            }
            map.addAnnotations(newDots.map { DotAnnotation($0) })
            map.addAnnotations(newDots.compactMap { dot in dot.label.map { LabelAnnotation($0, at: dot.spot, rank: dot.rank) } })
        }

        func show(_ new: AirChoice?, home: MapMark?, on map: MKMapView, animated: Bool) {
            guard new != choice else { return }
            choice = new
            map.removeOverlays(map.overlays.filter { $0 is WayLine || $0 is DoubtCircle })
            map.removeAnnotations(map.annotations.filter { ($0 as? LabelAnnotation)?.rank == nil && $0 is LabelAnnotation })
            for case let annotation as DotAnnotation in map.annotations {
                (map.view(for: annotation) as? AirDotView)?.show(annotation.dot, chosen: annotation.dot.index == new?.index)
            }
            guard let new else { return }
            let center = AirPathMapView.coordinate(new.spot)
            map.addOverlay(DoubtCircle(center: center, radius: new.uncertainKm * 1000), level: .aboveLabels)
            let way = new.way.map { AirPathMapView.coordinate($0) }
            if way.count > 1 { map.addOverlay(WayLine(coordinates: way, count: way.count), level: .aboveLabels) }
            map.addAnnotation(LabelAnnotation(new.label, at: new.spot, rank: nil, below: coversHome(center, home: home, on: map)))
            keepInSight(new, home: home, on: map, animated: animated)
        }

        /// Just south of home the hour above the dot would cover the name of home, right of its dot.
        private func coversHome(_ place: CLLocationCoordinate2D, home: MapMark?, on map: MKMapView) -> Bool {
            guard let home else { return false }
            let from = map.convert(home.coordinate, toPointTo: map)
            let to = map.convert(place, toPointTo: map)
            return abs(to.x - from.x) < 110 && to.y > from.y && to.y - from.y < 50
        }

        /// Moves the map when the chosen place or home is not visible.
        private func keepInSight(_ choice: AirChoice, home: MapMark?, on map: MKMapView, animated: Bool) {
            let seen = map.visibleMapRect
            let inner = seen.insetBy(dx: seen.width * 0.04, dy: seen.height * 0.04)
            let place = MKMapPoint(AirPathMapView.coordinate(choice.spot))
            let atHome = home.map { inner.contains(MKMapPoint($0.coordinate)) } ?? true
            guard !inner.contains(place) || !atHome else { return }
            let spots = [choice.spot] + choice.way + (home.map { [AirPathShape.Spot(lat: $0.latitude, lon: $0.longitude)] } ?? [])
            guard let box = AirPathShape.box(spots) else { return }
            map.setVisibleMapRect(RadarOverlay(bounds: box).boundingMapRect, edgePadding: AirPathMapView.padding, animated: animated)
        }

        /// An hour that the edge of the map would cut in two stays away until the map is moved.
        private func hideCutHours(on map: MKMapView) {
            for case let hour as LabelAnnotation in map.annotations where hour.rank != nil {
                guard let view = map.view(for: hour) as? AirLabelView else { continue }
                let at = map.convert(hour.coordinate, toPointTo: map)
                let size = view.bounds.size
                let place = CGRect(
                    x: at.x + view.centerOffset.x - size.width / 2,
                    y: at.y + view.centerOffset.y - size.height / 2,
                    width: size.width,
                    height: size.height
                )
                view.isCut = !map.bounds.contains(place)
            }
        }

        func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) { hideCutHours(on: mapView) }

        func mapView(_ mapView: MKMapView, didAdd views: [MKAnnotationView]) { hideCutHours(on: mapView) }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let circle = overlay as? DoubtCircle {
                let renderer = MKCircleRenderer(circle: circle)
                renderer.fillColor = AirPathMapView.line.withAlphaComponent(0.14)
                renderer.strokeColor = AirPathMapView.line.withAlphaComponent(0.8)
                renderer.lineWidth = 1
                return renderer
            }
            guard let line = overlay as? MKPolyline else { return MKOverlayRenderer(overlay: overlay) }
            let renderer = MKPolylineRenderer(polyline: line)
            renderer.lineJoin = .round
            renderer.lineCap = .round
            if line is WayLine {
                renderer.strokeColor = .white
                renderer.lineWidth = 2
                renderer.lineDashPattern = [2, 6]
            } else if line is PathLine {
                renderer.strokeColor = AirPathMapView.line
                renderer.lineWidth = 3
            } else {
                renderer.strokeColor = UIColor.white.withAlphaComponent(0.4)
                renderer.lineWidth = 1.5
            }
            return renderer
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if let point = annotation as? DotAnnotation {
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: "dot", for: point)
                (view as? AirDotView)?.show(point.dot, chosen: point.dot.index == choice?.index)
                return view
            }
            if let hour = annotation as? LabelAnnotation {
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: "hour", for: hour)
                (view as? AirLabelView)?.show(hour)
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
            guard let point = view.annotation as? DotAnnotation else { return }
            mapView.deselectAnnotation(point, animated: false)
            onSelect?(point.dot.index)
        }
    }
}

/// A small dot in a larger area for the finger; blue where it rains, white and larger when chosen.
final class AirDotView: MKAnnotationView {
    private let ring = UIView()

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        frame = CGRect(x: 0, y: 0, width: 26, height: 26)
        ring.isUserInteractionEnabled = false
        addSubview(ring)
        // dots never hide each other or the labels
        collisionMode = .none
        displayPriority = .required
        canShowCallout = false
        isAccessibilityElement = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("not used")
    }

    func show(_ dot: AirDot, chosen: Bool) {
        let size: CGFloat = chosen ? 17 : (dot.wet ? 11 : 8)
        ring.frame = CGRect(x: (26 - size) / 2, y: (26 - size) / 2, width: size, height: size)
        ring.layer.cornerRadius = size / 2
        ring.layer.borderWidth = chosen ? 3 : 1.5
        ring.layer.borderColor = AirPathMapView.dark.cgColor
        ring.backgroundColor = chosen ? .white : (dot.wet ? AirPathMapView.rain : AirPathMapView.line)
        zPriority = chosen ? .max : .defaultUnselected
    }
}

/// "12 Uhr" above a dot; MapKit hides hours that would cover a more important one.
final class AirLabelView: MKAnnotationView {
    private let label = UILabel()
    private var plate: UIColor?
    /// Not completely on the map: nothing is drawn.
    var isCut = false {
        didSet {
            guard isCut != oldValue else { return }
            label.isHidden = isCut
            backgroundColor = isCut ? .clear : plate
        }
    }

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        label.textAlignment = .center
        addSubview(label)
        layer.cornerRadius = 6
        collisionMode = .rectangle
        canShowCallout = false
        isEnabled = false
        isUserInteractionEnabled = false
        isAccessibilityElement = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("not used")
    }

    func show(_ hour: AirPathMapView.LabelAnnotation) {
        let chosen = hour.rank == nil
        label.text = hour.text
        label.font = .monospacedDigitSystemFont(ofSize: chosen ? 14 : 12, weight: .semibold)
        label.textColor = chosen ? .black : .white
        plate = chosen ? .white : AirPathMapView.dark.withAlphaComponent(0.78)
        // a used view may come back as another hour
        isCut = false
        backgroundColor = plate
        label.sizeToFit()
        let size = CGSize(width: label.frame.width + 10, height: label.frame.height + 4)
        frame = CGRect(origin: frame.origin, size: size)
        label.frame = CGRect(origin: .zero, size: size)
        let away = size.height / 2 + (chosen ? 13 : 8)
        centerOffset = CGPoint(x: 0, y: hour.below ? away : -away)
        displayPriority = chosen ? .required : MKFeatureDisplayPriority(rawValue: Float(900 - 100 * (hour.rank ?? 0)))
        zPriority = chosen ? .max : .defaultUnselected
    }
}
