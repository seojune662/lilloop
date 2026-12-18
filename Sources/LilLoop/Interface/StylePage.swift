import SwiftUI
import LoopArt
import LoopCore

/// Heritage is selected first. Photo, name and pace are always editable,
/// even if a person chose multiple origins or typed their own.
struct StylePage: View {
    @Binding var draft: ProfileDraft
    @Binding var stage: Stage
    let album: PersonalAlbum
    let openPhotos: () -> Void
    let compact: Bool
    let changed: () -> Void
    @State private var overhead = false
    @State private var bright = false
    @FocusState private var focused: Bool
    private var personal: CGImage? { album.pictures[stage]?.image }
    private var looks: [Look] { OriginChoice.gallery.map(\.sample) }
    private func select(_ look: Look) {
        draft.look = look
        draft.features = .preset(look)
        bright = false
        changed()
    }

    var body: some View {
        GeometryReader { proxy in
            HStack(alignment: .top, spacing: compact ? 20 : 26) {
                preview.frame(width: proxy.size.width * 0.42)
                VStack(alignment: .leading, spacing: compact ? 10 : 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("이름").font(.headline)
                        HStack(spacing: 8) {
                            TextField("이름", text: $draft.name, prompt: Text("열 글자까지"))
                                .textFieldStyle(.roundedBorder).labelsHidden().focused($focused)
                                .accessibilityLabel("이름")
                                .onChange(of: draft.name) { _, text in
                                    if text.count > 10 { draft.name = String(text.prefix(10)) }
                                }
                            Button {
                                let names = [
                                    "Milo", "River", "Sol", "Lola", "Lumi", "Noa", "Kai", "Alma", "Elio", "Uma", "Zuri",
                                    "Nico", "Maya", "Indie", "Rio",
                                ]
                                draft.name = names.filter { $0 != draft.name }.randomElement() ?? "Sol"
                            } label: {
                                Label("추천", systemImage: "dice")
                            }
                            .help("이름 추천")
                        }
                    }
                    HStack(alignment: .firstTextBaseline) {
                        Text("모습").font(.headline)
                        Text(personal == nil ? "배경과 상관없이 고를 수 있습니다." : "이 시기는 등록한 내 사진으로 표시됩니다.").caption()
                        Spacer()
                        Button {
                            select(looks.filter { $0 != draft.look }.randomElement() ?? .fifth)
                        } label: {
                            Label("무작위", systemImage: "shuffle")
                        }
                        .controlSize(.small)
                    }
                    GeometryReader { geo in
                        let gap: CGFloat = 8
                        let w = (geo.size.width - gap * 3) / 4, h = (geo.size.height - gap * 2) / 3
                        Grid(horizontalSpacing: gap, verticalSpacing: gap) {
                            ForEach(0..<3, id: \.self) { row in
                                GridRow {
                                    ForEach(0..<4, id: \.self) { col in
                                        let index = row * 4 + col
                                        let look = looks[index]
                                        let selected = draft.look == look
                                        ChoiceTile(selected: selected) {
                                            select(look)
                                        } label: {
                                            Photo(.baby, look: look)
                                                .frame(width: max(8, w - 12), height: max(8, h - 12))
                                                .frame(width: w, height: h)
                                                .overlay(alignment: .topTrailing) {
                                                    if selected {
                                                        Image(systemName: "checkmark.circle.fill")
                                                            .font(.system(size: 15))
                                                            .symbolRenderingMode(.palette)
                                                            .foregroundStyle(.white, Color.accentColor).padding(5)
                                                    }
                                                }
                                        }
                                        .accessibilityLabel("모습 \(index + 1) · \(look.description)")
                                    }
                                }
                            }
                        }
                    }
                    HStack {
                        Button(action: openPhotos) {
                            Label(
                                album.index == nil ? "내 사진 사용…" : "내 사진 \(album.selection.fileIDs.count)장…",
                                systemImage: "photo.on.rectangle")
                        }
                        Spacer()
                        Label("이 Mac에만 보관", systemImage: "lock").caption()
                    }
                }
            }
        }
        .onAppear {
            if !looks.contains(draft.look) { select(.first) }
        }
    }

    private var preview: some View {
        VStack(spacing: 10) {
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height
                let size = min(w * 0.84, h * (stage == .baby ? 0.64 : 0.78))
                let ground = h * 0.9
                ZStack(alignment: .top) {
                    SceneBackdrop(horizon: 0.76)
                    if !overhead || personal != nil {
                        GroundShadow(width: size * (stage == .baby ? 0.62 : 0.3), seated: stage == .baby)
                            .position(x: w / 2, y: ground - 2)
                    }
                    Button {
                        bright.toggle()
                    } label: {
                        Group {
                            if personal != nil {
                                Photo(.portrait(stage.id), look: draft.look, personal: personal)
                            } else if overhead,
                                let snap = Art.photo(
                                    PortraitPose(stage, .floor, bright ? .lookUp : .travel, tick: 0), look: draft.look)
                            {
                                Image(decorative: snap.image, scale: 1).resizable().interpolation(.high)
                                    .aspectRatio(contentMode: .fit)
                                    .frame(width: size * 0.84, height: size * 0.84)
                            } else {
                                let picture: ArtFrame =
                                    bright ? (stage == .baby ? .feeling(1) : .point(stage.id)) : .portrait(stage.id)
                                Photo(picture, look: draft.look)
                            }
                        }
                        .frame(width: size, height: size, alignment: overhead && personal == nil ? .center : .bottom)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel("표정 바꾸기").help("클릭해서 표정 바꾸기")
                    .disabled(personal != nil)
                    .position(x: w * 0.5, y: ground - size * 0.5)
                    HStack {
                        VStack(alignment: .leading, spacing: 5) {
                            StatusTag(stage == .baby ? "생후 8개월" : "\(stage.firstYear)세")
                            if stage == .baby && personal == nil {
                                Text(draft.look.prefersPlaySuit ? "놀이할 때 흰 실내복" : "첫 모습은 기저귀 차림")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if personal == nil {
                            Toggle(
                                isOn: Binding(
                                    get: { overhead },
                                    set: {
                                        overhead = $0; bright = false
                                    })
                            ) {
                                Label("위에서 보기", systemImage: "arrow.down.to.line")
                            }
                            .toggleStyle(.button).controlSize(.small)
                        } else {
                            StatusTag("내 사진", tint: .blue)
                        }
                    }
                    .padding(10)
                }
                .frame(width: w, height: h)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            Picker(
                "나이",
                selection: Binding(
                    get: { stage },
                    set: {
                        stage = $0; bright = false
                    })
            ) {
                ForEach(Stage.allCases) { item in
                    Text(item == .baby ? "8개월" : "\(item.firstYear)세").tag(item)
                }
            }
            .pickerStyle(.segmented).labelsHidden()
        }
    }
}
