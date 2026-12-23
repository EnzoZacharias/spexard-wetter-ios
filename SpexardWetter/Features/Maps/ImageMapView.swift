import MapKit
import SwiftUI
import UIKit

/// A point drawn on a map with a fixed size on the screen: the location, a value or a tapped place.
struct MapMark: Equatable, Identifiable {
    enum Kind { case home, value, pin }

    let id: String
    let kind: Kind
    let latitude: Double
    let longitude: Double
    let text: String

    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
}

final class MapMarkAnnotation: NSObject, MKAnnotation {
    let coordinate: CLLocationCoordinate2D
    let mark: MapMark

    init(_ mark: MapMark) {
        self.mark = mark
        coordinate = mark.coordinate
        super.init()
    }
}

/// Draws the image of the server over the whole overlay; MapKit calls `draw` on background threads.
final class ImageMapRenderer: MKOverlayRenderer {
    private let lock = NSLock()
    private var frameImage: CGImage?
    private let smooth: Bool

    init(overlay: MKOverlay, smooth: Bool) {
        self.smooth = smooth
        super.init(overlay: overlay)
    }

    func show(_ image: CGImage?) {
        lock.lock()
        let changed = frameImage !== image
        frameImage = image
        lock.unlock()
        if changed { setNeedsDisplay() }
    }

    override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in context: CGContext) {
        lock.lock()
        let image = frameImage
        lock.unlock()
        guard let image else { return }
        let target = rect(for: overlay.boundingMapRect)
        context.interpolationQuality = smooth ? .high : .none
        UIGraphicsPushContext(context)
        UIImage(cgImage: image).draw(in: target)
        UIGraphicsPopContext()
    }
}

/// Apple map with one image of the server on `bounds` (Web Mercator) and marks of a fixed size.
/// `size` is the size of the view, so the first visible part is right from the start.
struct ImageMapView: UIViewRepresentable {
    let size: CGSize
    let bounds: RadarResponse.Bounds
    let image: CGImage?
    /// Photographs are smoothed, class colours are not.
    var smooth = false
    var alpha: CGFloat = 1
    var marks: [MapMark] = []
    let accessibilityText: String
    var onTap: ((CLLocationCoordinate2D) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(smooth: smooth, alpha: alpha) }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: CGRect(origin: .zero, size: size))
        map.delegate = context.coordinator
        // the strong style: muted labels are lost on light image colours
        map.preferredConfiguration = MKStandardMapConfiguration(emphasisStyle: .default)
        map.pointOfInterestFilter = .excludingAll
        map.showsCompass = false
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        map.showsUserLocation = false
        map.overrideUserInterfaceStyle = .dark

        let overlay = RadarOverlay(bounds: bounds)
        // below the labels: town names stay readable over the image
        map.addOverlay(overlay, level: .aboveRoads)
        let rect = overlay.boundingMapRect
        let pad = rect.width * 0.2
        map.cameraBoundary = MKMapView.CameraBoundary(mapRect: rect.insetBy(dx: -pad, dy: -pad))
        map.cameraZoomRange = MKMapView.CameraZoomRange(minCenterCoordinateDistance: 12_000, maxCenterCoordinateDistance: 6_000_000)
        map.setVisibleMapRect(rect, animated: false)

        map.isAccessibilityElement = true
        map.accessibilityLabel = accessibilityText
        context.coordinator.image = image
        context.coordinator.onTap = onTap
        context.coordinator.show(marks, on: map)
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        map.addGestureRecognizer(tap)
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        context.coordinator.image = image
        context.coordinator.onTap = onTap
        context.coordinator.renderer?.show(image)
        context.coordinator.show(marks, on: map)
        map.accessibilityLabel = accessibilityText
    }

    @MainActor
    final class Coordinator: NSObject, MKMapViewDelegate {
        let smooth: Bool
        let alpha: CGFloat
        var renderer: ImageMapRenderer?
        var image: CGImage?
        var onTap: ((CLLocationCoordinate2D) -> Void)?
        private var marks: [MapMark] = []

        init(smooth: Bool, alpha: CGFloat) {
            self.smooth = smooth
            self.alpha = alpha
            super.init()
        }

        func show(_ new: [MapMark], on map: MKMapView) {
            guard new != marks else { return }
            marks = new
            map.removeAnnotations(map.annotations.filter { $0 is MapMarkAnnotation })
            map.addAnnotations(new.map { MapMarkAnnotation($0) })
        }

        @objc func tapped(_ gesture: UITapGestureRecognizer) {
            guard let map = gesture.view as? MKMapView else { return }
            let point = gesture.location(in: map)
            onTap?(map.convert(point, toCoordinateFrom: map))
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            guard overlay is RadarOverlay else { return MKOverlayRenderer(overlay: overlay) }
            let new = ImageMapRenderer(overlay: overlay, smooth: smooth)
            new.alpha = alpha
            new.show(image)
            renderer = new
            return new
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard let point = annotation as? MapMarkAnnotation else { return nil }
            let view = mapView.dequeueReusableAnnotationView(withIdentifier: "mark") ?? MKAnnotationView(annotation: point, reuseIdentifier: "mark")
            view.annotation = point
            MapMarkDrawing.fill(view, with: point.mark, on: mapView)
            return view
        }
    }
}

