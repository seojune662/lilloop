import LoopCore

/// Short, actor-specific menu commands. Moving status captions remain in Repertoire.
enum TrickLabels {
    static func title(_ actor: DesktopActor, name: String) -> String? {
        switch actor {
        case .original:
            switch name {
            case "greeting": "손 흔들어 인사하기"
            case "sleepyEyes": "눈 비비며 졸기"
            case "bubbles": "비눗방울 터뜨리기"
            case "pinwheel": "바람개비 돌리기"
            case "toyCar": "장난감 차 굴리기"
            case "glider": "종이비행기 날려 받기"
            case "peekaboo": "까꿍놀이 하기"
            case "rattle": "딸랑이 굴리기"
            case "blockHug": "블록 품고 지키기"
            case "blocks": "블록 차곡차곡 쌓기"
            case "pageMark": "책갈피 꽂고 수첩 덮기"
            case "sketch": "수첩에 그림 그리기"
            default: nil
            }
        case .tabby:
            switch name {
            case "yarn": "실뭉치 굴려 실 낚기"
            case "feast": "밥그릇 비우기"
            case "knead": "방석 꾹꾹이하기"
            case "chase": "제 꼬리 쫓아 돌기"
            case "loaf": "식빵 자세로 졸기"
            case "stretch": "하품하며 기지개 켜기"
            case "wash": "앞발로 세수하기"
            case "beg": "앞발 흔들며 밥 조르기"
            case "flop": "누워서 배 보이기"
            case "puff": "놀라서 털 세우기"
            case "snub": "등 돌려 외면하기"
            default: nil
            }
        case .tuxedo:
            switch name {
            case "box": "상자 열고 앞발 넣기"
            case "groom": "앞가슴 털 고르기"
            case "nod": "앉아서 꾸벅꾸벅 졸기"
            case "zoomies": "제자리에서 우다다하기"
            case "chatter": "보이지 않는 새 노려보기"
            case "bow": "정중하게 인사하기"
            case "softshoe": "앞발로 스텝 밟기"
            case "startle": "놀라서 폴짝 뛰기"
            case "huff": "삐쳐서 꼬리 치기"
            case "crab": "등 세우고 옆으로 뛰기"
            default: nil
            }
        case .siamese:
            switch name {
            case "serviceBell": "벨 눌러 집사 부르기"
            case "yowl": "길게 울기"
            case "stare": "빤히 쳐다보기"
            case "wash": "앞발로 세수하기"
            case "stretch": "기지개 켜기"
            case "pounce": "장난감 쥐 덮치기"
            case "feather": "깃털 향해 뛰어오르기"
            case "shakepaw": "앞발 탈탈 털기"
            case "backtalk": "야옹 말대꾸하기"
            default: nil
            }
        case .corgi:
            switch name {
            case "slipperGuard": "앞발로 슬리퍼 지키기"
            case "cheekBrush": "털빗 기둥에 뺨 비비기"
            case "scentTrail": "낙엽 냄새 따라가기"
            case "shakePaw": "앞발 내밀어 악수하기"
            case "chinRest": "접은 담요에 턱 괴기"
            case "tug": "매듭 밧줄 물고 당기기"
            case "herd": "코로 공 세 개 몰기"
            case "beg": "앞발 들고 조르기"
            case "sploot": "배 깔고 엎드려 졸기"
            case "chase": "제 꼬리 쫓아 돌기"
            case "dig": "앞발로 땅 파기"
            case "catch": "날아온 공 물어 채기"
            case "shake": "온몸 털어 내기"
            case "bark": "엉덩이 흔들며 짖기"
            case "rollover": "배 보이며 뒹굴기"
            case "tilt": "고개 갸웃거리기"
            default: nil
            }
        case .fox:
            switch name {
            case "nestle": "쥐 장난감 곁에 쉬기"
            case "cache": "낙엽 밑에 열매 숨기기"
            case "sneeze": "킁킁대다 재채기하기"
            case "scratch": "뒷발로 귀 긁기"
            case "dig": "앞발로 땅 파기"
            case "startle": "놀라서 폴짝 뛰기"
            case "grin": "꼬리 흔들며 웃기"
            default: nil
            }
        case .rabbit:
            switch name {
            case "grassNest": "풀 물어 둥지 엮기"
            case "periscope": "뒷발로 서서 살피기"
            case "binky": "신나서 폴짝 뛰기"
            case "wash": "앞발로 얼굴과 귀 닦기"
            case "carrot": "당근 갉아 먹기"
            case "yawn": "하품하고 웅크려 졸기"
            case "thump": "뒷발로 바닥 구르기"
            case "flop": "옆으로 털썩 눕기"
            case "nudge": "코 벌름거리며 살피기"
            case "flick": "등 돌려 뒷발질하기"
            default: nil
            }
        case .panda:
            switch name {
            case "basketGuard": "대나무 바구니 지키기"
            case "pawPrint": "먹 묻혀 발도장 찍기"
            case "bambooFlute": "대나무 피리 연습하기"
            case "noseTickle": "대나무 잎으로 코 비비기"
            case "leafSort": "대나무 잎 고르기"
            case "bamboo": "대나무 껍질 벗겨 씹기"
            case "logroll": "대나무 통 앞발로 굴리기"
            case "wave": "앉아서 손 흔들기"
            case "doze": "앉은 채로 졸기"
            case "roll": "앞구르기 하기"
            case "scratch": "바닥에 등 비비기"
            case "topple": "뒤로 넘어져 발 잡기"
            case "glare": "못마땅하게 쳐다보기"
            default: nil
            }
        case .raccoon:
            switch name {
            case "inspectPoke": "돋보기로 빤히 살피기"
            case "balance": "저울로 도토리 무게 재기"
            case "tailComb": "줄무늬 꼬리 빗질하기"
            case "stash": "보물 주머니에 숨기기"
            case "treasurePolish": "헝겊으로 보물 닦기"
            case "rinse": "도토리 물에 씻기"
            case "lockbox": "보물 상자 걸쇠 열기"
            case "scheme": "두 손 비비며 궁리하기"
            case "scout": "일어서서 멀리 살피기"
            case "nibble": "도토리 갉아 먹기"
            case "nap": "하품하고 엎드려 졸기"
            case "raspberry": "코에 손 대고 혀 내밀기"
            case "caught": "들켜서 두 손 들기"
            default: nil
            }
        case .football:
            switch name {
            case "toss": "공 던져 올려 받기"
            case "bounce": "공 바닥에 튀기기"
            case "dance": "터치다운 춤추기"
            case "finger": "가운뎃손가락 들기"
            case "spike": "공 내리꽂고 환호하기"
            case "spin": "손끝으로 공 돌리기"
            case "breather": "물 마시며 숨 고르기"
            case "fumble": "놓칠 뻔한 공 잡기"
            case "flex": "근육 뽐내기"
            case "griddy": "그리디 추기"
            case "dougie": "더기 추기"
            case "backflip": "백덤블링"
            case "cartwheel": "옆돌기"
            case "dab": "댑 하기"
            case "floss": "플로스 추기"
            case "ickey": "아이키 셔플 추기"
            case "robot": "로봇 춤추기"
            case "naenae": "휩 앤 네네 추기"
            case "cabbage": "캐비지 패치 추기"
            case "highstep": "하이스텝 하기"
            case "horse": "말춤 추기"
            case "runningman": "러닝맨 추기"
            case "sprinkler": "스프링클러 추기"
            default: nil
            }
        case .soccer:
            switch name {
            case "keepups": "양발로 공 차올리기"
            case "thigh": "허벅지로 공 넘기기"
            case "sole": "발바닥으로 공 굴리기"
            case "chip": "칩슛 띄워 받기"
            case "balance": "발등에 공 올려 버티기"
            case "around": "공 주위로 발 돌리기"
            case "goal": "슬라이딩으로 골 자축하기"
            case "salute": "가슴 짚고 인사하기"
            case "wave": "공 띄우며 손 흔들기"
            case "breather": "공 두고 숨 고르기"
            default: nil
            }
        case .silk:
            switch name {
            case "pendulum": "밧줄 그네 타기"
            case "handclimb": "손 바꿔 밧줄 오르기"
            case "flag": "밧줄 옆으로 몸 펼치기"
            case "inversion": "거꾸로 매달려 인사하기"
            case "ribbon": "사프란 리본 펼쳐 돌기"
            case "chalk": "손에 초크 바르고 털기"
            case "knot": "밧줄 매듭과 고리 살피기"
            case "curtain": "공연 마무리 인사하기"
            case "ribbonwink": "리본 들고 윙크하기"
            case "breath": "손목과 어깨 풀기"
            default: nil
            }
        case .jet:
            switch name {
            case "hover": "쌍발 터빈으로 떠오르기"
            case "calibrate": "좌우 추진기 균형 맞추기"
            case "repair": "작은 터빈 분해해 고치기"
            case "wrench": "렌치 돌려 던져 받기"
            case "goggles": "고글 닦고 다시 쓰기"
            case "blueprint": "설계도 펼쳐 살피기"
            case "ignition": "추진기 시동에 놀라기"
            case "salute": "공구 들고 인사하기"
            case "listen": "터빈 귀에 대고 듣기"
            case "cooldown": "터빈 식히며 땀 닦기"
            default: nil
            }
        case .astronaut:
            switch name {
            case "sample": "암석 표본 통에 담기"
            case "bound": "저중력 공중제비 돌기"
            case "jetpack": "추진기 뿜으며 뜨기"
            case "doze": "졸다가 둥실 떠오르기"
            case "flag": "깃발 꽂고 경례하기"
            case "wrist": "손목 패널 켜고 인사하기"
            case "float": "공구 띄웠다 다시 잡기"
            case "moonwalk": "제자리 문워크하기"
            case "knock": "헬멧 톡톡 두드리기"
            case "stumble": "느리게 휘청거리기"
            default: nil
            }
        case .robot:
            switch name {
            case "service": "덮개 열고 볼트 조이기"
            case "headspin": "머리 한 바퀴 돌리기"
            case "dance": "로봇 춤추기"
            case "powerdown": "전원 껐다 다시 켜기"
            case "fault": "고장 직접 고치기"
            case "scan": "화면 밖 스캔하기"
            case "periscope": "목 빼고 둘러보기"
            case "wave": "손 흔들어 인사하기"
            case "alarm": "경보 울리기"
            case "finger": "손가락 욕하기"
            default: nil
            }
        case .knight:
            switch name {
            case "whetstone": "숫돌에 검날 갈기"
            case "victory": "검 높이 치켜들기"
            case "salute": "검 뽑아 경례하기"
            case "visor": "투구 면갑 올리기"
            case "bell": "울리는 투구 붙잡기"
            case "polish": "흉갑 닦아 광내기"
            case "doze": "검에 기대어 졸기"
            case "guard": "방패 들어 막기"
            case "kneel": "무릎 꿇고 맹세하기"
            case "fence": "상상 속 적과 검 겨루기"
            case "thumb": "엄지 깨물어 보이기"
            default: nil
            }
        case .ninja:
            switch name {
            case "smokeDecoy": "연막 구슬 터뜨리기"
            case "origami": "종이학 접어 올리기"
            case "bokkenCare": "목검 닦아 손질하기"
            case "fanGuard": "부채 펼쳐 경계하기"
            case "tea": "찻잔 감싸 차 마시기"
            case "scroll": "두루마리에 붓글씨 쓰기"
            case "ropeKnot": "밧줄 매듭 묶기"
            case "star": "표창 던져 올려 받기"
            case "backflip": "뒤로 공중제비 돌기"
            case "sword": "칼 뽑아 베고 꽂기"
            case "seals": "손으로 인 맺기"
            case "tiptoe": "발끝으로 살금살금 걷기"
            case "nap": "가부좌로 앉아 졸기"
            case "log": "통나무로 바꿔치기"
            case "guard": "자세 낮춰 겨루기 청하기"
            default: nil
            }
        case .firefighter:
            switch name {
            case "rescue": "아기 고양이 안아 살피기"
            case "hose": "호스로 물 뿌리기"
            case "flame": "발밑 불씨 밟아 끄기"
            case "axe": "도끼 휘두르기"
            case "flex": "근육 뽐내기"
            case "salute": "거수경례하기"
            case "radioCheck": "무전으로 안부 확인하기"
            case "waterBreak": "물 마시며 호흡 고르기"
            default: nil
            }
        case .penguin:
            switch name {
            case "guardEgg": "발등에 알 품기"
            case "warmFeet": "한 발 품고 부리 묻기"
            case "pebble": "둥지에 조약돌 놓기"
            case "iceSlide": "얼음 위 배로 미끄러지기"
            case "flipperClap": "날개 마주쳐 반기기"
            case "snowStack": "작은 눈덩이 쌓기"
            case "iceBalance": "부리 끝에 얼음 받치기"
            default: nil
            }
        case .chick:
            switch name {
            case "shellHelmet": "알껍데기 쓰고 빼꼼 보기"
            case "wormTug": "지렁이 당기다 놓치기"
            case "eggshell": "발로 알껍데기 흔들기"
            case "peck": "모이 하나씩 쪼아 먹기"
            case "flap": "날아 보려 날갯짓하기"
            case "cheep": "삐약삐약 울기"
            case "dandelion": "민들레 씨앗 불어 날리기"
            case "leafNest": "낙엽 이불 덮고 쉬기"
            default: nil
            }
        case .mallard:
            switch name {
            case "reedNest": "갈대 뽑아 챙기기"
            case "flap": "날개 활짝 펴서 털기"
            case "nap": "부리 등에 묻고 졸기"
            case "scold": "꽥꽥 따져 묻기"
            case "shake": "꼬리 흔들어 물기 털기"
            case "march": "제자리 행진하기"
            case "bubbleReply": "물거품 띄워 답하기"
            default: nil
            }
        case .owl:
            switch name {
            case "leafListen": "낙엽 밑 벌레 소리 듣기"
            case "swivel": "고개 뒤로 돌려보기"
            case "gauge": "고개 움직여 거리 재기"
            case "tilt": "고개 갸웃하며 바라보기"
            case "wink": "번갈아 천천히 윙크하기"
            case "fluff": "깃털 부풀려 털기"
            case "hoot": "부엉부엉 울기"
            case "pellet": "펠릿 토해 내기"
            case "doze": "한쪽 눈 뜨고 졸기"
            case "threat": "날개 펼쳐 위협하기"
            case "branch": "나뭇가지인 척하기"
            default: nil
            }
        case .parrot:
            switch name {
            case "perchBell": "부리로 횃대 종 흔들기"
            case "billWipe": "횃대에 부리 닦기"
            case "dance": "리듬 타며 고개 흔들기"
            case "nut": "호두 깨서 먹기"
            case "squawk": "놀라서 날개 퍼덕이기"
            case "talk": "말풍선 띄워 인사하기"
            case "doze": "발 품고 부리 갈며 졸기"
            default: nil
            }
        case .puffin:
            switch name {
            case "fishOffer": "물고기 내밀어 인사하기"
            case "billClean": "바닷돌에 부리 닦기"
            case "sandEels": "부리에 물고기 모으기"
            case "burrow": "마른 풀로 둥지 다듬기"
            case "beakDrum": "유목 두드려 답하기"
            case "seaShell": "나선 조개껍데기 굴리기"
            case "windTest": "해초로 바닷바람 재기"
            case "crash": "날아올랐다 고꾸라지기"
            case "billing": "화면에 부리 비비기"
            case "preen": "가슴 깃털 다듬기"
            case "nap": "부리 묻고 졸기"
            case "stamp": "제자리에서 발 구르기"
            case "gape": "부리 크게 벌려 흔들기"
            case "whirr": "날개 빠르게 퍼덕이기"
            case "startle": "깜짝 놀라 퍼덕이기"
            case "stare": "서글프게 바라보기"
            default: nil
            }
        case .gamst:
            switch name {
            case "ask": "상동호수공원 길 묻기"
            case "rattle": "스쿠터 위에서 덜덜 떨기"
            case "thanks": "“예, 감사드리고” 인사하기"
            case "askYou": "길 물어보기"
            case "dismount": "스쿠터에서 내려 몸 풀기"
            case "shotgun": "샷건 치기"
            case "peach": "황도 통째로 먹기"
            case "crash": "스쿠터에서 넘어지기"
            default: nil
            }
        }
    }
}
