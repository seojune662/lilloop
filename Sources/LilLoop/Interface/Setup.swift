import SwiftUI
import LoopCore
import LoopArt

/// What takes the window's place while there is no character yet, and while
/// the baby's look is being changed.
struct FirstMeeting: View {
    let mode: SetupMode
    let game: Game
    let now: Date
    var photos = PersonalAlbum()
    var body: some View {
        if mode == .edit {
            LookEditor(game: game, now: now, photos: photos)
        } else {
            Welcome(mode: mode, game: game)
        }
    }
}

/// 사용자 결정(2026-12-18): 처음 열면 이름만 적는다. 무료로 시작하는 캐릭터는 고양이와
/// 아기 중 하나이고, 고르지 않아도 고양이로 시작한다.
private struct Welcome: View {
    @Environment(Model.self) private var model
    let mode: SetupMode
    @State private var name: String
    @State private var starter = DesktopActor.starters[0]
    @State private var look: Look
    @FocusState private var typing: Bool

    init(mode: SetupMode, game: Game) {
        self.mode = mode
        _name = State(initialValue: mode == .firstMeeting && !game.hasPlayHistory ? "" : game.companion.name)
        // No face is the default one. The tile shows the baby that will arrive.
        _look = State(initialValue: game.companion.identity?.look ?? Look.natural.randomElement() ?? .first)
    }

    private var clean: String { String(CharacterIdentity.clean(name).prefix(10)) }
    private var returning: Bool { mode == .previousVersion }
    private func start() {
        guard !clean.isEmpty else { return }
        // An earlier save keeps the character it wore; there is nothing to choose.
        if returning { model.resume(name: clean) } else { model.begin(name: clean, with: starter, look: look) }
    }

    var body: some View {
        VStack(spacing: 26) {
            VStack(spacing: 6) {
                Text("LIL LOOP").font(.largeTitle.weight(.semibold))
                Text(returning ? "이름을 확인하면 쓰던 캐릭터로 이어서 시작합니다." : "화면 위에서 지내는 캐릭터입니다. 이름을 정하면 바로 시작합니다.")
                    .hint()
            }
            TextField("이름", text: $name, prompt: Text("캐릭터 이름"))
                .textFieldStyle(.roundedBorder).controlSize(.large).multilineTextAlignment(.center)
                .frame(width: 240).focused($typing)
                .accessibilityLabel("캐릭터 이름")
                .onSubmit { start() }
                .onChange(of: name) { _, text in
                    if text.count > 10 { name = String(text.prefix(10)) }
                }
            VStack(spacing: 10) {
                if !returning {
                    HStack(spacing: 12) {
                        ForEach(DesktopActor.starters) { choice in
                            StarterTile(actor: choice, look: look, selected: starter == choice) { starter = choice }
                        }
                    }
                }
                Text(
                    returning
                        ? "이름, 캐릭터, 모습, 기록은 그대로 이어집니다. 다른 캐릭터는 스토어에서 고를 수 있습니다."
                        : "둘 중 하나로 무료로 시작합니다. 다른 캐릭터는 나중에 스토어에서 고를 수 있습니다."
                )
                .caption()
            }
            Button(returning ? "이어서 시작" : "시작") { start() }
                .buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction)
                .disabled(clean.isEmpty)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("LIL LOOP")
        .onAppear { typing = true }
    }
}

private struct StarterTile: View {
    let actor: DesktopActor
    let look: Look
    let selected: Bool
    let action: () -> Void
    var body: some View {
        ChoiceTile(selected: selected, action: action) {
            VStack(spacing: 6) {
                ActorPicture(actor: actor, stage: .baby, look: look, pixels: 320)
                    .frame(width: 132, height: 108, alignment: .bottom)
                Text(actor.title).font(.headline)
                Text("무료").caption()
            }
            .padding(.top, 14).padding(.bottom, 10)
            .frame(width: 172)
            .overlay(alignment: .topTrailing) {
                if selected {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 17))
                        .symbolRenderingMode(.palette).foregroundStyle(.white, Color.accentColor)
                        .padding(8)
                }
            }
        }
        .accessibilityLabel("\(actor.title), 무료")
    }
}