/// The look of the marks: a ring with a label for a place, a small plate for a value.
@MainActor
enum MapMarkDrawing {
    static func fill(_ view: MKAnnotationView, with mark: MapMark, on map: MKMapView) {
        view.subviews.forEach { $0.removeFromSuperview() }
        view.isEnabled = false
        view.canShowCallout = false
        view.isAccessibilityElement = false
        view.displayPriority = .required
        view.zPriority = mark.kind == .value ? .defaultSelected : .max

        let label = UILabel()
        label.text = mark.text
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.textColor = .white
        label.sizeToFit()
        let plate = UIView(frame: CGRect(x: 0, y: 0, width: label.frame.width + 12, height: label.frame.height + 6))
        plate.backgroundColor = UIColor(red: 0.03, green: 0.07, blue: 0.16, alpha: 0.78)
        plate.layer.cornerRadius = 7
        label.frame.origin = CGPoint(x: 6, y: 3)
        plate.addSubview(label)

        if mark.kind == .value {
            view.frame = CGRect(origin: view.frame.origin, size: plate.frame.size)
            view.addSubview(plate)
            view.centerOffset = .zero
            return
        }
        let dot: CGFloat = 14
        let height = max(dot, plate.frame.height)
        let width = dot + 4 + plate.frame.width
        // at the right edge the label goes to the left of the ring, else the map cuts it off
        let x = map.convert(mark.coordinate, toPointTo: map).x
        let toLeft = x - dot / 2 + width > map.bounds.width && x + dot / 2 - width >= 0
        let ring = UIView(frame: CGRect(x: toLeft ? width - dot : 0, y: (height - dot) / 2, width: dot, height: dot))
        ring.backgroundColor = mark.kind == .home ? UIColor.white : UIColor.systemOrange
        ring.layer.cornerRadius = dot / 2
        ring.layer.borderWidth = 3
        ring.layer.borderColor = UIColor(red: 0.03, green: 0.07, blue: 0.16, alpha: 1).cgColor
        plate.frame.origin = CGPoint(x: toLeft ? 0 : dot + 4, y: (height - plate.frame.height) / 2)
        view.frame = CGRect(origin: view.frame.origin, size: CGSize(width: width, height: height))
        view.addSubview(ring)
        view.addSubview(plate)
        // the ring, not the middle of ring and label, sits on the place
        view.centerOffset = CGPoint(x: (width / 2 - dot / 2) * (toLeft ? -1 : 1), y: 0)
    }
}

/// Map card on a scrolling page: the image in its own proportions, rounded like the other cards.
struct ImageMapCard: View {
    let bounds: RadarResponse.Bounds
    let image: CGImage?
    /// Why the image could not be loaded (nil = a spinner stands in while it is missing).
    var problem: String?
    var retry: (() async -> Void)?
    var smooth = false
    var alpha: CGFloat = 1
    var marks: [MapMark] = []
    let accessibilityText: String
    var onTap: ((CLLocationCoordinate2D) -> Void)?

