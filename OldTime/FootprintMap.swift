import SwiftUI
import MapKit

enum AtlasTheme: String, CaseIterable {
    case indigo, mist, aerial

    var title: String {
        switch self {
        case .indigo: "靛蓝夜幕"
        case .mist: "薄雾青瓷"
        case .aerial: "卫星影像"
        }
    }
    var symbol: String {
        switch self {
        case .indigo: "moon.stars"
        case .mist: "cloud.fog"
        case .aerial: "globe.asia.australia"
        }
    }

    @MainActor func apply(to map: MKMapView) {
        map.removeOverlays(map.overlays.filter { $0 is AtlasPaper })
        map.overrideUserInterfaceStyle = self == .mist ? .light : .dark
        if self == .aerial {
            let style = MKHybridMapConfiguration(elevationStyle: .flat)
            style.pointOfInterestFilter = .excludingAll
            map.preferredConfiguration = style
        } else {
            let style = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
            style.pointOfInterestFilter = .excludingAll
            map.preferredConfiguration = style
            map.addOverlay(AtlasPaper(night: self == .indigo), level: .aboveRoads)
        }
    }
}

// Draw the wash below place names and pins. The registration marks share
// the map's projected coordinates so they move with the streets.
private final class AtlasPaper: NSObject, MKOverlay {
    let coordinate = CLLocationCoordinate2D(latitude: 0, longitude: 0)
    let boundingMapRect = MKMapRect.world
    let night: Bool
    init(night: Bool) { self.night = night }
}

private final class PaperRenderer: MKOverlayRenderer {
    override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in ctx: CGContext) {
        guard let paper = overlay as? AtlasPaper, zoomScale > 0 else { return }
        let area = rect(for: mapRect)
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.clip(to: area)
        if paper.night {
            ctx.setFillColor(red: 0.12, green: 0.16, blue: 0.40, alpha: 0.40)
            ctx.setStrokeColor(red: 0.79, green: 0.85, blue: 1, alpha: 0.26)
        } else {
            ctx.setFillColor(red: 0.56, green: 0.83, blue: 0.80, alpha: 0.23)
            ctx.setStrokeColor(red: 0.13, green: 0.35, blue: 0.39, alpha: 0.22)
        }
        ctx.fill(area)
        let spacing = pow(2, round(log2(104 / zoomScale)))
        let r = 2.6 / zoomScale
        ctx.setLineWidth(0.8 / zoomScale)
        for x in stride(from: floor(area.minX / spacing) * spacing, through: area.maxX + r, by: spacing) {
            for y in stride(from: floor(area.minY / spacing) * spacing, through: area.maxY + r, by: spacing) {
                ctx.move(to: CGPoint(x: x-r, y: y))
                ctx.addLine(to: CGPoint(x: x+r, y: y))
                ctx.move(to: CGPoint(x: x, y: y-r))
                ctx.addLine(to: CGPoint(x: x, y: y+r))
            }
        }
        ctx.strokePath()
    }
}

final class VisitPin: NSObject, MKAnnotation {
    let item: Visit
    let coordinate: CLLocationCoordinate2D

    init(_ item: Visit, at location: Point) {
        self.item = item
        coordinate = location.coordinate
    }
}

