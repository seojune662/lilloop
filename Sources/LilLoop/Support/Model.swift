import Foundation
import Observation
import LoopCore
import LoopArt

enum Page: String, Identifiable, CaseIterable, Hashable {
    case home = "홈", goals = "목표", album = "타임라인", activity = "활동", playground = "놀이터"
    var id: Self { self }
    var icon: String {
        switch self {
        case .home: "house"
        case .goals: "checklist"
        case .album: "calendar.day.timeline.left"
        case .activity: "chart.bar"
        case .playground: "figure.run"
        }
    }
}

enum Sheet: Identifiable {
    case goal(Goal), rename, entry(Activity), talk, growth, family(FamilyMoment)
    var id: String {
        switch self {
        case .goal: "goal"
        case .rename: "rename"
        case .entry: "entry"
        case .talk: "talk"
        case .growth: "growth"
        case .family: "family"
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
    var needsRecording = false
    var hasBoxes: Bool { linkedWindow || privacy.automaticPlatforms == true }
    var boxAction: String {
        if linkedWindow { return "창 연결 해제" }
        return hasBoxes ? "화면 자동 인식 끄기" : "화면 자동 인식 켜기"
    }
    var boxDetails: String {
        if needsRecording { return "화면 기록 설정 열기…" }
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
    @ObservationIgnored var onFreePlay: ((DesktopActor) -> Void)?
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

    init(game: Game, now: Date = Date(), store: LocalStore? = nil, setup: SetupMode? = nil) {
        self.setup = setup
        photos = PersonalAlbum(saved: game.portraits, store: store)
        self.game = game
        self.store = store
        self.now = now
        selectedDay = Day(now)
        growth = game.growth(on: Day(now))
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
    var line: String {
        if stage == .baby { return "" }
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
            notify("타임라인에 새 기록이 추가되었습니다.")
            switch latest.kind {
            case .birthday(let stage):
                onAnnounce?("\(name) · \(stage.title)", "\(person.clock.label(date).subject) 되었습니다.")
            case .family(let event):
                onAnnounce?("\(name) · \(event.age)세", event.title)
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
        let revised = game.growth(on: today)
        if growth != revised { growth = revised }
    }

    func update(_ change: (inout Game) -> Void) {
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
            text: stage == .baby ? "" : (response ?? Lines.say(action, game: game, at: now, choice: selection)),
            mature: action == .tease && game.mayTease(at: now), visitor: visitor)
        reaction = next
        onReaction?(next)
        clearReaction?.cancel()
        clearReaction = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(visitor == nil ? 4.5 : 7.0)) } catch { return }
            self?.reaction = nil
        }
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
