import SwiftUI
import LoopCore
import LoopArt

/// Life stages, family events and the story so far.
struct Timeline: View {
    @Environment(Model.self) private var model
    @State private var choice: Stage?
    @State private var moment: FirstMoment?
    @State private var confirm = false
    private var selected: Stage { choice ?? model.stage }
    private var future: Bool { selected.rawValue > model.stage.rawValue }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    ForEach(Stage.allCases) { stage in
                        StageTile(stage: stage, selected: stage == selected, current: stage == model.stage) {
                            choice = stage == model.stage ? nil : stage
                            moment = nil
                        }
                    }
                }
                HStack(alignment: .top, spacing: 16) {
                    PortraitScene(
                        art: illustration, personal: model.photos.pictures[selected]?.image, seated: selected == .baby
                    )
                    .frame(width: 204, height: 250)
                    .overlay(alignment: .bottom) {
                        Button {
                            if model.prefs.showCompanion {
                                model.onStagePreview?(selected)
                            } else {
                                model.notify("‘데스크톱에 표시’를 켜면 이 시기의 움직임을 볼 수 있습니다.")
                            }
                        } label: {
                            Label("움직임 미리보기", systemImage: "play.fill")
                        }
                        .controlSize(.small).padding(10)
                        .help("실제 나이를 바꾸지 않고 선택한 모습으로 이 윈도우에서 움직입니다.")
                    }
                    detail
                }
                if selected == .baby { firstMoments }
                if !model.family.isEmpty { relatives }
                profile
                if model.person.has(.grandchild) { succession }
                if !model.game.ancestors.isEmpty { ancestors }
            }
            .padding(20)
        }
        .scrollBounceBehavior(.basedOnSize)
        .navigationSubtitle("성장 속도: \(model.person.clock.pace.title)")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Picker("성장 속도", selection: Binding(get: { model.person.clock.pace }, set: { model.changePace($0) }))
                    {
                        ForEach(Pace.allCases, id: \.self) { pace in Text(pace.title).tag(pace) }
                    }
                    .pickerStyle(.inline)
                    Divider()
                    Button("프로필 편집…") { model.editIdentity() }
                } label: {
                    Label("성장 속도", systemImage: "gauge.with.dots.needle.33percent")
                }
                .help("성장 속도")
            }
        }
        .alert("손주와 새로 시작하겠습니까?", isPresented: $confirm) {
            Button("취소", role: .cancel) {}
            Button("이어 키우기") { model.welcomeGrandchild() }
        } message: {
            Text("손주는 생후 8개월로 시작합니다. 목표와 활동 기록은 유지되고 친밀도는 새로 쌓입니다. 이전 세대로 돌아갈 수 없습니다.")
        }
    }

    private var detail: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(selected.title).font(.title2.weight(.semibold))
                Text(selected.range).foregroundStyle(.secondary)
                Spacer()
                if future {
                    StatusTag("미리보기", tint: .blue, symbol: "eye")
                } else if selected == model.stage {
                    StatusTag("현재", tint: .green)
                } else {
                    StatusTag("지난 시기")
                }
            }
            Text(model.growth.direction.story(selected)).fixedSize(horizontal: false, vertical: true)
            if future {
                Text(
                    "현재 속도로 약 \(Format.until(model.person.clock.date(at: selected.firstYear), now: model.now)) 뒤입니다. 미리 봐도 실제 나이는 바뀌지 않습니다."
                ).caption().fixedSize(horizontal: false, vertical: true)
            } else if selected == model.stage, let next = selected.next {
                let start = selected == .baby ? 8.0 / 12.0 : Double(selected.firstYear)
                let p = (model.person.clock.age(model.now) - start) / (Double(next.firstYear) - start)
                HStack(spacing: 10) {
                    ProgressView(value: min(1, max(0, p)))
                    Text(
                        "\(next.title)까지 약 \(Format.until(model.person.clock.date(at: next.firstYear), now: model.now))"
                    )
                    .caption().fixedSize()
                }
            } else if let date = model.person.memories.first(where: { $0.kind == .birthday(selected) })?.date {
                Text("\(date.formatted(.dateTime.year().month().day().locale(Locale(identifier: "ko_KR"))))에 시작")
                    .caption()
            }
            Divider()
            SectionTitle("가족", detail: "\(FamilyMoment.allCases.filter { model.person.has($0) }.count)/4")
            HStack(alignment: .top, spacing: 8) {
                ForEach(FamilyMoment.allCases) { event in
                    let open = model.person.has(event)
                    Button {
                        model.sheet = .family(event)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Color.clear.frame(height: 62)
                                .overlay(
                                    Photo(
                                        .family(event.rawValue), fill: true,
                                        personal: model.photos.snapshots[event]?.image
                                    )
                                    .saturation(open ? 1 : 0).opacity(open ? 1 : 0.55)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            Text("\(event.age)세 · \(["만남", "출산", "소풍", "손주"][event.rawValue])")
                                .font(.caption).foregroundStyle(open ? .primary : .secondary).lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain).help(open ? event.title : "\(event.title) (미리보기)")
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 226, alignment: .topLeading)
        .card(6)
    }

    private var illustration: ArtFrame {
        guard selected == .baby, let moment else { return .portrait(selected.rawValue) }
        switch moment {
        case .hello: return .baby
        case .glance: return .idle(7)
        case .candle: return .feeling(1)
        case .echo: return .crawling(2)
        case .point: return .feeling(3)
        }
    }

    private var firstMoments: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("첫 2년")
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    ForEach(FirstMoment.allCases) { beat in
                        let reached = beat.id <= model.person.clock.month(model.now)
                        ChoiceTile(selected: moment == beat, radius: 8) {
                            moment = moment == beat ? nil : beat
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 4) {
                                    Image(systemName: reached ? "checkmark.circle.fill" : "circle.dotted")
                                        .foregroundStyle(reached ? AnyShapeStyle(.green) : AnyShapeStyle(.tertiary))
                                    Text(beat.title).lineLimit(1).minimumScaleFactor(0.8)
                                }
                                .font(.callout.weight(.medium))
                                let eta = Format.until(model.person.clock.date(for: beat), now: model.now)
                                Text(reached ? "\(beat.id)개월" : "\(beat.id)개월 · 약 \(eta) 뒤")
                                    .caption().lineLimit(1).minimumScaleFactor(0.8)
                            }
                            .padding(.horizontal, 8).padding(.vertical, 7)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                if let moment {
                    Text(moment.story).hint().fixedSize(horizontal: false, vertical: true)
                }
            }
            .card()
        }
    }

    private var relatives: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("함께 사는 가족")
            RowStack(items: model.family) { member in
                HStack(spacing: 10) {
                    Photo(.portrait(member.stage.rawValue)).frame(width: 30, height: 38, alignment: .bottom)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(member.relationship) \(member.name)").lineLimit(1)
                        Text(member.ageLabel).caption()
                    }
                    Spacer()
                    Button("부르기") {
                        model.page = .home
                        model.invite(member)
                    }
                    .controlSize(.small)
                }
                .padding(.vertical, 4)
            }
            .card(2)
        }
    }

    private var profile: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("성향과 배경")
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 10) {
                    SymbolBadge("chart.line.uptrend.xyaxis", tint: .green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.growth.character)
                        Text(model.growth.reflection).caption().fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    Button("자세히…") { model.sheet = .growth }.controlSize(.small)
                }
                .padding(.vertical, 5)
                if let identity = model.person.identity, !identity.roots.isEmpty {
                    Divider()
                    HStack(spacing: 10) {
                        SymbolBadge("globe.asia.australia.fill", tint: .gray)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("배경")
                            Text(identity.roots.joined(separator: " · ")).caption()
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 4)
                        Button("프로필 편집…") { model.editIdentity() }.controlSize(.small)
                    }
                    .padding(.vertical, 5)
                }
            }
            .card(2)
        }
    }

    private var succession: some View {
        HStack(spacing: 10) {
            SymbolBadge("arrow.triangle.2.circlepath", tint: .indigo)
            VStack(alignment: .leading, spacing: 2) {
                Text("다음 세대로 이어가기")
                Text("지금까지의 기록은 타임라인에 남기고 손주 \(model.person.grandchildName.and) 새로 시작합니다.").caption()
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Button("이어 키우기…") { confirm = true }
        }
        .card()
    }

    private var ancestors: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("이전 세대")
            RowStack(items: Array(model.game.ancestors.reversed())) { ancestor in
                HStack(spacing: 12) {
                    Photo(.portrait(Stage.senior.rawValue), look: ancestor.identity?.look ?? .classic)
                        .frame(width: 30, height: 52, alignment: .bottom)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ancestor.name)
                        Text("딸 \(ancestor.childName) · 손주 \(ancestor.grandchildName)").caption()
                        Text("첫 만남 \(ancestor.metAt.formatted(date: .abbreviated, time: .omitted))").caption()
                    }
                    Spacer()
                    ForEach(FamilyMoment.allCases) { moment in
                        Photo(.family(moment.rawValue), fill: true, look: ancestor.identity?.look ?? .classic)
                            .frame(width: 44, height: 44)
                            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                }
                .padding(.vertical, 4)
            }
            .card(2)
        }
    }
}

