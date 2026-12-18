# LIL LOOP의 기술 선택

**Swift 6, AppKit, SwiftUI, Core Animation**으로 구성했습니다. 개인 사진을 처리할 때는 ImageIO, Vision과 Core Image를 활용합니다. 맥에서 일하는 동안 작은 캐릭터가 자연스럽게 보이고, 마우스와 키보드는 작업 중인 앱에 그대로 전달되는 것이 최우선입니다. 이 요구가 데스크톱 창의 수명과 입력 처리, 권한 관리 방식을 결정합니다.

## 선택지 비교

| 선택지 | 투명 창과 맥 연동 | 캐릭터 연출 | 개발 시 고려할 점 |
| --- | --- | --- | --- |
| **Swift + AppKit + SwiftUI + Core Animation** | NSPanel과 메뉴 막대, Spaces, 손쉬운 사용 API를 한 프로세스에서 제어 | 투명 사진 프레임, 접촉 그림자와 파문을 레이어로 합성 | 맥 전용 제품에 적합합니다. 연령별 사진을 직접 제작하고 자세마다 발 위치를 맞추는 작업이 필요합니다. |
| **Godot + GDScript 또는 C#** | 엔진의 네이티브 창 옵션을 쓸 수 있습니다. 다른 앱으로의 클릭 전달과 접근성 연동은 macOS에서 따로 검증해야 합니다. | AnimationPlayer, 애니메이션 트리와 씬 편집에 유리합니다. | 놀이 공간과 캐릭터가 여럿으로 늘어날 때 매력적입니다. 맥의 창과 권한을 관리할 연동 코드가 필요합니다. |
| **Unity + C#** | macOS의 특수한 창 동작과 접근성 기능에 네이티브 플러그인을 연결하는 설계가 필요합니다. | 휴머노이드 리깅과 애니메이션 클립 전환, 여러 각도의 3D 연기에 강점이 있습니다. | 실시간 전신 3D가 중심이 될 때 유리합니다. 엔진과 네이티브 창의 수명, 배포와 상시 실행 비용을 함께 검토해야 합니다. |
| **Electron + TypeScript** | 투명 창과 마우스 이벤트 통과를 지원합니다. 맥 전용 접근성 호출에는 네이티브 모듈을 결합할 수 있습니다. | 웹 UI, Canvas 및 WebGL 생태계를 활용할 수 있습니다. | 웹 기반 다중 플랫폼 제품에 유리합니다. 이 앱에는 렌더러와 메인 프로세스 사이의 통신, 네이티브 모듈 관리가 추가됩니다. |

