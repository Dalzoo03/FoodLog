# FoodLog Mediator Log

## 현재 상태 확인 (2026-12-06 17:36 KST)
- **작업 공간**: `/Users/dalzoo/orca/workspaces/FoodLog/FoodLog` (`/Users/dalzoo/Desktop/FoodLog` 경로는 존재하지 않음 확인)
- **브랜치 / 커밋**: `feature/codex-backend` @ `56e16c0` (`feat(backend): load nationwide MOIS catalog and retire Seoul source`)
- **워킹 트리**: 미커밋 변경 없음 (clean)
- **기존 FoodLog Orca worker**: 없음 (`orca orchestration worker-list --environment local` 확인)
- **기존 진행 로그**: `mediator-log.md` 없음 → 본 파일로 최초 생성

---

## 작업 1: `CatalogImporter` 원자적 디렉터리 수입 + 오류 진단 개선 + `deleteRestaurant` 동시성 보강
- **담당자**: Claude (구현·테스트) → Codex (독립 검증)
- **상태**: 완료 (Codex 독립 검증 통과)
- **Claude 구현 결과 (`feature/codex-backend` @ `eed86af`)**:
  - `CatalogImporter`: 디렉터리 내 모든 청크를 먼저 읽고 검증한 뒤 단일 `@Transactional` `PlaceStore.importCatalogs`로 일괄 upsert. 실패 시 레코드/절대경로 없이 청크 번호 및 실패 유형(크기 초과 / JSON 파싱 / Bean Validation 필드 경로)만 노출.
  - `PlaceStore.deleteRestaurant`: `@Transactional` 적용 및 `DataIntegrityViolationException` → `ApiException(409)` 매핑.
  - 테스트: 2번째 청크 실패(잘못된 좌표 / 공백 상호명) 시 1번째 청크까지 롤백 및 `chunk #2`, `places[0].name` 메시지 검증 추가.
  - 검증 결과: Docker Postgres 기동 후 `./mvnw test` 실행 → `Tests run: 10, Failures: 0, Errors: 0, BUILD SUCCESS`.
- **Codex 독립 검증 결과 (`ctx_a415fa9d4ff9`)**:
  - `git show eed86af` 코드 리뷰 및 `./mvnw test` 독립 실행 통과 (`Tests run: 10, Failures: 0, Errors: 0, Skipped: 0`, 5.625초).
  - 핵심 로직(단일 트랜잭션 롤백, 민감정보 미노출, FK→409 매핑) 모두 정상 확인.
  - 비차단 참고 사항: `deleteRestaurant` FK catch 경합 전용 테스트 및 크기 초과/JSON 파싱 오류 메시지 실행 테스트는 미포함 (운영 확장 전 보강 가능).

---

## 작업 2: 전국 MOIS 증분 갱신(`--since 20261205173724`) 실검증
- **담당자**: Claude (`ctx_fa214edd0f56`, 실행·검증·필요 시 수정) → Codex (수정 발생 시 독립 검증)
- **상태**: 완료 (Codex 독립 검증 통과)
- **Claude 실검증 및 수정 결과 (`feature/codex-backend` @ `fc736b7`)**:
  - 증분 수집(`--since 20261205173724`): 1청크 **1,407건** (`OPEN` 870, `CLOSED` 537, `OTHER` 0 / `GENERAL` 936, `REST` 416, `BAKERY` 55 / `sourceUpdatedAt` `2026-12-05 21:15:42`~`22:50:42`).
  - **발견한 버그**: MOIS 증분 API 응답의 `CRD_INFO_X/Y`가 전건 공백이어서 기존 upsert가 기존 1,010개 장소(영업 504, 폐업 506)의 좌표를 `NULL`로 덮어쓸 위험 확인.
  - **수정 (`fc736b7`)**: `PlaceStore` upsert에서 좌표를 `COALESCE`로 기존 값 보존하도록 수정, `reimportWithoutCoordinatesKeepsKnownCoordinates` 테스트 추가. `./mvnw test` 11/11 통과(`BUILD SUCCESS`).
  - **실 DB 수입 검증**: PostgreSQL `891,209 → 891,548`행 (+339 신규: OPEN 335, CLOSED 4), 기존 1,010건 좌표 보존, 폐업(`새들러컴퍼니 소공로`, `성수르치아바타랩`) 기본 제외/`includeClosed=true` 노출, 상호 변경(`파리바게뜨 40계단점`, `파리바게뜨 평촌샘마을점`) 새 이름으로 검색 + 좌표 유지 확인.
- **Codex 독립 검증 결과 (`ctx_612241b10c93`)**:
  - `git show fc736b7` 코드 리뷰 및 `./mvnw test` 독립 실행 통과 (`Tests run: 11, Failures: 0, Errors: 0, Skipped: 0`, 3.241초).
  - 결함 없음: `COALESCE` 좌표 유지·신규 쌍 갱신·반쪽 좌표 거부(`validateCoordinates` + DB CHECK) 정상 확인.

---

