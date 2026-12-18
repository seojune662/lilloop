import SwiftUI
import LoopCore
import LoopArt

struct WorldPage: View {
    @Binding var draft: ProfileDraft
    @Binding var options: DesktopOptions
    let album: PersonalAlbum
    @Binding var event: FamilyMoment?
    let compact: Bool
    /// Present only on the very first setup of the packaged application.
    var login: Binding<Bool>? = nil
    var automatic: Binding<Bool>? = nil
    @State private var stage: Stage = .baby
    @State private var fixed = Pace.standard
    var body: some View {
        GeometryReader { geo in
            HStack(alignment: .top, spacing: compact ? 20 : 26) {
                preview.frame(width: geo.size.width * 0.44)
                ScrollView {
                    VStack(alignment: .leading, spacing: compact ? 12 : 16) {
                        if let automatic {
                            VStack(alignment: .leading, spacing: 5) {
                                Toggle("화면 자동 인식", isOn: automatic)
                                Text("화면 기록을 한 번 허용하면 보이는 글줄, 버튼, 카드가 발판이 됩니다. 화면은 이 Mac에서만 분석합니다.")
                                    .caption().fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("시점").font(.headline)
                            Picker(
                                "시점",
                                selection: Binding(
                                    get: { options.view },
                                    set: {
                                        options.view = $0; event = nil
                                    })
                            ) {
                                ForEach(SurfaceView.allCases, id: \.self) { view in
                                    Text("\(view.title) — \(view.subtitle)").tag(view)
                                }
                            }
                            .pickerStyle(.radioGroup).labelsHidden()
                            if options.view == .floor {
                                Toggle(
                                    "바닥 전체를 이동",
                                    isOn: Binding(
                                        get: { options.usesWholeFloor }, set: { options.floorEdgeOnly = !$0 }))
                                Text(
                                    options.usesWholeFloor
                                        ? "화면 어디든 내려놓을 수 있어요. 걸을 때는 정수리가 보입니다."
                                        : "바닥에서는 위에서 보이고, 창이나 박스 위에 놓으면 옆에서 보입니다."
                                )
                                .caption().fixedSize(horizontal: false, vertical: true)
                            } else {
                                Text("창 위로 끌어 놓으면 가장자리에 걸터앉고, 빈 곳에서는 아래 발판까지 떨어집니다.")
                                    .caption().fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline) {
                                Text("성장 속도").font(.headline)
                                Spacer()
                                Text("생후 8개월부터 걸리는 시간").caption()
                            }
                            VStack(spacing: 0) {
                                ForEach(Pace.suggested, id: \.self) { pace in
                                    paceRow(pace.title, selected: draft.pace == pace) {
                                        draft.pace = pace
                                    } trailing: {
                                        Text(
                                            "19세 \(Format.milestone(19, at: pace)) · 65세 \(Format.milestone(65, at: pace))"
                                        )
                                        .caption().lineLimit(1).minimumScaleFactor(0.8)
                                    }
                                    Divider()
                                }
                                paceRow("일정한 속도", selected: Pace.fixed.contains(draft.pace)) {
                                    draft.pace = fixed
                                } trailing: {
                                    Picker(
                                        "일정한 속도",
                                        selection: Binding(
                                            get: { Pace.fixed.contains(draft.pace) ? draft.pace : fixed },
                                            set: {
                                                fixed = $0; draft.pace = $0
                                            })
                                    ) {
                                        ForEach(Pace.fixed, id: \.self) { value in Text(value.title).tag(value) }
                                    }
                                    .labelsHidden().fixedSize()
                                }
                            }
                            .card(2)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Toggle("들고 놓을 때 소리", isOn: $options.sounds)
                            if let login {
                                Toggle("로그인 시 LIL LOOP 열기", isOn: login)
                            }
                            Text(
                                login == nil
                                    ? "앱을 꺼 둔 동안에도 나이는 흐릅니다."
                                    : "창을 닫아도 메뉴 막대에서 계속 실행됩니다."
                            )
                            .caption().fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.trailing, 2)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
    }

    private func paceRow<Trailing: View>(
        _ title: String, selected: Bool, action: @escaping () -> Void, @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(spacing: 8) {
            Button(action: action) {
                HStack(spacing: 8) {
                    Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                        .foregroundStyle(selected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.tertiary))
                    Text(title).lineLimit(1)
                    Spacer(minLength: 2)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
            trailing()
        }
        .padding(.vertical, 6).padding(.horizontal, 2)
    }

    private var preview: some View {
        VStack(spacing: 10) {
            GeometryReader { g in
                let w = g.size.width, h = g.size.height
                ZStack {
                    SceneBackdrop(horizon: 1)
                    if let event {
                        Photo(.family(event.id), look: draft.look, personal: album.snapshots[event]?.image)
                            .environment(\.loopLook, draft.look)
                            .frame(width: min(w * 0.8, h * 0.7), height: h * 0.7)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
                    } else {
                        WorldSample(view: options.view, look: draft.look, stage: stage, whole: options.usesWholeFloor)
                            .frame(width: w, height: h)
                            .id("\(stage.id)-\(options.view.rawValue)-\(options.usesWholeFloor)")
                    }
                    VStack {
                        HStack {
                            let age = event?.age ?? stage.firstYear
                            StatusTag(
                                event?.title ?? (stage == .baby ? "생후 8개월" : "\(stage.firstYear)세 · \(stage.title)"))
                            Spacer()
                            StatusTag(age == 0 ? "첫날" : "\(Format.milestone(age, at: draft.pace)) 뒤", tint: .blue)
                        }
                        Spacer()
                    }
                    .padding(10)
                }
                .frame(width: w, height: h)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            HStack(spacing: 8) {
                Picker("미리보기", selection: Binding(get: { event != nil }, set: { event = $0 ? (event ?? .birth) : nil }))
                {
                    Text("데스크톱").tag(false)
                    Text("가족").tag(true)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                if event != nil {
                    Picker("가족", selection: Binding(get: { event ?? .birth }, set: { event = $0 })) {
                        ForEach(FamilyMoment.allCases) { value in
                            Text(["만남", "출산", "소풍", "손주"][value.id]).tag(value)
                        }
                    }
                    .pickerStyle(.segmented).labelsHidden()
                } else {
                    Picker("나이", selection: $stage) {
                        ForEach(Stage.allCases) { s in
                            Text(s == .baby ? "8개월" : "\(s.firstYear)세").tag(s)
                        }
                    }
                    .pickerStyle(.menu).labelsHidden().fixedSize()
                    Spacer(minLength: 0)
                }
            }
        }
    }
}

/// The player can try both cameras, a grip and a drop without advancing the
/// game clock, opening a desktop panel, or reading any other application.
private struct WorldSample: View {
    let view: SurfaceView
    let look: Look
    let stage: Stage
    let whole: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.controlActiveState) private var active
    @State private var epoch = Date()
    @State private var pointer: CGPoint?
    @State private var landed: CGPoint?
    @State private var onBox = false
    @State private var last: Date?
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let y = h * 0.6
            let d = min(w * 0.36, h * 0.34)
            let floor = view == .floor
            let rim =
                pointer.map {
                    !floor && $0.x > w * 0.15 && $0.x < w * 0.85 && $0.y > y - d * 0.47 && $0.y < y + h * 0.26
                } ?? false
            ZStack {
                // A stand-in window, drawn with the same neutral fills as the rest of the app.
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 4) {
                        ForEach(0..<3, id: \.self) { _ in
                            Circle().fill(Color.primary.opacity(0.18)).frame(width: 7, height: 7)
                        }
                        Spacer()
                    }
                    HStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 5).fill(Color.primary.opacity(0.1)).frame(width: w * 0.15)
                        VStack(alignment: .leading, spacing: 7) {
                            Capsule().fill(Color.primary.opacity(0.16)).frame(height: 5)
                            Capsule().fill(Color.primary.opacity(0.1)).frame(height: 5)
                            Capsule().fill(Color.primary.opacity(0.1)).frame(width: w * 0.2, height: 5)
                        }
                    }
                }
                .padding(11).frame(width: w * 0.68, height: h * 0.26)
                .background(
                    Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.primary.opacity(0.12))
                )
                .shadow(color: .black.opacity(0.14), radius: 8, y: 4)
                .position(x: w * 0.5, y: y + h * 0.13)
                if let pointer, rim {
                    Capsule().fill(.mint).frame(width: d * 0.82, height: 4)
                        .overlay(Capsule().strokeBorder(.white.opacity(0.7), lineWidth: 1))
                        .position(x: min(w * 0.84 - d * 0.41, max(w * 0.16 + d * 0.41, pointer.x)), y: y)
                }
                TimelineView(.animation(minimumInterval: 1 / 24, paused: reduced || active == .inactive)) { time in
                    let t = reduced ? 0 : time.date.timeIntervalSince(epoch)
                    let held = pointer != nil
                    let placed = last.map { time.date.timeIntervalSince($0) < 3.4 } ?? false
                    let seated = onBox && placed && !floor
                    let tick = Int(t * (held ? 15 : 27))
                    let mood: Motion = held ? .lift : (placed ? (floor ? .lookUp : seated ? .sit : .smile) : .travel)
                    let camera: SurfaceView = held ? .wall : view
                    if let img = Art.photo(PortraitPose(stage, camera, mood, tick: tick), look: look) {
                        let a = t * 0.86
                        let moving = CGPoint(
                            x: w * (0.5 + 0.256 * sin(a)),
                            y: floor ? (whole ? h * (0.5 + 0.18 * cos(a)) : h * 0.724) : y)
                        let place = pointer ?? (placed ? (landed ?? moving) : moving)
                        let rotation: Double =
                            held
                            ? 0.15 * sin(t * 7)
                            : (floor && !placed ? atan2(cos(a) * w * 0.256, whole ? -sin(a) * h * 0.18 : 0.001) : 0)
                        let center = held || (placed && !seated && !floor)
                        let off = CGPoint(x: (center ? 0 : img.rect.midX * d), y: -(center ? 0 : img.rect.midY * d))
                        let flip: CGFloat = !floor && !held && !placed && cos(a) < 0 ? -1 : 1
                        ZStack {
                            if !floor && !held {
                                Ellipse().fill(Color.black.opacity(0.2)).frame(
                                    width: img.rect.width * d * 0.74, height: 8
                                )
                                .blur(radius: 4).position(x: place.x, y: place.y + (center ? d * 0.416 : 0))
                            }
                            Image(decorative: img.image, scale: 1).resizable().interpolation(.high)
                                .frame(width: img.rect.width * d, height: img.rect.height * d)
                                .scaleEffect(x: flip, y: 1).rotationEffect(.radians(-rotation))
                                .shadow(color: .black.opacity(0.18), radius: 3, x: 1, y: 3)
                                .position(
                                    x: place.x + off.x * flip * cos(rotation) + off.y * sin(rotation),
                                    y: place.y + off.y * cos(rotation) - off.x * flip * sin(rotation))
                            if held {
                                StatusTag("으아아악!")
                                    .position(x: min(w - 45, max(45, place.x)), y: max(56, place.y - d * 0.66))
                            }
                            Text(
                                held
                                    ? (rim ? "손을 놓으면 여기에 앉습니다" : "원하는 곳에 놓으십시오")
                                    : (floor
                                        ? (whole ? "화면 어디로든 끌어서 놓을 수 있습니다" : "아래쪽으로 끌어서 놓을 수 있습니다")
                                        : "윈도우 위로 끌어서 앉힐 수 있습니다")
                            )
                            .caption().position(x: w * 0.5, y: h - 14)
                        }
                    }
                }
            }
            .frame(width: w, height: h).contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 3).onChanged { value in
                    let p = value.location
                    pointer = CGPoint(
                        x: max(d * 0.45, min(w - d * 0.45, p.x)), y: max(40 + d * 0.30, min(h - d * 0.4, p.y)))
                }.onEnded { _ in
                    guard var p = pointer else { return }
                    onBox = !floor && p.x > w * 0.15 && p.x < w * 0.85 && p.y > y - d * 0.47 && p.y < y + h * 0.26
                    if onBox { p.y = y; p.x = min(w * 0.84 - d * 0.25, max(w * 0.16 + d * 0.25, p.x)) }
                    if floor && !whole { p.y = h * 0.724 }
                    landed = p; last = Date(); pointer = nil
                })
        }
    }
}