private actor TileRenderer {
    static let shared = TileRenderer()
    func image(_ actor: DesktopActor, pixels: Int, kit: SportsKit?) -> CGImage? {
        guard !Task.isCancelled else { return nil }
        return Studio.shared.draw(PortraitPose(), actor: actor, pixels: pixels, kit: kit)?.image
    }
}

/// A still picture of any character: the photograph for the person, the
/// studio figure for everyone else.
struct ActorPicture: View {
    let actor: DesktopActor
    var stage: Stage = .baby
    var look: Look? = nil
    var personal: CGImage? = nil
    var pixels = 192
    var kit: SportsKit? = nil
    @State private var portrait: CGImage?
    @State private var loaded = ""
    @Environment(\.loopLook) private var current
    var body: some View {
        if actor == .original {
            Photo(stage == .baby ? .baby : .portrait(stage.id), look: look ?? current, personal: personal)
        } else if actor.modeled || actor.playsBall || kit?.guest != nil {
            let who = GuestMedia.mark(actor, in: kit ?? SportsKit())
            let key = who + "/" + (kit?.appearanceID ?? "default") + "/" + String(pixels)
            ZStack {
                if loaded == key, let portrait {
                    Image(decorative: portrait, scale: 1).resizable().interpolation(.high).scaledToFit()
                } else {
                    Color.clear
                }
            }
            .accessibilityHidden(true)
            .task(id: key) {
                let picture = await TileRenderer.shared.image(actor, pixels: pixels, kit: kit)
                guard !Task.isCancelled else { return }
                portrait = picture
                loaded = key
            }
        } else if let image = Studio.shared.draw(PortraitPose(), actor: actor, pixels: pixels, kit: kit)?.image {
            Image(decorative: image, scale: 1).resizable().interpolation(.high).scaledToFit()
                .accessibilityHidden(true)
        }
    }
}

/// 사용자 결정(2026-12-18): 아기는 모습을 바꿀 수 있고, 성장은 그 안에서 원하는 사람이
/// 켠다. Everything here is a draft until it is saved.
private struct LookEditor: View {
    @Environment(Model.self) private var model
    @State private var draft: ProfileDraft
    @State private var preview: Stage
    @State private var album: PersonalAlbum
    @State private var growing: Bool
    @State private var startOver = false
    @State private var editPhotos = false
    private let current: Stage
    private let age: Double

    init(game: Game, now: Date, photos: PersonalAlbum) {
        let clock = game.companion.clock
        current = clock.stage(now)
        age = clock.age(now)
        _draft = State(initialValue: ProfileDraft(game: game))
        _preview = State(initialValue: clock.stage(now))
        _album = State(initialValue: photos)
        _growing = State(initialValue: clock.isGrowing)
    }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 600
            VStack(spacing: 0) {
                StylePage(
                    draft: $draft, stage: $preview, album: album, openPhotos: { editPhotos = true },
                    compact: compact, growing: $growing, startOver: $startOver,
                    present: startOver ? .baby : current, grown: age > LifeClock.firstAge + 1e-9
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider().padding(.top, compact ? 12 : 16)
                HStack(spacing: 8) {
                    Label("모습과 사진은 이 Mac에만 저장됩니다.", systemImage: "lock").caption()
                    Spacer(minLength: 8)
                    Button("취소", role: .cancel) { model.cancelEditing() }.keyboardShortcut(.cancelAction)
                    Button("저장") {
                        model.finishLook(
                            draft.identity, pictures: album, growing: growing, pace: draft.pace, startOver: startOver)
                    }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                }
                .controlSize(.large).padding(.top, 12)
            }
            .padding(.horizontal, 28).padding(.top, 14).padding(.bottom, 18)
            .frame(maxWidth: 1080, maxHeight: 760)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("모습 바꾸기")
        .onChange(of: growing) { _, on in if !on { preview = startOver ? .baby : current } }
        .onChange(of: startOver) { _, again in if again { preview = .baby } }
        .sheet(isPresented: $editPhotos) {
            PhotoSetup(look: draft.look, stage: preview, album: album) { copy, stage in
                album = copy
                if growing { preview = stage }
            }
            .environment(\.loopLook, draft.look)
        }
    }
}