private struct StageTile: View {
    @Environment(Model.self) private var model
    let stage: Stage
    let selected: Bool, current: Bool
    let action: () -> Void
    var body: some View {
        ChoiceTile(selected: selected, action: action) {
            VStack(spacing: 4) {
                Photo(.portrait(stage.rawValue), personal: model.photos.pictures[stage]?.image)
                    .frame(maxWidth: 70).frame(height: 62, alignment: .bottom)
                HStack(spacing: 3) {
                    if current { Circle().fill(Color.green).frame(width: 5, height: 5) }
                    Text(stage.title).font(.caption.weight(selected ? .semibold : .regular))
                        .foregroundStyle(selected ? .primary : .secondary)
                }
            }
            .frame(maxWidth: .infinity).padding(.top, 8).padding(.bottom, 6)
        }
        .accessibilityLabel(stage.title).accessibilityValue(current ? "현재" : "")
    }
}

struct FamilySheet: View {
    @Environment(Model.self) private var model
    let event: FamilyMoment
    var body: some View {
        SheetFrame(title: event.title, width: 420) {
            Photo(.family(event.rawValue), personal: model.photos.snapshots[event]?.image)
                .frame(maxWidth: .infinity, maxHeight: 360)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            HStack {
                Text("\(model.name) · \(event.age)세").font(.headline)
                Spacer()
                if !model.person.has(event) { StatusTag("미리보기", tint: .blue, symbol: "eye") }
            }
            Text(event.caption).hint().fixedSize(horizontal: false, vertical: true)
        } actions: {
            Spacer()
            Button("완료") { model.sheet = nil }.keyboardShortcut(.defaultAction)
        }
    }
}