플랫폼 판단은 [Apple의 NSPanel](https://developer.apple.com/documentation/appkit/nspanel), [Godot Window](https://docs.godotengine.org/en/stable/classes/class_window.html#class-window-property-mouse-passthrough)와 [AnimationPlayer](https://docs.godotengine.org/en/stable/tutorials/animation/introduction.html), [Unity 애니메이션](https://docs.unity3d.com/6000.0/Documentation/Manual/AnimationOverview.html)과 [네이티브 플러그인](https://docs.unity3d.com/6000.0/Documentation/Manual/plug-ins-native.html), [Electron의 클릭 통과 창](https://www.electronjs.org/docs/latest/tutorial/custom-window-interactions#click-through-windows)과 [네이티브 연동](https://www.electronjs.org/docs/latest/tutorial/native-code-and-electron)을 기준으로 했습니다. 엔진별 소비 전력이나 메모리를 같은 조건에서 측정한 비교 자료는 없습니다.

## 실제 실행 구조

### 두 창의 수명이 다릅니다

[Entry.swift](../Sources/LilLoop/Entry.swift)의 Coordinator가 메뉴 막대 항목, 윈도우와 별도 캐릭터 패널을 관리합니다. 앱은 `LSUIElement`로 시작해 Dock 아이콘 없이 메뉴 막대에 상주합니다. 윈도우는 첫 설정(또는 끝내지 않은 설정)과 메뉴 막대 안내를 한 번 보여 줄 때만 스스로 열립니다. 윈도우나 설정이 열려 있는 동안에만 활성화 정책을 `.regular`로 바꿔 Dock 아이콘과 앱 메뉴를 보이고, 마지막 윈도우가 닫히면 `.accessory`로 돌아갑니다. 실행 중인 앱을 다시 열면 `applicationShouldHandleReopen`이 윈도우를 보여 줍니다. 화면 잠자기와 로그인 세션 전환 중에는 관찰과 패널 표시를 멈춥니다.

- **메뉴 막대 패널** [StatusPanel.swift](../Sources/LilLoop/Interface/StatusPanel.swift): `NSStatusItem`에 붙은 `NSPopover`입니다. 오늘의 목표 완료, 타이머, 새 목표 입력, 캐릭터 상호작용을 윈도우 없이 처리합니다. 타이머가 돌면 남은 시간을 항목 제목에 표시합니다.
- **윈도우** [Root.swift](../Sources/LilLoop/Interface/Root.swift): `NavigationSplitView` 사이드바(홈·목표·타임라인·활동)와 통합 도구 막대입니다. 직접 만든 `NSWindow`의 `NSHostingView`에 `sceneBridgingOptions = [.toolbars, .title]`를 주어 SwiftUI의 도구 막대와 제목이 윈도우에 연결됩니다. 색과 글꼴은 시스템 값(시맨틱 색, 강조색, SF Symbols)만 쓰므로 라이트·다크 모드를 그대로 따릅니다.
- **설정** [Settings.swift](../Sources/LilLoop/Interface/Settings.swift): 도구 막대 탭 형식의 별도 윈도우(`NSTabViewController`)에 일반·데스크톱·성장·개인정보 보호 패널이 있습니다.
- **로그인 항목과 알림** [Background.swift](../Sources/LilLoop/Support/Background.swift): `SMAppService.mainApp`과 `UNUserNotificationCenter`를 패키지된 앱에서만 사용합니다.

### 홈 장면에 놓는 것들

홈의 장면은 [Scene.swift](../Sources/LilLoop/Interface/Scene.swift)에서 배경, 고정물, 캐릭터 순서로 그립니다. 고정물은 저장 파일의 선택 필드 `Game.scene`([Homestead.swift](../Sources/LoopCore/Homestead.swift))에 들어가며 이전 저장본에는 없어도 됩니다. 지금 정의된 종류는 `Fixture.Kind.house` 하나이고 그림은 아직 없습니다. 집을 추가하려면 `FixtureArt.image(_:look:)`가 이미지를 돌려주게 하고 `model.update { $0.home.place(Fixture(.house)) }`로 배치하면 `FixtureLayer`가 바닥선에 맞춰 캐릭터 뒤에 그립니다. 위치(`x`)와 크기(`scale`)는 고정물마다 저장됩니다.

[CompanionPanel.swift](../Sources/LilLoop/Desktop/CompanionPanel.swift)는 테두리와 불투명 배경이 없는 작은 NSPanel입니다. 포커스를 가져오지 않도록 키 창이 되는 것을 막았습니다. [ignoresMouseEvents](https://developer.apple.com/documentation/appkit/nswindow/ignoresmouseevents)는 포인터와 사진의 불투명 영역이 겹칠 때만 해제합니다. [HandleView](../Sources/LilLoop/Desktop/HandleView.swift)가 누른 순간부터 놓을 때까지 그 드래그를 맡습니다. 그림자, 파문, 투명 여백, 게스트 사진은 클릭을 받지 않습니다. 작업 공간 이동은 [canJoinAllSpaces](https://developer.apple.com/documentation/appkit/nswindow/collectionbehavior-swift.struct/canjoinallspaces), [canJoinAllApplications](https://developer.apple.com/documentation/appkit/nswindow/collectionbehavior-swift.struct/canjoinallapplications), [fullScreenAuxiliary](https://developer.apple.com/documentation/appkit/nswindow/collectionbehavior-swift.struct/fullscreenauxiliary)로 처리합니다. 시스템의 보호된 화면, 독점 전체 화면과 일부 창 레벨에서는 가려질 수 있습니다.

### 첫 만남과 내 사진

[첫 만남 화면](../Sources/LilLoop/Interface/Setup.swift)은 인종·민족 배경, 이름과 얼굴, 시점과 성장 속도를 차례로 정합니다. [ProfileDraft](../Sources/LoopCore/Identity.swift)가 입력을 정리하고 마지막 확인 시점에 [Model](../Sources/LilLoop/Support/Model.swift)이 저장합니다. 새 게임은 이때부터 시간을 셉니다. 이전 저장본에 프로필이 없으면 한 번만 설정을 열고 기존 생일을 보존합니다. 편집 중에는 독립 패널을 숨기고 앱 활동 관찰도 쉽니다.

외모 키와 배경 문자열은 별개입니다. 선택 목록과 자유 입력은 중복을 정리해 함께 저장합니다. 처음 누른 배경 카드는 얼굴 예시를 제안할 수 있습니다. 모든 얼굴은 다음 단계에서 자유롭게 다시 선택합니다. 배경은 성장 점수나 직업 이야기, 가족 진행에 쓰이지 않습니다.

[PhotoSetup](../Sources/LilLoop/Interface/PhotoSetup.swift)에서 고른 파일만 [PersonalPortrait](../Artwork/PersonalPortrait.swift)가 별도 작업으로 처리합니다. ImageIO로 방향과 크기를 맞추고, 인물 사진의 투명 배경이 있으면 여백을 정리합니다. 일반 사진에는 [Vision의 전경 마스크 요청](https://developer.apple.com/documentation/vision/vngenerateforegroundinstancemaskrequest)으로 주요 피사체를 분리합니다. 한 사진에 여러 피사체가 있다면 함께 남을 수 있습니다. [Apple의 피사체 분리 설명](https://developer.apple.com/videos/play/wwdc2023/10176/)을 참고했습니다. 가족사진은 배경도 추억의 일부여서 이 단계를 생략합니다. 두 경우 모두 새 sRGB 표면에 그려 위치와 촬영 메타데이터를 제거합니다.

[PortraitStore](../Sources/LoopCore/PortraitStore.swift)는 새 PNG를 별도 UUID로 작성하고 저장 상태를 교체한 뒤 더 이상 참조하지 않는 이전 사진을 정리합니다. 경로와 원본을 게임에 넣지 않습니다. 현재 시절의 개인 사진은 명시적으로 허용해야 바탕화면에 나타나며 정지 사진의 위치를 옮길 때는 잠시 투명해집니다. 가족사진은 앱 안에서만 표시됩니다.

### 캐릭터는 어디로 이동하나요?

[WindowStack](../Sources/LilLoop/Desktop/WindowStack.swift)은 보이는 창을 앞에서부터 정리합니다. 프로세스와 창 번호로 LIL LOOP의 실제 뷰, 선택해서 허용한 접근성 요소, [화면 자동 인식](../Sources/LilLoop/Desktop/Sight/BoxSession.swift)의 사각형을 맞춥니다. 창이 움직이면 안쪽 좌표도 함께 옮기고, 크기가 달라지면 이전 배치를 폐기합니다. 위에 덮인 창은 착지할 수 없는 영역으로 처리합니다.

[WindowExposure](../Sources/LoopCore/WindowExposure.swift)는 앞에 있는 창들의 영역을 빼고 나머지만 분석에 사용합니다. 자동 인식을 켜면 첫 드래그 전부터 창별 지도를 준비합니다. [SurfaceDetector](../Sources/LilLoop/Desktop/Sight/SurfaceDetector.swift)는 채워진 영역과 테두리, [DetailDetector](../Sources/LilLoop/Desktop/Sight/DetailDetector.swift)는 글줄·아이콘·구분선을 찾습니다. 자동 인식에서는 [WindowCensus](../Sources/LilLoop/Desktop/Sight/WindowCensus.swift)가 창을 디스플레이 해상도로 한 번 받아, 같은 이미지에서 [그려진 변과 글줄의 위치를 픽셀 단위로 잽니다](../Sources/LoopCensus/CensusReading.swift). [두 결과를 합칠 때](../Sources/LoopCensus/CensusLandmarks.swift) 같은 자리는 종류를 앞의 판정에서, 변의 위치를 잰 값에서 가져옵니다. 재는 방법과 정확도는 [화면 요소 조사](../Research/ScreenCensus/README.md)에 있습니다. [ScreenElement](../Sources/LoopCore/ScreenElement.swift)에는 글자 내용이 들어가지 않습니다. 같은 사각형을 [화면 미리보기](../Sources/LilLoop/Desktop/Sight/ElementOverlay.swift)와 충돌 판정에 씁니다.

[Terrain과 Gravity](../Sources/LoopCore/Terrain.swift)는 AppKit 전역 포인트로 손에서 내려올 지점과 다음 받침을 계산합니다. 낙하와 점프에는 시간에 대한 등가속도 식을 쓰고, 하강 중 두 프레임 사이에 지난 모든 윗변을 검사합니다. [PlatformMotion](../Sources/LilLoop/Desktop/PlatformMotion.swift)은 창의 이동, 받침 소실, 가림과 수평 이동을 처리합니다. 내부 카드에서는 다리를 올려 놓고 바깥 창에서는 걸터앉습니다.

1. [ActivityObserver](../Sources/LilLoop/Desktop/ActivityObserver.swift)가 허용한 앱의 창과 글줄·버튼·입력칸 등의 좌표를 제한된 범위에서 읽습니다. 허용한 앱이 맨 앞에 없어도 보이는 창이면 읽습니다. 창을 닫거나 최소화하는 시스템 버튼 등은 후보에서 뺍니다. 좌표는 메모리에서만 사용합니다. [AccessAtlas](../Sources/LoopCore/AccessAtlas.swift)가 창마다 마지막으로 읽은 결과와 다음에 읽을 시점을 관리합니다. 주기적으로 읽지 않고 [AccessWatch](../Sources/LilLoop/Desktop/AccessWatch.swift)가 받은 창 알림, 그 창의 입력, 캐릭터가 앉은 창인지에 따라 다시 읽습니다.
2. [Playground](../Sources/LoopCore/Placement.swift)가 주 디스플레이의 위쪽을 원점으로 쓰는 접근성 좌표를 AppKit 좌표로 바꿉니다. 디스플레이의 보이는 영역에 맞춰 메뉴 막대와 Dock을 피합니다.
3. 두 시점의 기본 설정에서 [끌어올린 손과 발의 위치](../Sources/LilLoop/Desktop/Touch.swift)를 [화면 속 사각형](../Sources/LoopCore/PlaySpace.swift)과 대조합니다. 큰 창 내부에서는 가까운 테두리만, 작은 카드에서는 그 카드도 후보가 됩니다. 지지면을 찾으면 윗변에 얇은 선을 그립니다. 내려놓고 나면 해당 창의 상대 좌표를 이용해 위치를 갱신합니다. 창이나 지지면이 사라지면 아래로 내려갑니다.
4. 바닥 시점에서 이동 범위를 화면 전체로 고르면 두 축의 좌표를 모두 사용합니다. 회전은 이전 진행 각도에서 가장 짧은 방향으로 계산하고, 걸음을 멈추면 올려다보기 전에 방향을 가다듬습니다.
5. [Director](../Sources/LilLoop/Desktop/Director.swift)는 [동작](../Sources/LilLoop/Desktop/Performance.swift)을 정합니다. 내장 이미지의 [손끝 위치](../Artwork/PhotoContact.swift)를 알파 채널에서 구해 손과 파문을 같은 점에 맞춥니다. 손 뻗기 미리보기에서는 이 앱의 프로필 버튼만 대상으로 삼습니다. 손짓은 실제 클릭을 보내지 않습니다.
6. macOS 15.2 이상에서 **창에서 자리 찾기**를 요청하면 자동 인식 중에는 맨 앞의 창을 확인하고 꺼져 있으면 사용자가 공유할 창을 고릅니다. [WindowStudy](../Sources/LilLoop/Desktop/Sight/WindowStudy.swift)가 [ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit/sccontentsharingpicker)으로 그 창을 최대 두 번 확인합니다. 기기에서 계산한 글자 영역을 피하고 손·발과 지지면의 정렬, 앞 창의 변경과 가림 여부를 확인합니다. 화면을 분석하지 않아도 일반 데스크톱 플레이는 동작합니다. [전송 범위와 동의 절차](Privacy.md)

### 자유 놀이

[FreePlay](../Sources/LilLoop/Desktop/FreePlay.swift)는 현재 디스플레이에 보이는 창과 인식된 요소를 [Playfield](../Sources/LoopCore/Playfield.swift)에 전달합니다. 겹친 창은 가려진 구간만 빼고 노출된 윗면과 모서리를 남깁니다. 메뉴 막대와 Dock 영역은 제외합니다. 화면 자동 인식이 꺼져 있어도 별도 허가가 필요 없는 창 테두리와 자체 레이아웃을 쓸 수 있습니다.

- [PlayPlanner](../Sources/LoopCore/PlayPlanner.swift)는 도움닫기 거리, 점프 속도와 체력으로 도달할 수 있는 후보를 구합니다. 각 착지점에서 이어지는 길과 최근 방문·실패를 고려해 한 동작을 선택합니다. 두 자리를 반복하면 다른 목적지까지 경로를 찾습니다. [Pursuit](../Sources/LoopCore/Pursuit.swift)는 커서가 움직이거나 놀이터에서 파란 점으로 부를 때 발판을 잇는 경로를 계산합니다.
- [Interest](../Sources/LoopCore/Interest.swift)는 가까운 요소의 종류, 크기, 거리와 캐릭터의 성향에 따라 관찰, 손 뻗기, 앞발로 건드리기, 걸터앉기 등을 제안합니다. 같은 버튼에도 여러 가지 반응이 가능합니다. 동작 도중 가림이나 위치가 바뀌면 대상을 다시 확인합니다. 마지막 목적지와 탐색 기록은 자유 놀이가 끝날 때 없어집니다. 바라보던 것에 손을 뻗고 건드리던 것에 앉는 식으로 반응이 이어집니다. 올라설 수 있는 버튼까지는 경로를 찾아 가고, 같은 윗면에 낮게 놓인 글줄이나 아이콘은 도움닫기 거리만큼 물러난 뒤 뛰어넘습니다. 뛰는 성향이 강한 캐릭터는 그런 자리가 한 번에 갈 수 있는 윗면에 있으면 먼저 그쪽으로 갑니다. 착지할 곳에 다른 요소의 윗변이 걸리면 넘지 않습니다. 버튼 안의 글자는 따로 대상으로 삼지 않습니다.
- [PlaySimulation](../Sources/LoopCore/PlaySimulation.swift)은 화면 평면에서 1/120초 단위로 속도, 낙하, 지면 마찰, 벽과의 충돌, 가장자리 잡기와 착지를 계산합니다. 순간 위치 사이로 지나간 발판도 검사합니다. 발판이 움직이면 새 위치에 맞춰 균형을 잡습니다. 발판이 사라지면 마지막 속도를 이어받습니다.
- [LiveMotion](../Sources/LoopCore/LiveMotion.swift)은 이동 거리로 보행 주기를 정하고 손, 발, 골반, 시선의 반응을 감쇠시킵니다. [Kinetic](../Artwork/Kinetic.swift)은 [사진에서 측정한 단면](../Artwork/Skin.swift)으로 만든 입체 모델을 Metal로 그립니다. 몸을 돌리면 같은 관절과 표면이 3차원으로 회전합니다. 고양이의 꼬리와 귀, 선수의 공과 보호대, 새의 날개와 부리도 몸의 속도와 무게중심에 맞춰 움직입니다. 투명 영역은 렌더링한 알파값으로 판정합니다.
- 걸음새는 자세 목록이 아니라 규칙입니다. 네발 동물의 몸통은 척추 마디 17개가 나눠 들고, 달릴 때 앞발이 떠난 뒤 등을 말았다가 뒷발로 밀 때 폅니다. 웅크림과 착지에서도 말고 도약에서는 폅니다([Quadruped](../Artwork/Quadruped.swift)). 두발 캐릭터는 초당 몸길이 약 1 이하에서 걷습니다. 디딘 다리를 거의 편 채 걸음 한가운데서 골반이 가장 높고, 발은 뒤꿈치로 닿아 발끝으로 떠납니다. 그보다 빠르면 공중에 뜨는 달리기로 넘어갑니다([Biped](../Artwork/Biped.swift), [FootRoll](../Artwork/Paces.swift)). 병아리, 오리, 앵무새, 퍼핀은 걸을 때 머리를 제자리에 두었다가 앞으로 내밉니다([Avian](../Artwork/Avian.swift)).
- 다리를 끝까지 펴면 무릎이 한 프레임에 꺾이므로 [관절 계산](../Artwork/Skin.swift)은 마지막 3.5%를 점근적으로 폅니다. 착지 충격은 한 틱이 아니라 약 0.03초에 걸쳐 몸에 전달하고, 걸음 폭이 커지고 줄어드는 것도 관성을 갖습니다. 같은 발판 위의 짧은 이동(몸길이 1.4 이하)은 최고 속도의 40%로 걷고, 길수록 달리기에 가까워집니다([PlayPlanner](../Sources/LoopCore/PlayPlanner.swift)).
- [놀이터](../Sources/LilLoop/Interface/PracticeView.swift)와 [데스크톱](../Sources/LilLoop/Desktop/Director.swift)은 디스플레이 갱신 시점에 맞춰 두 물리 상태 사이를 보간합니다. 물리 갱신 횟수와 화면 표시 횟수는 다릅니다. 놀이터의 자유 놀이에서는 장애물을 옮기거나 호출 지점을 바꿀 수 있습니다. 코스 연습은 같은 동작을 원하는 시점에서 확인할 수 있도록 구성했습니다.

자율 행동을 고를 때는 체력, 연령, 주변 공간과 설정을 먼저 확인합니다. 평소의 동작과 터치에 대한 반응은 각각 최근 세 번의 선택을 기억합니다. 방금 한 동작은 다음 추첨에서 비중을 낮추고, 아직 한 번도 보이지 않은 동작은 기회가 왔을 때 비중을 높입니다. 사용자가 **개인기**에서 고른 동작은 이 추첨을 거치지 않습니다.

### 세로선과 손에서 떠난 물체

- [PlayPole](../Sources/LoopCore/PlayPole.swift)은 창 안의 긴 세로선을 화면 좌표로 맞추고, 다른 창이나 입력 칸과 겹친 부분을 잘라 냅니다. 손을 번갈아 올릴 때는 한쪽을 고정하고, 내려올 때는 두 손이 같이 미끄러집니다. 창이 조금 움직이면 잡았던 지점을 따라갑니다. 잡은 부분이 가려지거나 창이 사라지면 손을 놓습니다.
- [BallPlay](../Sources/LoopCore/BallPlay.swift)는 120Hz로 움직이는 물체가 한 번의 계산 사이에 지나간 구간까지 검사합니다. 빠른 공도 가는 구분선을 통과하지 않습니다. 벽 패스의 경우 반사 직후 느려지는 속도까지 반영해 발이나 손이 있는 높이로 돌아오는 시간을 구합니다. 내려올 때 발판에 걸리면 통과할 수 있는 다른 속도를 찾습니다. 받을 수 없을 때는 착지한 물체까지 쫓아갑니다.
- [ToyHandling](../Sources/LoopCore/ToyHandling.swift)은 손, 앞발, 부리에 맞는 출발점과 회수 거리를 정합니다. 깃털은 떨어질 때 흔들리고, 테니스공은 코기의 입에 물려 출발점으로 돌아갑니다. [PlayObjects](../Sources/LilLoop/Desktop/PlayObjects.swift)와 캐릭터가 같은 회수 시점을 써서 물체를 한 번만 표시합니다.
- [SportsKit](../Sources/LoopCore/SportsKit.swift)은 종목별 설정을 구분합니다. 인종·배경은 기록용 항목이며 모델의 모양과 물리에 관여하지 않습니다. [Kinetic](../Artwork/Kinetic.swift)은 팀과 외모가 같은 모델을 재사용하고, 동시에 요청한 모델을 한 번만 만듭니다. 캐시는 32MiB와 7개 한도에서 오래 사용하지 않은 항목부터 비웁니다. 표시 중인 모델은 교체할 준비가 끝날 때까지 화면에서 유지합니다.

### 성장 사진과 미리보기

아래는 성장 장면과 일부 미리보기, 위에서 내려다보는 시점 등에 쓰는 기존 사진 표시 방식입니다. 자유 놀이와 코스의 이동 동작은 위의 관절 모델을 사용합니다.

[Core Animation 레이어](https://developer.apple.com/documentation/quartzcore/calayer)에 투명 PNG를 올립니다. 열두 가지 기본 모습에 대해 [Art.swift](../Artwork/Art.swift)가 연령과 동작에 맞는 원본 시트를 선택합니다. [빌드 전 검사](../Scripts/MeasureAtlases.swift)가 투명 시트 77개에서 1,436개 영역과 몸통 중심을 측정해 [Frames.json](../Artwork/Media/Frames.json)에 기록합니다. 원본과 잘라낸 이미지는 별도의 NSCache에 보관해 ImageIO 디코딩을 줄입니다.

- 아기는 측면과 위에서 본 자세를 각각 네 장씩 사용합니다. 걸을 때는 측면 세 자세를 네 박자로, 위에서는 정수리와 어깨가 보이는 네 자세를 씁니다. 이동 거리를 기준으로 박자를 정합니다. 자세를 바꿀 때는 머리·몸통·접지점에 맞춰 원본 사진을 놓습니다. 들린 아기는 팔과 다리 위치가 다른 세 자세로 반응하고, 내려놓을 때는 별도 사진에서 손을 짚고 걸터앉습니다. [사진별 출처](Prompts/Play/README.md)
- 사진과 사진 사이의 움직임은 [Physique](../Sources/LoopCore/Physique.swift)가 계산합니다. 받침점(발, 앉은 자리, 잡은 손)의 위치만 입력으로 받아 1/240초 간격으로 적분합니다. 서 있거나 앉아 있을 때는 감쇠 스프링으로 체중 이동, 상체 기울기, 무릎 굽힘, 고개 움직임과 호흡을 구합니다. 들려 있거나 공중에 있을 때는 관절 한계가 있는 2절 진자로 몸통과 다리의 흔들림을 구합니다. 걷다 멈추면 상체가 앞으로 쏠렸다 돌아오고, 착지하면 눌렸다 펴집니다. 같은 입력에는 같은 결과가 나옵니다.
- [Puppet](../Sources/LilLoop/Desktop/Puppet.swift)은 사진 한 장을 가로 띠 30개로 나누고 띠마다 기울이거나 늘려 그 자세를 그립니다. 픽셀을 새로 만들지 않고 얼굴을 다시 그리지 않습니다. [Liveliness](../Sources/LilLoop/Desktop/Liveliness.swift)는 화면 갱신에 맞춰 평소 30Hz, 움직임이 클 때 60Hz로 자세를 갱신합니다. 사진이 바뀌면 이전 사진을 짧게 겹쳐 넘기고 몸이 한 번 눌리며 옮겨 갑니다. 포인터가 가까우면 그쪽으로 몸을 기울이고, 포인터가 몸 위를 빠르게 지나가면 밀립니다. 누르면 살짝 눌렸다 돌아옵니다.
- 손이 움직이는 중에 놓으면 던지기가 됩니다. [Toss](../Sources/LoopCore/Physique.swift)가 포물선, 공기 저항, 화면 가장자리와 바닥에서의 반발, 미끄러짐을 계산합니다. 내려오다 만나는 창 윗변에는 일반 낙하와 같은 규칙으로 착지합니다. 발판 윗변 가까이에서 놓으면 던지지 않고 그 자리에 올려놓습니다. 놓는 속도는 마지막 0.11초의 포인터 위치를 최소제곱으로 맞춰 구하므로 손을 멈춘 뒤 놓으면 그대로 떨어집니다.
- 위치와 사진은 이동 중 약 60Hz, 짧은 상호작용은 약 24Hz로 정합니다. 정지 중에는 다음 자세에 맞춰 빈도를 낮추고 그 사이는 위 시뮬레이션이 채웁니다. 패널이 가려지면 시뮬레이션도 쉽니다. 동작 줄이기가 켜져 있거나 개인 사진을 표시할 때는 시뮬레이션 없이 정지 사진을 그대로 씁니다. 동작 줄이기나 집중 타이머가 활성화되면 자율 산책을 멈춥니다.
- 나이에 따라 키를 보간하고, 생애 단계에 도달하면 표정·옷·자세 세트를 바꿉니다. 가족 방문 때는 공개된 연령별 자세를 가족에게도 적용합니다. 같은 연령대의 가족은 닮게 보일 수 있습니다.
- 기본 인물의 성장 모습은 정해진 방향과 포즈를 가진 실사풍 2D 애니메이션입니다. 자세 사이에 얼굴이나 옷의 디테일이 약간 바뀔 수 있습니다.

### 놀이터와 데스크톱의 장애물 동작

[DesktopActor](../Sources/LoopCore/DesktopActor.swift)는 프로필과 별개로 데스크톱에 나타날 모습을 정합니다. 선택을 저장하지 않은 이전 프로필은 기본 인물로 시작합니다. [ActionPhotos](../Artwork/ActionPhotos.swift)는 [실사풍 자세와 배경](Prompts/Action/README.md)에서 필요한 칸을 골라 투명도와 함께 캐시합니다. [측정 도구](../Scripts/MeasureAction.swift)가 계산한 윤곽, 중심과 이웃 칸의 경계를 사용합니다. 털이나 장갑 가장자리를 누를 때도 표시된 사진의 투명도를 검사합니다. 개발 중 사진이 빠졌을 때는 [Studio](../Artwork/Studio.swift)의 관절 모델을 쓸 수 있습니다. 배포 검사에서는 사진이 빠지면 빌드가 실패합니다.

[Terrain.obstacle](../Sources/LoopCore/Obstacles.swift)은 진행 방향의 가까운 모서리, 도움닫기 구간, 머리 위 여백과 착지점을 검사합니다. 좁고 낮은 장애물은 넘어가고 넓은 단은 위에 착지합니다. 높은 벽은 모서리에 손이 닿는 위치까지 포물선을 그리며 접근합니다. 통과할 수 없는 옆면 앞에서는 `walkLimit`이 걸음을 제한합니다.

[ParkourMove](../Sources/LilLoop/Desktop/Parkour.swift)는 도움닫기부터 착지까지 같은 시계로 위치와 관절의 움직임을 정합니다. 손과 앞발로 버티는 동안에는 모서리를 기준으로 몸통과 다리의 위치를 정합니다. 새는 발이 윗면까지 올라오는 궤적을 쓰고 날개를 접습니다. 도중에 창이 움직이거나 가려져 경로가 사라지면 몸의 현재 위치에서 낙하를 시작합니다.

[다섯 연습 코스](../Sources/LilLoop/Interface/Course.swift)도 같은 경로 계산을 사용합니다. 확대 화면은 현재 시점 주변의 위치에 가중치를 주어 몸을 따라갑니다. 슬라이더를 거꾸로 움직여도 같은 자세와 위치가 보입니다. [그림자](../Sources/LilLoop/Desktop/FootShadow.swift)는 공중에서 높이에 따라 퍼지고, 모서리에서는 무게가 실리는 손과 발을 따라갑니다. 이 바닥 그림자는 땅이 그려진 코스에서만 씁니다. 옆에서 보는 데스크톱에서는 창 전체가 세워진 한 면이고 글줄이나 버튼 윗변에는 깊이가 없으므로, 바닥에 깔리는 타원을 그리지 않고 macOS의 창 그림자처럼 캐릭터 윤곽이 조금 아래로 떨어지는 그림자만 씁니다. 손에 들린 동안에는 그 그림자가 더 아래로 넓게 퍼집니다. [화면에서 달리기](../Sources/LilLoop/Desktop/DesktopCourse.swift)는 실제 화면 위에 투명 배경의 장애물과 캐릭터를 함께 그리고 종료 시 원래 위치와 선택으로 돌아갑니다.

### 생애, 목표, 활동은 서로 다른 시계를 씁니다

[LoopCore](../Sources/LoopCore)는 AppKit에 의존하지 않습니다. [LifeClock](../Sources/LoopCore/Time.swift)은 기준 나이와 실제 경과 시간으로 나이를 계산합니다. 사계절과 한 계절은 [시간표](Growth.md)의 나이와 경과일 사이를 구간별로 선형 보간하며 이를 역산해 다음 생일도 표시합니다. 현실과 함께 및 일정한 속도는 한 살당 고정된 초를 사용합니다. [아기의 다섯 순간](../Sources/LoopCore/FirstMoments.swift)은 현재 월령으로 다시 계산합니다. 성장 속도를 바꾸기 전에 현재 나이와 이전 사건부터 확정합니다. 앱을 꺼 둔 사이의 생일과 가족 사건도 시간순으로 복원합니다. Mac의 날짜를 임의로 변경하면 나이와 타이머에 영향을 줄 수 있습니다.

목표는 완료한 현지 날짜를 저장합니다. 타이머는 종료 예정 시각을 이용해 앱이 닫혀 있었던 경우에도 실제로 끝난 날에 한 번만 완료합니다. 앱 시간은 연속된 두 관찰 사이의 시스템 가동 시간 차이로 더합니다. 날짜 또는 앱 전환, 관찰 중지, 긴 관찰 공백을 가로질러 더하지 않습니다.

[Growth.swift](../Sources/LoopCore/Growth.swift)는 원본 기록에서 친밀도와 마음, 장기 성향을 다시 계산합니다. [Character.swift](../Sources/LoopCore/Character.swift)는 이 성향으로 생애별 이야기와 로컬 대사를 선택합니다. 사용자 대화에 대한 응답은 규칙 기반입니다. 외부 AI 서비스와 계정은 필요하지 않습니다.

저장은 Foundation Codable과 원자적 파일 교체를 사용합니다. 외부 데이터베이스 없이 한 사용자와 최근 30일의 활동 합계를 관리할 수 있고, 자신의 파일을 복사해 백업하기도 쉽습니다. 동시 편집이나 여러 기기 동기화는 지원하지 않습니다. [저장과 동의 모델](Privacy.md)에 보관 기간과 한계를 정리했습니다.
