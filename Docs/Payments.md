# 결제 (Paddle)

캐릭터는 Paddle(판매 대행사)을 통해 판매합니다. 앱은 결제 화면을 믿지 않고, 서버가 Paddle 웹훅 서명을 확인해 기록한 결과만 믿습니다. 팔지 않고 한 사람에게 주는 캐릭터는 [코드](Codes.md)로 줍니다.

## 흐름

1. 앱 스토어의 구매 버튼 → `POST https://www.lilloop.app/api/live/checkout` (설치 키를 Bearer로 보냄)
2. 서버가 Paddle에 거래를 만들고 `https://www.lilloop.app/pay/?_ptxn=txn_…` 를 돌려줌 → 앱이 스토어 위 시트(WKWebView, `CheckoutSheet.swift`)로 엶. 시트의 '브라우저에서 열기'로 같은 페이지를 기본 브라우저에서 열 수 있음 (2026-12-19부터, 그 전에는 바로 브라우저)
3. `/pay/` 페이지가 Paddle.js 오버레이 결제를 엶. 끝나면 `lilloop://purchase?t=txn_…` 로 돌아가기 링크. 시트 안에서는 이 링크와 서버의 구매 확인이 시트를 닫고, 사이트의 다른 링크는 브라우저로, 결제 쪽이 여는 창(PayPal 등)은 앱 안 작은 창으로 엶(`CheckoutRoute.swift`)
4. Paddle → `POST /api/live/webhook` (`transaction.completed`, `adjustment.created`, `adjustment.updated`). 서명(`Paddle-Signature`, 30초 허용)을 확인한 뒤 원장에 기록
5. 앱 → `GET /api/live/entitlements` 로 보유 캐릭터를 다시 받음. 돌아가기 링크는 새로고침만 하고 권한을 주지 않음

같은 이벤트가 다시 오면 `duplicate`, 같은 번호에 다른 내용이면 409. 주문 상태는 받은 사실 전체(결제, 승인된 환불 합계, 진행 중인 지불 거절)로 매번 계산하므로 이벤트 순서가 바뀌어도 결과가 같습니다. 환불은 Paddle이 승인한 뒤에만 캐릭터를 회수합니다.

## 스위치

| 위치 | 값 | 기본 | 꺼져 있으면 |
|---|---|---|---|
| 앱 `Packaging/Info.plist` | `LLStoreSales` | `false` | 0.3.0과 같은 스토어. 네트워크 요청 없음 |
| Vercel Production | `PADDLE_LIVE_SALES_ENABLED` | `false` | 새 결제는 `503 sales_disabled`. 이미 산 캐릭터 조회와 환불 웹훅은 계속 동작 |

## 운영 상태 (2026-12-19)

- 0.4.0(`LLStoreSales=true`) 공개, www.lilloop.app 라이브 판매 켜짐(`PADDLE_LIVE_SALES_ENABLED=true`)
- Vercel: Krunchmallow 팀 `lilloop-site`, 함수 리전 `icn1`, Production 환경 변수만 설정(Preview에는 없음)
- 원장 DB: Supabase Krunchmallow 조직 `lilloop` 프로젝트(`jsmyuxjremdgteqhqptn`, 서울), 트랜잭션 풀러 `aws-1-ap-northeast-2.pooler.supabase.com:6543`. 연결은 Supabase Root 2021 CA로 검증(`supabase-ca.js`), 테이블은 RLS 켜짐(정책 없음 → REST API로 읽기·쓰기 불가)
- Paddle 라이브: 기본 결제 링크 `https://www.lilloop.app/pay/`, 웹훅 `ntfset_01ma58tpw04gncft1cn2h6ca1k` 활성. 명세서 표시는 `BANDAL` 그대로


- Vercel → Project → Settings → Environment Variables. Production에는 `PADDLE_LIVE_*`, Preview에는 `PADDLE_SANDBOX_*`, 둘 다 `DATABASE_URL`. 이름과 대시보드 위치는 `Site/api/_dev/env.example`.
- API 키와 웹훅 시크릿은 저장소·로그·채팅에 두지 않습니다. 로컬 사본은 저장소 밖 `~/.config/lilloop/store.env`(600).
- 원장 테이블: `Site/api/_lib/schema.sql` 을 데이터베이스에 한 번 실행.

