import Foundation
import Observation
import LoopCore
import LoopArt
import LoopStore

enum Page: String, Identifiable, CaseIterable, Hashable {
    case home = "홈", goals = "목표", album = "타임라인", activity = "활동", store = "스토어", settings = "설정"
    var id: Self { self }
    var icon: String {
        switch self {
        case .home: "house"
        case .goals: "checklist"
        case .album: "calendar.day.timeline.left"
        case .activity: "chart.bar"
        case .store: "bag"
        case .settings: "gearshape"
        }
    }
}

enum Sheet: Identifiable {
    case goal(Goal), rename, entry(Activity), talk, growth, family(FamilyMoment), code
    var id: String {
        switch self {
        case .goal: "goal"
        case .rename: "rename"
        case .entry: "entry"
        case .talk: "talk"
        case .growth: "growth"
        case .family: "family"
        case .code: "code"
        }
    }
}

enum SettingsPane: Int, CaseIterable {
    case general, desktop, growth, privacy
    var title: String { ["일반", "데스크톱", "성장", "개인정보 보호"][rawValue] }
    var symbol: String {
        ["gearshape", "macwindow.on.rectangle", "chart.line.uptrend.xyaxis", "hand.raised"][rawValue]
    }
}

struct Reaction: Identifiable, Equatable {
    let id = UUID()
    let action: Conversation
    let text: String
    let mature: Bool
    let visitor: FamilyMember?
}

enum SetupMode: Equatable {
    case firstMeeting, previousVersion, edit
}

@MainActor @Observable
final class Model {
    private(set) var game: Game
    private(set) var now: Date
    private(set) var growth: Growth
    private(set) var lastSaveError: String?
    private(set) var reaction: Reaction?
    private(set) var setup: SetupMode?
    private(set) var photos: PersonalAlbum
    var page: Page = .home
    /// Which part of 설정 is open. It is kept while other pages are visited.
    var settingsPane: SettingsPane = .general
    // Keep the view when switching tabs, independent of the saved companion.
    var practiceCourse = Course.track
    var followRunner = false
    var sheet: Sheet?
    var trusted = false
    var privacyStatus = ""
    var hasLandmarks = false
    var linkedWindow = false
    var boxStatus: String?
    var detectedWindows = 0
    var detectedElements = 0
    /// The permission that reading inside windows uses is missing: 손쉬운
    /// 사용 by default, 화면 기록 when that was chosen or one window is linked.
    var needsRecording = false
    var hasBoxes: Bool { linkedWindow || privacy.automaticPlatforms == true }
    /// Windows are captured, not asked: 화면 기록 was chosen or one window is linked.
    var readsScreen: Bool { linkedWindow || privacy.reader == .screen }
    /// The name of the permission that needs, as System Settings shows it.
    var boxPermission: String { readsScreen ? "화면 기록" : "손쉬운 사용" }
    var boxAction: String {
        if linkedWindow { return "창 연결 해제" }
        return hasBoxes ? "화면 자동 인식 끄기" : "화면 자동 인식 켜기"
    }
    var boxDetails: String {
        if needsRecording { return "\(boxPermission) 설정 열기…" }
        if !space.usesPlatforms { return "발판 켜고 인식 위치 보기" }
        return "인식한 위치 보기"
    }
    var detectionStatus: String? {
        guard hasBoxes else { return nil }
        if privacy.paused { return "감지 일시 정지 중" }
        if !prefs.showCompanion || !space.usesPlatforms { return "캐릭터와 발판을 켜면 감지를 재개합니다." }
        return boxStatus ?? "화면을 확인하고 있습니다."
    }
    @ObservationIgnored var onBoxDetails: (() -> Void)?
    @ObservationIgnored var onSingleWindow: (() -> Void)?
    @ObservationIgnored var onBoxes: (() -> Void)?
    var windowStudyStatus: String?
    var lastWindowStudy: String?
    @ObservationIgnored var onStudy: (() -> Void)?
    @ObservationIgnored var onCancelStudy: (() -> Void)?
    var message: String?
    var selectedDay: Day
    /// Shown once, right after the very first setup of this session.
    var showTip = false
    @ObservationIgnored var onPreferencesChanged: (() -> Void)?
    @ObservationIgnored var onPermissionChanged: (() -> Void)?
    @ObservationIgnored var onReaction: ((Reaction) -> Void)?
    @ObservationIgnored var requestTrust: (() -> Void)?
    @ObservationIgnored var refreshTrust: (() -> Void)?
    @ObservationIgnored var showWindow: (() -> Void)?
    @ObservationIgnored var onRecall: (() -> Void)?
    @ObservationIgnored var onPreview: (() -> Void)?
    @ObservationIgnored var onCourse: ((Course, DesktopActor) -> Void)?
    @ObservationIgnored var onTrick: ((PlayRequest) -> Void)?
    @ObservationIgnored var onFreePlay: ((DesktopActor) -> Void)?
    /// 돌아다니기 was switched on: set off now, not at the next idle beat.
    @ObservationIgnored var onRoam: (() -> Void)?
    var playStatus: String?
    @ObservationIgnored var onStagePreview: ((Stage) -> Void)?
    @ObservationIgnored var previewAnchor: (() -> CGRect?)?
    @ObservationIgnored var ownMap: (() -> Landmarks?)?
    @ObservationIgnored var probeAt: ((CGPoint) -> Void)?
    @ObservationIgnored var attachment: (() -> Perch?)?
    @ObservationIgnored var onDemo: (() -> Void)?
    @ObservationIgnored var onPin: (() -> Void)?
    @ObservationIgnored var moveFromHome: ((_ point: CGPoint, _ finished: Bool) -> Void)?
    @ObservationIgnored var openSettings: ((SettingsPane) -> Void)?
    /// Events worth a system notification when the window is not in front.
    @ObservationIgnored var onAnnounce: ((_ title: String, _ body: String) -> Void)?
    @ObservationIgnored private var clearReaction: Task<Void, Never>?
    @ObservationIgnored private var clearMessage: Task<Void, Never>?
    @ObservationIgnored private let store: LocalStore?
    @ObservationIgnored private var dirty = false
    @ObservationIgnored private var latestSave = Date.distantPast
    @ObservationIgnored private var selection = 0
    /// What the store charges for. Nil in a build that does not sell: every
    /// character is free to take. See Purchasing.swift.
    var storefront: Storefront?
    /// A checkout was opened and the server has not said what came of it.
    var awaitingPayment = false
    /// The page of the last checkout opened here, shown in the app's own
    /// window while `showingCheckout` (CheckoutSheet.swift), and in the
    /// browser on request. Cleared when a purchase arrives.
    var checkoutPage: URL?
    var showingCheckout = false
    @ObservationIgnored let purchases: Purchases?
    @ObservationIgnored var till = Till()
    /// The characters received with a code that are on this Mac. See
    /// Received.swift.
    var received: [CharacterShelf.Item]
    /// A code on its way.
    var reception = Reception.asking
    @ObservationIgnored let shelf: CharacterShelf?
    @ObservationIgnored var unpacking = false