## 결정 및 병합 (2026-12-06 17:49 KST)
- **결정**: `feature/codex-backend`를 `dev`에 병합 후 push (사용자 위임: "너가 판단해서 해").
- **근거**: Spring 백엔드, 전국 MOIS 수집·증분 갱신, 좌표 보존 수정(`fc736b7`), iOS `/public-places` 연동이 모두 단위·실서버·Codex 독립 검증을 통과한 상태. 별도 대형 작업(iOS-서버 DB 동기화 등)을 얹기 전에 검증된 기준선을 `dev`에 반영하는 것이 안전함.
- **결과**: `origin/dev` 반영 완료 (`c85af3f`), GitHub 기본 브랜치 `dev`로 전환.

---

## 작업 3·4: README 스크린샷 갱신 (`82dbf21`, `01548cb`)
- **내용**: `큰 글씨 (Dynamic Type)` 미리보기 제거 → 실제 Spring + Postgres(MOIS) + 네이버 검색 API 연동 스크린샷(`place-search-live.png`) 교체, `photo-editor.png`/`photo-preview.png`를 실제 음식·카페 사진 2장(크루아상·라떼, 트러플 파스타)으로 재촬영.
- **결과**: `dev` 병합 및 `origin/dev` push 완료 (`3e46251`).

---

## 작업 5: 리스트 카드 대표 음식 사진 썸네일 표시 (`00d05f9`, `7509fca`)
- **담당자**: Claude (구현·수정) → Codex (독립 검증·재검증)
- **상태**: 완료 (Codex 최종 검증 통과)
- **구현 내용**:
  - `VisitedPlaces.swift`: `RepresentativePhoto.pick` 추가 — 사진이 있는 가장 최근 방문의 첫 번째(`position` 순) 사진 선택, 최근 방문에 사진이 없으면 이전 방문으로 폴백, 사진 없으면 `nil` (SwiftData 스키마 변경 없음).
  - `VisitedPlacesHome.swift`: 64×64 둥근 썸네일(`VisitPhotoThumbnail`, cornerRadius 14) 표시, 사진 없는 가게는 기존 텍스트 레이아웃 유지.
  - `7509fca` (Codex 리뷰 반영): 부모 `@Query`의 모든 방문 `id/updatedAt`을 `photoReloadKey`로 전달해 이전 방문 사진 편집·삭제 시에도 썸네일이 즉시 갱신되도록 보완.
- **검증 결과**:
  - Codex 독립 실행: `xcodebuild test -scheme FoodLog -destination "platform=iOS Simulator,name=iPhone 18 Pro" -only-testing:FoodLogTests` → 종료코드 0, **51/51 통과 (`TEST SUCCEEDED`)**.
- **대기 중**: `feature/codex-backend` (`7509fca` + 로그) → `dev` 병합·push 여부 확인 대기.
- **선정 근거**:
  - 이전 수집 시각(`20261205173724`)으로부터 24시간 이상 경과하여 미실행 상태였던 증분 갱신 및 폐업(`CLOSED`) 반영 경로를 실제 API와 PostgreSQL DB로 검증할 수 있는 시점.
- **완료 조건**:
  1. `backend/spring/tools/mois_catalog.py --since 20261205173724` 실행 결과(수집 건수, `OPEN`/`CLOSED`/`OTHER` 분포, 오류 여부) 확인.
  2. 수집된 증분 카탈로그를 Spring Boot(`FOODLOG_CATALOG_FILE`)로 수입해 `CLOSED` 반영 및 `GET /public-places` 기본 필터 / `includeClosed=true` 동작 확인.
  3. 버그가 발견되면 최소 수정·테스트·커밋 후 보고; 문제 없으면 검증 결과만 보고 (불필요한 코드 변경 없음).
- **선정 근거**:
  - `ponytail-review`에서 확인된 Must-fix 1건(`CatalogImporter`가 디렉터리 청크별로 개별 `@Transactional` 커밋해 뒷청크 실패 시 DB가 반쪽만 갱신되는 문제)과 Should-fix 2건(`deleteRestaurant` check-then-delete 500 가능성, 카탈로그 수입 실패 시 청크/필드 원인 미노출)이 미해결 상태.
  - 증분 갱신(`--since`) 실테스트 및 `dev` 병합 전에 데이터 무결성 결함을 먼저 닫는 것이 안전함.
- **고려한 대안 및 포기 이유**:
  - 증분 갱신(`--since`)을 먼저 실행하는 대안: 부분 커밋 버그가 남아 있는 상태에서 실데이터 재적재를 돌리면 오류 시 DB 정합성이 깨질 수 있어 수정 후 검증하기로 결정.
- **완료 조건**:
  1. `CatalogImporter`가 디렉터리 내 모든 `*.json` 청크를 먼저 파싱·검증한 뒤, `PlaceStore`의 단일 `@Transactional` 경로로 일괄 upsert하여 뒷청크 실패 시 전체 롤백.
  2. 수입 실패 시 레코드 내용/절대경로는 노출하지 않고 청크 순번과 실패 유형(크기/파싱/검증 필드명)만 안전한 메시지로 전달.
  3. `PlaceStore.deleteRestaurant()`가 `@Transactional` 및 `DataIntegrityViolationException` → `ApiException(409, ...)` 처리.
  4. 관련 JUnit 테스트 추가 및 `./mvnw test` 전체 통과, 커밋 SHA 고정.