    /// Width to height of the box in Web Mercator.
    private var ratio: CGFloat {
        let rect = RadarOverlay(bounds: bounds).boundingMapRect
        return rect.height > 0 ? CGFloat(rect.width / rect.height) : 1
    }

    var body: some View {
        GeometryReader { geo in
            ImageMapView(
                size: geo.size,
                bounds: bounds,
                image: image,
                smooth: smooth,
                alpha: alpha,
                marks: marks,
                accessibilityText: accessibilityText,
                onTap: onTap
            )
        }
        .aspectRatio(ratio, contentMode: .fit)
        .overlay {
            if let problem {
                MapPictureProblem(text: problem, retry: retry)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.black.opacity(0.6)))
            } else if image == nil {
                ProgressView().tint(.white)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// Why there is no picture, with a button that asks again.
struct MapPictureProblem: View {
    let text: String
    var retry: (() async -> Void)?

    var body: some View {
        HStack(spacing: 10) {
            Text(text).font(.footnote.weight(.semibold))
            if let retry {
                Button("Noch einmal") { Task { await retry() } }
                    .font(.footnote.weight(.semibold))
                    .underline()
                    .buttonStyle(.plain)
            }
        }
        .foregroundStyle(.white)
        .fixedSize(horizontal: false, vertical: true)
    }
}

extension MapMark {
    /// The rounded location of the server with its short name and, if known, the value there.
    @MainActor
    static func home(_ location: MapsResponse.Location?, value: String? = nil) -> MapMark? {
        home(latitude: location?.lat, longitude: location?.lon, label: location?.label, value: value)
    }

    @MainActor
    static func home(latitude: Double?, longitude: Double?, label: String?, value: String?) -> MapMark? {
        guard let latitude, let longitude else { return nil }
        let name = RadarScreen.shortPlace(label)
        return MapMark(id: "home", kind: .home, latitude: latitude, longitude: longitude, text: value.map { "\(name) \($0)" } ?? name)
    }

    /// Screenshots: `-mapPoint 51.3,7.0` taps a place of the map.
    static var launchPoint: CLLocationCoordinate2D? {
        guard let parts = LaunchArgs.value("-mapPoint")?.split(separator: ","), parts.count == 2,
              let lat = Double(parts[0]), let lon = Double(parts[1]) else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }
}

/// Colour classes of a legend with the server's tick values below.
struct ColorClassBar: View {
    let title: String
    let legend: MapsResponse.Legend

    private var classes: [MapsResponse.LegendClass] { legend.classes }

    /// Position 0...1 of a value along the bar of equally wide classes.
    private func position(_ v: Double) -> CGFloat? {
        guard let i = classes.lastIndex(where: { v >= $0.from }) else { return nil }
        let c = classes[i]
        var inside: Double = 0
        if let to = c.to, to > c.from { inside = min((v - c.from) / (to - c.from), 1) }
        return (CGFloat(i) + CGFloat(inside)) / CGFloat(classes.count)
    }

    private func text(_ v: Double) -> String {
        Fmt.number(v, decimals: v.rounded() == v ? 0 : 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
                .opacity(0.85)
            GeometryReader { geo in
                bar(width: geo.size.width)
            }
            .frame(height: 26)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("Von \(text(classes.first?.from ?? 0)) bis über \(text(classes.last?.from ?? 0)) \(legend.unit ?? "")")
    }

    private func bar(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 0) {
                ForEach(classes) { c in
                    Rectangle().fill(MapProbe.color(c.color))
                }
            }
            .frame(height: 10)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            ZStack(alignment: .topLeading) {
                ForEach(legend.ticks ?? [], id: \.self) { v in
                    if let p = position(v) {
                        Text(text(v))
                            .font(.system(size: 11).monospacedDigit())
                            .opacity(0.9)
                            .fixedSize()
                            .position(x: min(max(p * width, 7), width - 10), y: 6)
                    }
                }
            }
            .frame(height: 13)
        }
    }
}