    init(
        game: Game, now: Date = Date(), store: LocalStore? = nil, setup: SetupMode? = nil, purchases: Purchases? = nil
    ) {
        var game = game
        self.purchases = purchases
        storefront = purchases == nil ? nil : .closed
        shelf = store.map { CharacterShelf(directory: $0.directory) }
        received = Self.unpack(shelf, for: &game)
        self.setup = setup
        photos = PersonalAlbum(saved: game.portraits, store: store)
        self.game = game
        self.store = store
        self.now = now
        selectedDay = Day(now)
        growth = Self.projection(game, on: Day(now))
        if store != nil { save() }
    }

    var today: Day { Day(now) }
    var person: Companion { game.companion }
    var look: Look { person.look }
    var name: String { person.name }
    var stage: Stage { person.clock.stage(now) }
    var prefs: Preferences { game.preferences }
    var space: DesktopOptions { prefs.desktop }
    var features: Features { person.features }
    var privacy: Monitoring { game.monitoring }
    var goals: [Goal] { game.todaysGoals(today) }
    var family: [FamilyMember] { person.relatives(at: now) }
    var together: Int { max(1, Day(person.metAt).distance(to: today) + 1) }
    /// The character on the desktop, and in the window. For one received
    /// with a code, the body it is drawn on.
    var actor: DesktopActor { space.character }
    var owned: [DesktopActor] { game.owned }
    /// Whether the baby is growing up. Off unless the player turns it on.
    var grows: Bool { person.clock.isGrowing }
    /// Words belong to the person. A cat or a robot answers with its body.
    var speaks: Bool { actor == .original && stage != .baby }
    var actions: [ActorAction] { actor.actions(stage: stage) }
    /// What it is, under the name: the kind of character, and for someone
    /// who is growing up, how far along.
    var kind: String {
        guard space.guest == nil else { return member.title }
        guard actor == .original else { return actor.title }
        return stage != .baby ? "\(stage.title) · \(person.clock.label(now))" : actor.title
    }
    /// The name of a character in the player's own lists. The person is
    /// called by the age they have reached.
    func title(of actor: DesktopActor) -> String {
        actor == .original && stage != .baby ? stage.title : actor.title
    }
    var line: String {
        if !speaks { return "" }
        if let reaction { return reaction.text }
        return Lines.greeting(stage: stage, growth: growth, firstDay: together == 1)
    }

