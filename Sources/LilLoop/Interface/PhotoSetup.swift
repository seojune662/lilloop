import SwiftUI
import LoopCore
import LoopArt
import UniformTypeIdentifiers

/// Changes stay in this sheet until "Apply" and in the parent draft until
/// the final profile confirmation. No source bookmarks or paths are saved.
struct PhotoSetup: View {
    @Environment(\.dismiss) private var dismiss
    let look: Look
    @State var stage: Stage
    @State var album: PersonalAlbum
    @State var showingFamily = false
    @State private var event = FamilyMoment.birth
    let apply: (PersonalAlbum, Stage) -> Void
    @State private var choosing = false
    @State private var loading = false
    @State private var error: String?
    @State private var work: Task<Void, Never>?

    private var hasPhoto: Bool {
        showingFamily ? album.selection.family?[event] != nil : album.selection.ids[stage] != nil
    }
    private var picture: PersonalPortrait? {
        showingFamily ? album.snapshots[event] : album.pictures[stage]
    }

    var body: some View {
        SheetFrame(title: "내 사진", width: 600) {
            HStack {
                Picker("사진 종류", selection: $showingFamily) {
                    Text("성장 단계").tag(false)
                    Text("가족").tag(true)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                .onChange(of: showingFamily) { _, _ in error = nil }.disabled(loading)
                Spacer()
                Text(showingFamily ? "비워 둔 날은 기본 사진으로 표시됩니다." : "비워 둔 시기는 선택한 캐릭터로 표시됩니다.").caption()
            }
            .padding(.top, -6)
            HStack(spacing: 6) {
                if showingFamily {
                    ForEach(FamilyMoment.allCases) { item in
                        thumbnail(
                            photo: Photo(
                                .family(item.id), fill: true, look: look, personal: album.snapshots[item]?.image),
                            title: "\(item.age)세 · \(["만남", "출산", "소풍", "손주"][item.id])",
                            selected: item == event, chosen: album.selection.family?[item] != nil,
                            missing: album.snapshots[item] == nil
                        ) { event = item }
                    }
                } else {
                    ForEach(Stage.allCases) { item in
                        thumbnail(
                            photo: Photo(.portrait(item.rawValue), look: look, personal: album.pictures[item]?.image),
                            title: item.title, selected: stage == item,
                            chosen: album.selection.ids[item] != nil, missing: album.pictures[item] == nil
                        ) { stage = item }
                    }
                }
            }
            .disabled(loading)
            HStack(alignment: .top, spacing: 18) {
                preview
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(showingFamily ? event.title : stage.title).font(.headline)
                        StatusTag(picture == nil ? "기본" : "내 사진", tint: picture == nil ? .secondary : .blue)
                    }
                    Text(
                        showingFamily
                            ? "배경도 함께 저장합니다. 원본은 그대로 두고 위치와 촬영 정보는 지운 사본을 저장합니다."
                            : "전신이 보이는 한 사람 사진이나 배경이 투명한 PNG가 좋습니다. 원본은 그대로 두고 이 Mac에서 배경을 분리합니다."
                    )
                    .hint().fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        Button(hasPhoto ? "사진 교체…" : "사진 선택…") { choosing = true }.disabled(loading)
                        if hasPhoto {
                            Button("비우기") {
                                if showingFamily {
                                    album.setSnapshot(nil, for: event)
                                } else {
                                    album.set(nil, at: stage)
                                }
                                error = nil
                            }
                            .disabled(loading)
                        }
                    }
                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle.fill").font(.callout)
                            .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                    } else if hasPhoto && picture == nil {
                        Text("저장된 사진을 읽지 못했습니다. 새 사진을 선택하십시오.").caption()
                    }
                    Divider()
                    if showingFamily {
                        Text("가족 사진은 이 앱 안에서만 표시됩니다.").caption()
                    } else {
                        Toggle("벽면 시점의 데스크톱에도 내 사진 표시", isOn: $album.selection.desktop)
                            .disabled(loading || album.pictures.isEmpty)
                        Text("사진은 움직이지 않고 새 자리에 다시 나타납니다. 바닥 시점에서는 기본 캐릭터가 움직입니다.")
                            .caption().fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } actions: {
            if album.index != nil {
                Button("모든 사진 비우기", role: .destructive) {
                    album = PersonalAlbum(); error = nil
                }
                .disabled(loading)
            } else {
                Label("사진은 이 Mac에만 저장됩니다.", systemImage: "lock").caption()
            }
            Spacer()
            Button("취소", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
            Button("적용") {
                apply(album, stage); dismiss()
            }
            .keyboardShortcut(.defaultAction).disabled(loading)
        }
        .onDisappear { work?.cancel() }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.jpeg, .png, .heic, .heif, .tiff]) { result in
            switch result {
            case .success(let url): importPhoto(url)
            case .failure: error = "사진을 열지 못했습니다. 다른 파일을 선택하십시오."
            }
        }
    }

    private func thumbnail(
        photo: Photo, title: String, selected: Bool, chosen: Bool, missing: Bool, action: @escaping () -> Void
    ) -> some View {
        ChoiceTile(selected: selected, radius: 8) {
            action()
            error = nil
        } label: {
            VStack(spacing: 4) {
                Color.clear.frame(width: showingFamily ? 72 : 44, height: 48)
                    .overlay(photo)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .overlay(alignment: .bottomTrailing) {
                        if chosen {
                            Image(systemName: missing ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, missing ? Color.orange : Color.green)
                                .font(.system(size: 13)).offset(x: 5, y: 3)
                        }
                    }
                Text(title).font(.caption).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 7)
        }
        .accessibilityLabel(title)
        .accessibilityValue(chosen ? (missing ? "파일을 읽을 수 없음" : "내 사진") : "기본")
    }

    private var preview: some View {
        ZStack {
            if showingFamily {
                SceneBackdrop(horizon: 1)
                Photo(.family(event.id), look: look, personal: picture?.image)
                    .frame(width: 180, height: 196)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            } else {
                PortraitScene(
                    art: .portrait(stage.rawValue), look: look, personal: picture?.image, seated: stage == .baby,
                    radius: 0)
            }
            if loading {
                Rectangle().fill(.regularMaterial)
                VStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(showingFamily ? "사진 불러오는 중…" : "배경 분리 중…").caption()
                }
            }
        }
        .frame(width: 200, height: 220)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func importPhoto(_ url: URL) {
        work?.cancel()
        error = nil
        loading = true
        let target = stage
        let snapshot = showingFamily ? event : nil
        work = Task { @MainActor in
            defer { loading = false }
            let task = Task.detached(priority: .userInitiated) {
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                return try PersonalPortrait.read(url, removeBackground: snapshot == nil)
            }
            do {
                let result = try await withTaskCancellationHandler(
                    operation: { try await task.value }, onCancel: { task.cancel() })
                guard !Task.isCancelled else { return }
                if let snapshot { album.setSnapshot(result, for: snapshot) } else { album.set(result, at: target) }
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }
}
