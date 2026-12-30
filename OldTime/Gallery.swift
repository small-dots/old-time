import SwiftUI

struct Gallery: View {
    @State var visit: Visit
    @State var index: Int
    let completed: (Removal) -> Void
    @State private var pending: Removal?
    @Environment(Journal.self) private var journal
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var zoomed = false
    @State private var toolsVisible = true
    @GestureState(resetTransaction: Transaction(animation: .snappy(duration: 0.26))) private var pull: CGFloat = 0

    private var photos: [Photo] { visit.photos }
    private var showTools: Bool { toolsVisible || voiceOver }
    private var motion: Animation? { reduce ? nil : .snappy(duration: 0.26) }

    var body: some View {
        GeometryReader { bounds in
            let fraction = min(1, pull / max(1, bounds.size.height * 0.32))
            ZStack {
                Color.black.ignoresSafeArea()
                TabView(selection: $index) {
                    ForEach(photos.indices, id: \.self) { n in
                        Group {
                            if abs(n - index) <= 1 {
                                LargePicture(photo: photos[n], active: n == index,
                                             bottomInset: showTools && photos.count > 1 ? 90 : 0, zoomed: $zoomed) {
                                    withAnimation(motion) { toolsVisible.toggle() }
                                }
                            } else { Color.black }
                        }.tag(n)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .scaleEffect(reduce ? 1 : 1 - fraction * 0.12)
                .offset(y: reduce ? 0 : pull)
                .simultaneousGesture(dismissGesture)
                VStack(spacing: 0) {
                    header
                    Spacer()
                    if photos.count > 1 { filmstrip }
                }
                .foregroundStyle(.white)
                .opacity(showTools ? 1 - fraction : 0)
                .allowsHitTesting(showTools && pull == 0)
                .accessibilityHidden(!showTools)
            }
        }
        .confirmRemoval($pending) { result in completed(result); dismiss() }
        .preferredColorScheme(.dark)
        .onChange(of: index) { zoomed = false }
        .sensoryFeedback(.selection, trigger: index)
    }

    private var dismissGesture: some Gesture {
        DragGesture(minimumDistance: 14)
            .updating($pull) { drag, state, transaction in
                let delta = drag.translation
                guard !zoomed, delta.height > abs(delta.width) * 1.4 else { return }
                transaction.animation = nil
                state = delta.height
            }
            .onEnded { drag in
                let delta = drag.translation
                guard !zoomed, delta.height > max(36, abs(delta.width) * 1.4) else { return }
                if delta.height > 100 || drag.predictedEndTranslation.height > 220 { dismiss() }
            }
    }

    private var header: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark").frame(width: 44, height: 44).contentShape(Rectangle())
            }.accessibilityLabel("关闭")
            Spacer()
            VStack(spacing: 3) {
                if let date = visit.date {
                    Text(date.formatted(.dateTime.year().month().day())).font(.subheadline.weight(.semibold))
                }
                Text("\(index + 1) / \(photos.count)").monospacedDigit().font(.caption)
                    .contentTransition(.numericText())
            }.accessibilityElement(children: .combine)
            Spacer()
            Button {
                pending = Removal(visit: visit, indices: [index])
            } label: {
                Image(systemName: "trash").frame(width: 44, height: 44).contentShape(Rectangle())
            }.accessibilityLabel(photos.count == 1 ? "删除整段回忆" : "移除这张照片")
                .disabled(journal.busy)
        }
        .padding(.horizontal, 12).padding(.vertical, 8).padding(.bottom, 24)
        .background(LinearGradient(colors: [.black.opacity(0.86), .clear], startPoint: .top, endPoint: .bottom))
    }

    private var filmstrip: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 2) {
                    ForEach(photos.indices, id: \.self) { n in
                        let chosen = index == n
                        Button {
                            if abs(index - n) == 1 { withAnimation(motion) { index = n } }
                            else { index = n }
                        } label: {
                            Picture(photo: photos[n], pixels: 140)
                                .frame(width: chosen ? 46 : 38, height: chosen ? 56 : 46)
                                .clipShape(.rect(cornerRadius: 7))
                                .overlay {
                                    if chosen {
                                        RoundedRectangle(cornerRadius: 7).strokeBorder(.white, lineWidth: 2)
                                    }
                                }
                                .opacity(chosen ? 1 : 0.73)
                                .frame(width: 46, height: 60)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(n)
                        .accessibilityLabel("第 \(n + 1) 张照片")
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                    }
                }.padding(.horizontal, 14)
            }
            .frame(height: 64).scrollIndicators(.hidden)
            .defaultScrollAnchor(.center, for: .alignment)
            .onAppear { reader.scrollTo(index, anchor: .center) }
            .onChange(of: index) { old, next in
                withAnimation(abs(old - next) < 8 ? motion : nil) {
                    reader.scrollTo(next, anchor: .center)
                }
            }
        }
        .padding(.bottom, 8).padding(.top, 36)
        .background(LinearGradient(colors: [.clear, .black.opacity(0.86)], startPoint: .top, endPoint: .bottom))
    }
}

struct LargePicture: View {
    let photo: Photo
    let active: Bool
    let bottomInset: CGFloat
    @Binding var zoomed: Bool
    let toggleTools: () -> Void
    @State private var image: UIImage?
    @State private var issue: PhotoIssue?
    @State private var progress: Double?
    @State private var loaded = false
    @State private var attempt = 0