    func save() {
        guard setup != .firstMeeting, let store else { return }
        do {
            try store.save(game)
            dirty = false
            latestSave = Date()
            lastSaveError = nil
        } catch {
            dirty = true
            lastSaveError = "저장할 수 없습니다. \(error.localizedDescription)"
        }
    }

    func tick(at date: Date = Date(), force: Bool = false) {
        guard setup != .firstMeeting else { return }
        let dayChanged = Day(date) != today
        if !force && !dayChanged && date.timeIntervalSince(now) >= 0
            && date.timeIntervalSince(now) < (game.timer?.running == true ? 0.9 : 15)
        {
            return
        }
        let oldDay = today
        now = date
        if dayChanged {
            if selectedDay == oldDay || selectedDay < today.shifted(1 - Game.retentionDays) { selectedDay = today }
            game.trimActivities(today: today)
            dirty = true
        }
        let memories = game.companion.advance(to: date)
        if let latest = memories.last {
            dirty = true
            if Feature.journal { notify("타임라인에 새 기록이 추가되었습니다.") }
            switch latest.kind {
            case .birthday(let stage):
                // Growing up is the baby's. Under another character the day
                // is recorded and nothing is said about it.
                guard Feature.journal || game.announcesGrowth else { break }
                if !Feature.journal { notify("\(name.subject) \(stage.title) 단계가 되었습니다.") }
                onAnnounce?("\(name) · \(stage.title)", "\(person.clock.label(date).subject) 되었습니다.")
            case .family(let event):
                // The family's days are told on the timeline, which is put away.
                if Feature.journal { onAnnounce?("\(name) · \(event.age)세", event.title) }
            }
            onPreferencesChanged?()
        }
        if let finished = game.resolveTimer(at: date) {
            dirty = true
            celebrate(finished)
            onAnnounce?("집중 타이머 완료", "‘\(finished.title)’ 목표를 완료했습니다.")
        }
        if dayChanged || dirty || force { refresh() }
        if dirty && (force || date.timeIntervalSince(latestSave) >= 20) { save() }
    }

    private func refresh() {
        let revised = Self.projection(game, on: today)
        if growth != revised { growth = revised }
    }
    /// With goals and the activity record put away nothing can move the
    /// scores, so an old record must not leave the character tired either.
    private static func projection(_ game: Game, on day: Day) -> Growth {
        Feature.journal ? game.growth(on: day) : Game(now: game.companion.metAt).growth(on: day)
    }

    func update(_ change: (inout Game) -> Void) {
        // There is no character yet. A menu left open on the first screen
        // changes nothing; a name and a starter are what begin the game.
        guard setup != .firstMeeting else { return }
        let previousPreferences = prefs, previousPrivacy = privacy
        change(&game)
        refresh()
        if prefs != previousPreferences { onPreferencesChanged?() }
        if privacy != previousPrivacy {
            onCancelStudy?()
            lastWindowStudy = nil
            onPermissionChanged?()
        }
        save()
    }

    func recordSample(_ activity: Activity) {
        game.record(activity)
        dirty = true
        refresh()
        if Date().timeIntervalSince(latestSave) >= 20 { save() }
    }

    func set<Value>(_ key: WritableKeyPath<Preferences, Value>, _ value: Value) {
        update { $0.preferences[keyPath: key] = value }
        if !prefs.cheeky && reaction?.mature == true { reaction = nil }
    }
    func space<Value>(_ key: WritableKeyPath<DesktopOptions, Value>, _ value: Value) {
        update { $0.preferences.desktop[keyPath: key] = value }
    }
    /// Saving a deliberate placement must not restart the interaction, change
    /// the active display twice or reset app consent timers.
    func remember(_ place: SavedPlace?, display: UInt32?) {
        game.preferences.desktop.position = place
        game.preferences.displayID = display
        save()
    }
    func hold() {
        clearReaction?.cancel()
        reaction = nil
        message = nil
    }