## Paddle 항목 (공개 ID)

| | 샌드박스 | 라이브 |
|---|---|---|
| 상품 | `pro_01ma583dkcdfczr8ktsc6pnaeb` | `pro_01ma58tm8xex31jww6atsx6bfc` |
| 1개 ₩1,100 | `pri_01ma583e2rt32waehhmdykxbbc` | `pri_01ma58tmrdmrc339ty0sy0jsxe` |
| 5개 ₩4,900 | `pri_01ma583ea8stfxw10bxf0qc7sw` | `pri_01ma58tn1mw5r89ay9zhj8eqsh` |
| 전체 ₩13,000 | `pri_01ma583ehfrfakfahe684c8zs2` | `pri_01ma58tn8zv46wrph7cayqmeem` |
| 웹훅 목적지 | `ntfset_01ma583fpqcjrm8jsd9n4s9gnz` (시험 터널) | `ntfset_01ma58tpw04gncft1cn2h6ca1k` (비활성) |

가격은 모두 KRW, 1회 결제, 체험 없음, 세금 포함(`tax_mode=internal`). `node Site/api/_dev/inspect.js <env 파일> live` 로 읽기만 해서 확인할 수 있습니다. `provision.js` 는 `--create-live` 없이는 라이브에 아무것도 만들지 않습니다.

## 시험

- 서버: `cd Site && npm test` (PGlite로 실제 Postgres 드라이버까지)
- 가짜 Paddle 로컬 서버: `node Site/api/_dev/server.js` → `POST /__fake/pay|decline|refund|approve|reject|chargeback|resend?t=txn_…`
- 실제 샌드박스: `node --env-file=<store.env> Site/api/_dev/server.js` + https 터널. 터널 도메인을 샌드박스 My account → Settings → Website approval (`sandbox-vendors.paddle.com/settings/website-approval`)에 추가해야 거래가 만들어짐
- 앱: `swift test`. 디버그 빌드만 `LILLOOP_STORE=sandbox LILLOOP_STORE_ORIGIN=<https 주소>` 로 샌드박스 서버를 쓰고, 저장은 `~/Library/Application Support/LilLoop-Sandbox` 에 따로 함
- 앱↔서버 끝까지: `LILLOOP_E2E_ORIGIN=… LILLOOP_E2E_DIR=… LILLOOP_E2E_STEP=checkout:single:fox|expect:fox|expectNot:fox|status swift test --filter EndToEndTests`

## 라이브 켜는 순서 (승인 후)

1. Paddle 라이브 → Checkout → Checkout settings (`vendors.paddle.com/checkout-settings`) → Default payment link 를 `https://www.lilloop.app/pay/` 로
2. Vercel Production 환경 변수와 `DATABASE_URL` 설정, `schema.sql` 실행, `PADDLE_LIVE_SALES_ENABLED=false` 로 배포
3. `https://www.lilloop.app/api/live/config` 가 `enabled:false` 와 세 가격을 돌려주는지 확인
4. Paddle 라이브 → Events → Notifications (`vendors.paddle.com/notifications-v2`) 에서 `ntfset_01ma58tpw04gncft1cn2h6ca1k` 활성화
5. `PADDLE_LIVE_SALES_ENABLED=true` 후 재배포. `LLStoreSales=true` 로 만든 비공개 빌드로 Catalog → Discounts의 100% 할인 코드로 실제 카드 결제 → 앱 반영 확인(0원이라 환불할 것이 없음). 회수까지 보려면 ₩1,100 1건을 결제하고 Transactions에서 환불 → 승인 뒤 회수 확인. 디버그 빌드의 `LILLOOP_STORE` 는 샌드박스만 가리킴
6. `LLStoreSales=true` 로 앱을 빌드·공증해 배포. 가격 페이지 문구 갱신

## 끄기

Vercel에서 `PADDLE_LIVE_SALES_ENABLED=false` 후 재배포. 새 결제만 막히고, 이미 산 캐릭터와 환불 처리는 그대로 동작합니다. 앱 쪽은 `LLStoreSales=false` 빌드.