final class PrintView: MKAnnotationView {
    private let anchor = UIView()
    private let imageBox = UIImageView()
    private let count = UILabel()
    private var load: Task<Void, Never>?
    private var highlightedPin = false

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        bounds.size = CGSize(width: 54, height: 54)
        centerOffset = CGPoint(x: 0, y: -36)
        anchor.frame = CGRect(x: 23, y: 59, width: 8, height: 8)
        anchor.backgroundColor = .white
        anchor.layer.cornerRadius = 4
        anchor.layer.borderWidth = 1.5
        anchor.layer.borderColor = Palette.indigo.cgColor
        anchor.isUserInteractionEnabled = false
        addSubview(anchor)
        layer.cornerRadius = 15
        layer.cornerCurve = .continuous
        layer.shadowOpacity = 0.27
        layer.shadowRadius = 5
        layer.shadowOffset = CGSize(width: 0, height: 3)
        imageBox.frame = bounds.insetBy(dx: 3, dy: 3)
        imageBox.contentMode = .scaleAspectFill
        imageBox.clipsToBounds = true
        imageBox.layer.cornerCurve = .continuous
        imageBox.layer.cornerRadius = 12
        imageBox.tintColor = .secondaryLabel
        imageBox.backgroundColor = .secondarySystemBackground
        addSubview(imageBox)
        count.font = .monospacedDigitSystemFont(ofSize: 11, weight: .bold)
        count.textColor = .white
        count.backgroundColor = Palette.indigo
        count.layer.cornerRadius = 10
        count.layer.borderWidth = 1.5
        count.layer.borderColor = UIColor.white.cgColor
        count.clipsToBounds = true
        count.textAlignment = .center
        addSubview(count)
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("Programmatic view") }

    override func prepareForReuse() {
        super.prepareForReuse()
        load?.cancel()
        imageBox.image = nil
    }

    func configure(_ visit: Visit, total: Int, active: Bool, animated: Bool = false) {
        load?.cancel()
        if !animated { imageBox.image = UIImage(systemName: "photo") }
        count.text = total > 999 ? "999+" : "\(total)"
        count.frame = CGRect(x: 39, y: -6, width: max(20, count.intrinsicContentSize.width + 10), height: 20)
        count.isHidden = total < 2
        accessibilityLabel = "\(visit.heading)，\(total) 张照片"
        style(active, animated: animated)
        if let cover = visit.photos.first {
            load = Task { [weak self] in
                let image = await Images.load(cover, pixels: 200)
                guard !Task.isCancelled, let self else { return }
                let picture = image ?? UIImage(systemName: "photo")
                if animated && !UIAccessibility.isReduceMotionEnabled {
                    UIView.transition(with: imageBox, duration: 0.2,
                                      options: [.transitionCrossDissolve, .beginFromCurrentState]) {
                        self.imageBox.image = picture
                    }
                } else { imageBox.image = picture }
            }
        }
    }

    func style(_ active: Bool, animated: Bool) {
        guard active != highlightedPin || !animated else { return }
        highlightedPin = active
        zPriority = active ? .max : .defaultUnselected
        let tint = UIColor(Palette.accent)
        backgroundColor = active ? tint : .white
        layer.shadowColor = active ? Palette.indigo.cgColor : UIColor.black.cgColor
        layer.shadowOpacity = active ? 0.65 : 0.28
        layer.shadowRadius = active ? 10 : 5
        anchor.layer.borderColor = active ? UIColor.white.cgColor : Palette.indigo.cgColor
        anchor.backgroundColor = active ? Palette.indigo : .white
        anchor.layer.shadowColor = tint.cgColor
        anchor.layer.shadowRadius = 0
        anchor.layer.shadowOffset = .zero
        anchor.layer.shadowOpacity = active ? 0.32 : 0
        anchor.layer.shadowPath = UIBezierPath(ovalIn: anchor.bounds.insetBy(dx: -6, dy: -6)).cgPath
        let apply = {
            // Keep the dot at the exact coordinate while scaling the photo above it.
            let scale: CGFloat = active ? 1.18 : 1
            self.transform = CGAffineTransform(translationX: 0, y: self.centerOffset.y * (scale - 1))
                .scaledBy(x: scale, y: scale)
        }
        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(withDuration: 0.32, delay: 0, usingSpringWithDamping: 0.72,
                           initialSpringVelocity: 0, options: [.beginFromCurrentState], animations: apply)
        } else { apply() }
    }
}