    func set<Value>(_ key: WritableKeyPath<Monitoring, Value>, _ value: Value) {
        update { $0.monitoring[keyPath: key] = value }
    }

    func addGoal(title: String = "", habit: Habit = .study, minutes: Int = 0) {
        showWindow?()
        sheet = .goal(Goal(title: title, habit: habit, minutes: minutes, created: today))
    }

    /// Adds a goal without opening the window, for the menu bar panel.
    @discardableResult
    func quickAdd(title: String, habit: Habit = .study, minutes: Int = 0) -> Bool {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return false }
        update { $0.saveGoal(Goal(title: clean, habit: habit, minutes: minutes, created: today)) }
        return true
    }

    func toggle(_ goal: Goal) {
        var completed = false
        update { completed = $0.toggleGoal(goal.id, day: today) }
        if completed {
            celebrate(goal)
        } else {
            reaction = nil
            notify("완료 표시를 취소했습니다.")
        }
    }

    private func celebrate(_ goal: Goal) {
        refresh()
        react(.goal)
        notify("목표 완료 · \(goal.habit.lesson) +1")
    }

    func start(_ goal: Goal) {
        guard game.timer == nil else {
            notify("진행 중인 타이머를 먼저 끝내거나 중지하십시오.")
            return
        }
        now = Date()
        update { $0.startTimer(for: goal.id, at: now) }
        notify("\(goal.minutes)분 타이머를 시작했습니다.")
    }

    func speak(_ input: String) {
        if let guest = family.reversed().first(where: { input.contains($0.relationship) || input.contains("가족") }),
            ["불러", "같이", "놀자", "보고 싶", "보고싶", "초대"].contains(where: input.contains)
        {
            invite(guest)
            return
        }
        let reply = LocalReply.to(input, game: game, at: now, choice: selection + 1)
        react(reply.action, response: reply.line)
    }

    func invite(_ guest: FamilyMember) {
        guard let current = family.first(where: { $0.id == guest.id }) else { return }
        react(.play, response: current.greeting, visitor: current)
    }

    func react(_ action: Conversation, response: String? = nil, visitor: FamilyMember? = nil) {
        if action != .goal { update { $0.interact(today) } }
        selection += 1
        let next = Reaction(
            action: action,
            text: speaks ? (response ?? Lines.say(action, game: game, at: now, choice: selection)) : "",
            mature: speaks && Feature.journal && action == .tease && game.mayTease(at: now), visitor: visitor)
        reaction = next
        onReaction?(next)
        clearReaction?.cancel()
        clearReaction = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(visitor == nil ? 4.5 : 7.0)) } catch { return }
            self?.reaction = nil
        }
    }

    func perform(_ action: ActorAction) {
        if action.effect == .talk {
            showWindow?()
            sheet = .talk
        } else {
            react(action.response)
        }
    }

    /// The store. Where nothing has a price, getting one is immediate. What
    /// the storefront charges for is bought: `buy` in Purchasing.swift.
    func acquire(_ actor: DesktopActor) {
        guard !game.owns(actor) else { return }
        guard actor.price == nil, storefront?.charges(for: actor) != true else {
            return notify("아직 구입할 수 없습니다.")
        }
        update { $0.acquire(actor, in: storefront) }
        notify("\(actor.title.object) 받았습니다.")
    }

    func use(_ actor: DesktopActor) {
        guard game.owns(actor) else { return }
        update { game in
            game.use(actor)
            game.preferences.showCompanion = true
        }
    }

    func setGrowing(_ on: Bool, at date: Date = Date()) {
        guard on != grows else { return }
        tick(at: date, force: true)
        update { $0.companion.setGrowing(on, at: now) }
    }

    func notify(_ text: String) {
        message = text
        clearMessage?.cancel()
        clearMessage = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(3.3)) } catch { return }
            self?.message = nil
        }
    }

    func changePace(_ value: Pace) {
        tick(force: true)
        update { $0.companion.changePace(value, at: now) }
    }

    func editIdentity() {
        showWindow?()
        sheet = nil
        setup = .edit
        reaction = nil
        message = nil
        onPreferencesChanged?()
    }

    func finishSetup(
        identity: CharacterIdentity, name: String, pace: Pace, at date: Date = Date(), pictures: PersonalAlbum? = nil,
        desktop: DesktopOptions? = nil
    ) {
        guard let mode = setup, !CharacterIdentity.clean(name).isEmpty,
            !identity.roots.isEmpty, identity.features != nil
        else { return }
        if mode == .firstMeeting {
            now = date
            selectedDay = Day(date)
        } else {
            tick(at: date, force: true)
        }
        var proposed = game
        let album = pictures ?? photos
        proposed.configure(identity, name: name, pace: pace, at: date, firstLaunch: mode == .firstMeeting)
        proposed.portraits = album.index
        if let desktop { proposed.preferences.desktop = desktop }
        if let store {
            do {
                let cleaned = try album.commit(game: proposed, to: store, replacing: game.portraits)
                dirty = false
                latestSave = Date()
                lastSaveError = nil
                if !cleaned { notify("이전 사진 파일 일부를 지우지 못했습니다. 설정에서 저장 폴더를 확인하십시오.") }
            } catch {
                notify("프로필을 저장할 수 없습니다. \(error.localizedDescription)")
                return
            }
        }
        photos = album
        game = proposed
        setup = nil
        refresh()
        page = .home
        if mode != .edit { showTip = true }
        onPreferencesChanged?()
    }

    /// The first run asks for a name and one of the two free characters.
    func begin(name: String, with starter: DesktopActor, look: Look, at date: Date = Date()) {
        // Choosing a starter is for a first meeting. An earlier save goes on
        // with the character it wore: `resume`.
        guard setup == .firstMeeting, !CharacterIdentity.clean(name).isEmpty, DesktopActor.starters.contains(starter)
        else { return }
        now = date
        selectedDay = Day(date)
        var proposed = game
        proposed.begin(name: name, with: starter, look: look, at: date, firstLaunch: true)
        open(proposed)
    }

    /// An earlier save continues: its name can be corrected, and its
    /// character, look, age and records stay as they were.
    func resume(name: String, at date: Date = Date()) {
        guard setup == .previousVersion, !CharacterIdentity.clean(name).isEmpty else { return }
        tick(at: date, force: true)
        var proposed = game
        proposed.resume(name: name)
        open(proposed)
    }

    /// Nothing is in effect until it has been written.
    private func open(_ proposed: Game) {
        if let store {
            do {
                try store.save(proposed)
                dirty = false
                latestSave = Date()
                lastSaveError = nil
            } catch {
                notify("저장할 수 없습니다. \(error.localizedDescription)")
                return
            }
        }
        game = proposed
        setup = nil
        refresh()
        page = .home
        showTip = true
        onPreferencesChanged?()
    }

    /// The baby's look, photos and whether it grows up.
    func finishLook(
        _ identity: CharacterIdentity, pictures: PersonalAlbum, growing: Bool, pace: Pace, startOver: Bool = false,
        at date: Date = Date()
    ) {
        guard setup == .edit, identity.features != nil else { return }
        tick(at: date, force: true)
        var proposed = game
        proposed.companion.identity = identity
        proposed.portraits = pictures.index
        if startOver { proposed.companion.startOver(at: date) }
        proposed.companion.changePace(pace, at: date)
        proposed.companion.setGrowing(growing, at: date)
        if let store {
            do {
                let cleaned = try pictures.commit(game: proposed, to: store, replacing: game.portraits)
                dirty = false
                latestSave = Date()
                lastSaveError = nil
                if !cleaned { notify("이전 사진 파일 일부를 지우지 못했습니다. 설정에서 저장 폴더를 확인하십시오.") }
            } catch {
                notify("저장할 수 없습니다. \(error.localizedDescription)")
                return
            }
        }
        photos = pictures
        game = proposed
        setup = nil
        refresh()
        onPreferencesChanged?()
    }

    func cancelEditing() {
        guard setup == .edit else { return }
        setup = nil
        onPreferencesChanged?()
    }

    func welcomeGrandchild() {
        tick(force: true)
        update { _ = $0.startNextGeneration(at: now) }
        reaction = nil
        page = .home
        onPreferencesChanged?()
        notify("\(name.and) 다음 세대를 시작했습니다.")
    }
}