    private struct Request: Equatable {
        let photo: Photo
        let active: Bool
        let attempt: Int
    }

    var body: some View {
        ZStack {
            if let image {
                ZoomPhoto(image: image, active: active, zoomed: $zoomed, toggleTools: toggleTools)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("照片").accessibilityAddTraits(.isImage)
            }
            else { Color.clear.contentShape(Rectangle()).onTapGesture(perform: toggleTools) }
            if let issue {
                VStack(spacing: 12) {
                    Text(issue.rawValue).font(.subheadline).multilineTextAlignment(.center)
                    Button("重试", systemImage: "arrow.clockwise") { attempt += 1 }
                        .buttonStyle(.bordered)
                }
                .padding(16).background(.black.opacity(0.78), in: .rect(cornerRadius: 16))
                .padding(24).padding(.bottom, image == nil ? 0 : bottomInset).frame(maxHeight: .infinity, alignment: image == nil ? .center : .bottom)
            } else if !loaded && active {
                HStack {
                    ProgressView().tint(.white)
                    if let progress {
                        Text("正在从 iCloud 加载 \(Int(progress * 100))%").font(.caption.monospacedDigit())
                    }
                }.padding(12).background(.black.opacity(0.6), in: Capsule())
                    .padding(.bottom, 24 + bottomInset).frame(maxHeight: .infinity, alignment: image == nil ? .center : .bottom)
            }
        }
        .foregroundStyle(.white)
        .task(id: Request(photo: photo, active: active, attempt: attempt)) {
            guard active else {
                // Prefetch only a small on-device preview while the next page slides in.
                issue = nil
                image = nil
                let preview = await Images.load(photo, pixels: 480)
                if !Task.isCancelled { image = preview }
                return
            }
            loaded = false
            issue = nil
            progress = nil
            if case .asset = photo, image == nil {
                for size: CGFloat in [1200, 400, 220] {
                    let preview = await Images.load(photo, pixels: size)
                    guard !Task.isCancelled else { return }
                    if let preview { image = preview; break }
                }
            }
            for await event in await Images.fullScreen(photo) {
                guard !Task.isCancelled else { return }
                switch event {
                case .downloading(let value): progress = value
                case .ready(let value): image = value; loaded = true
                case .failed(let failure): issue = failure
                }
            }
        }
    }
}

private struct ZoomPhoto: UIViewRepresentable {
    let image: UIImage
    let active: Bool
    @Binding var zoomed: Bool
    let toggleTools: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> PhotoScrollView {
        let scroll = PhotoScrollView()
        scroll.delegate = context.coordinator
        let single = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.singleTap))
        let double = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.doubleTap(_:)))
        double.numberOfTapsRequired = 2
        single.require(toFail: double)
        scroll.addGestureRecognizer(single)
        scroll.addGestureRecognizer(double)
        return scroll
    }

    func updateUIView(_ scroll: PhotoScrollView, context: Context) {
        context.coordinator.parent = self
        if scroll.photo.image !== image {
            scroll.photo.image = image
            scroll.setNeedsLayout()
        }
    }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        var parent: ZoomPhoto
        init(_ parent: ZoomPhoto) { self.parent = parent }
        @objc func singleTap() { parent.toggleTools() }
        @objc func doubleTap(_ gesture: UITapGestureRecognizer) {
            guard let scroll = gesture.view as? PhotoScrollView else { return }
            let animated = !UIAccessibility.isReduceMotionEnabled
            if scroll.zoomScale > 1.01 {
                scroll.setZoomScale(1, animated: animated)
            } else {
                let point = gesture.location(in: scroll.photo)
                let size = CGSize(width: scroll.bounds.width / 2.5, height: scroll.bounds.height / 2.5)
                scroll.zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                                       width: size.width, height: size.height), animated: animated)
            }
        }
        func viewForZooming(in scrollView: UIScrollView) -> UIView? { (scrollView as? PhotoScrollView)?.photo }
        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            (scrollView as? PhotoScrollView)?.centerImage()
            let enlarged = scrollView.zoomScale > 1.01
            if parent.active && parent.zoomed != enlarged { parent.zoomed = enlarged }
        }
    }
}

// Use the fitted image rectangle as the zoom target, without the black letterbox.
private final class PhotoScrollView: UIScrollView {
    let photo = UIImageView()
    private var fittedSize = CGSize.zero

    init() {
        super.init(frame: .zero)
        contentInsetAdjustmentBehavior = .never
        maximumZoomScale = 5
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        photo.contentMode = .scaleAspectFit
        addSubview(photo)
    }
    required init?(coder: NSCoder) { fatalError("Programmatic view") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let size = photo.image?.size, size.width > 0, size.height > 0,
              bounds.width > 0, bounds.height > 0 else { return }
        let scale = min(bounds.width / size.width, bounds.height / size.height)
        let fit = CGSize(width: size.width * scale, height: size.height * scale)
        guard fit != fittedSize else { return }
        fittedSize = fit
        photo.bounds = CGRect(origin: .zero, size: fit)
        contentSize = photo.frame.size
        centerImage()
    }

    func centerImage() {
        photo.center = CGPoint(x: max(bounds.width, photo.frame.width) / 2,
                               y: max(bounds.height, photo.frame.height) / 2)
    }
}