struct FootprintMap: UIViewRepresentable {
    let theme: AtlasTheme
    let visits: [Visit]
    let version: UUID
    let year: Int?
    let cumulative: Bool
    let selected: String?
    let camera: UUID
    let focus: Bool
    let topInset: CGFloat
    let choose: (Visit) -> Void
    let group: ([Visit]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.showsCompass = false
        map.layoutMargins = UIEdgeInsets(top: 0, left: 0, bottom: 30, right: 0)
        map.isRotateEnabled = false
        map.delegate = context.coordinator
        theme.apply(to: map)
        map.register(PrintView.self, forAnnotationViewWithReuseIdentifier: "visit")
        map.register(PrintView.self, forAnnotationViewWithReuseIdentifier: "group")
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        let model = context.coordinator
        let old = model.parent
        model.parent = self
        if old.theme != theme { theme.apply(to: map) }
        let changed = model.version != version || old.year != year || old.cumulative != cumulative
        if changed {
            model.version = version
            let retained = Set(visits.map(\.id))
            let removed = model.pins.values.filter { !retained.contains($0.item.id) }
            removed.forEach { model.pins.removeValue(forKey: $0.item.id) }
            var added: [VisitPin] = []
            var replaced = removed
            for item in visits {
                guard let point = item.point, model.pins[item.id]?.item != item else { continue }
                let new = VisitPin(item, at: point)
                if let prior = model.pins.updateValue(new, forKey: item.id) { replaced.append(prior) }
                added.append(new)
            }
            if !replaced.isEmpty { map.removeAnnotations(replaced) }
            if !added.isEmpty { map.addAnnotations(added) }
        }
        if selected != old.selected {
            for id in [old.selected, selected].compactMap({ $0 }) {
                if let annotation = model.pins[id], let view = map.view(for: annotation) as? PrintView {
                    view.style(id == selected, animated: true)
                }
            }
            model.refreshClusters(previous: old.selected)
        }
        guard model.camera != camera else { return }
        let animate = model.camera != nil && !UIAccessibility.isReduceMotionEnabled
        model.camera = camera
        if focus, let selected, let pin = model.pins[selected] {
            let span = max(750, min(4500, map.region.span.latitudeDelta * 111_000))
            map.setRegion(MKCoordinateRegion(center: pin.coordinate, latitudinalMeters: span,
                                            longitudinalMeters: span), animated: animate)
        } else if !model.pins.isEmpty {
            model.fit(Array(model.pins.values), on: map, animated: animate)
        }
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var parent: FootprintMap
        var version: UUID?
        var camera: UUID?
        var pins: [String: VisitPin] = [:]
        private let clusters = NSHashTable<PrintView>.weakObjects()
        init(_ parent: FootprintMap) { self.parent = parent }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            PaperRenderer(overlay: overlay)
        }

        func fit(_ annotations: [VisitPin], on map: MKMapView, animated: Bool) {
            var rect = MKMapRect.null
            for pin in annotations {
                let m = MKMapPoint(pin.coordinate)
                let extra = MKMapPointsPerMeterAtLatitude(pin.coordinate.latitude) * 220
                rect = rect.union(MKMapRect(x: m.x - extra, y: m.y - extra,
                                           width: extra * 2, height: extra * 2))
            }
            map.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: parent.topInset + 130, left: 52, bottom: 52, right: 52),
                                  animated: animated)
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            let members: [VisitPin]
            let cluster = annotation as? MKClusterAnnotation
            if let cluster { members = cluster.memberAnnotations.compactMap { $0 as? VisitPin } }
            else if let pin = annotation as? VisitPin { members = [pin] }
            else { return nil }
            let identifier = cluster == nil ? "visit" : "group"
            let view = mapView.dequeueReusableAnnotationView(withIdentifier: identifier, for: annotation) as! PrintView
            view.clusteringIdentifier = cluster == nil ? "nearby" : nil
            if cluster != nil { clusters.add(view) }
            configure(view, members: members, animated: false)
            return view
        }

        // A selection change alone doesn't cause MapKit to dequeue a new cluster.
        func refreshClusters(previous: String?) {
            for view in clusters.allObjects where view.superview != nil {
                guard let cluster = view.annotation as? MKClusterAnnotation else { continue }
                let members = cluster.memberAnnotations.compactMap { $0 as? VisitPin }
                guard members.contains(where: { $0.item.id == previous || $0.item.id == parent.selected }) else { continue }
                configure(view, members: members, animated: true)
            }
        }

        private func configure(_ view: PrintView, members: [VisitPin], animated: Bool) {
            let active = members.first { $0.item.id == parent.selected }
            guard let cover = active ?? members.max(by: {
                ($0.item.date ?? .distantPast) < ($1.item.date ?? .distantPast)
            }) else { return }
            view.configure(cover.item, total: members.reduce(0) { $0 + $1.item.photos.count },
                           active: active != nil, animated: animated)
        }

        func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
            guard let annotation = view.annotation else { return }
            mapView.deselectAnnotation(annotation, animated: false)
            if let pin = annotation as? VisitPin {
                parent.choose(pin.item)
            } else if let group = annotation as? MKClusterAnnotation {
                let list = group.memberAnnotations.compactMap { $0 as? VisitPin }
                guard let first = list.first?.item.point else { return }
                if list.allSatisfy({ ($0.item.point?.meters(to: first) ?? 0) < 120 })
                    || mapView.region.span.latitudeDelta < 0.01 {
                    parent.group(list.map(\.item).sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) })
                } else {
                    fit(list, on: mapView, animated: !UIAccessibility.isReduceMotionEnabled)
                }
            }
        }
    }
}
