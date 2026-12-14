# FoodLog · 음식점 다이어리

**“어디서, 누구랑, 뭘 먹었더라?” — 내 주변 식당을 바로 찾아 지도·사진·메모로 남기는 iOS 음식점 다이어리.**

![iOS](https://img.shields.io/badge/iOS-17%2B-2E7D4F?style=flat-square)
![UI](https://img.shields.io/badge/SwiftUI-SwiftData%20%2B%20Liquid%20Glass-2E7D4F?style=flat-square)
![Map](https://img.shields.io/badge/Map-NAVER%20Maps%20SDK%203.24.1-03C75A?style=flat-square)
![Backend](https://img.shields.io/badge/Backend-Spring%20Boot%204%20%2B%20PostgreSQL-336791?style=flat-square)
![Tests](https://img.shields.io/badge/Tests-iOS%2070%20%7C%20Backend%2018-E86A33?style=flat-square)

다녀온 맛집과 가고 싶은 곳을 **풀스크린 네이버 지도 · 매거진 리스트 · 음식 사진 · 누구랑/메뉴 메모**로 차곡차곡 기록하는 개인용 iOS 앱입니다.
전국 약 **89만 건의 행정안전부(MOIS) 공공데이터**를 PostgreSQL에 적재해 내 주변 거리순으로 10ms대에 검색·영구 저장하고, 네이버 지역검색 API는 약관을 준수해 **임시 참고 조회**로만 분리했습니다.
저장된 식당·방문 기록·사진은 모두 SwiftData로 기기에 보관되어 오프라인에서도 자유롭게 열람하고 기록할 수 있습니다.

---

## 화면

| 풀스크린 지도 홈 | 핀 상세 바텀시트 | 매거진 리스트 보기 |
|:---:|:---:|:---:|
| <img src="docs/previews/stitch/01-map-home.png" width="230" alt="풀스크린 네이버 지도 홈 화면"> | <img src="docs/previews/stitch/02-pin-bottom-sheet.png" width="230" alt="핀 선택 시 열리는 바텀시트"> | <img src="docs/previews/stitch/03-recent-place-list.png" width="230" alt="음식 사진 중심 매거진 리스트 보기"> |

| 실제 API 검색 (공공데이터 + 네이버 참고) | 방문 기록 & 사진 첨부 · 크롭 | 첨부 사진 전체보기 |
|:---:|:---:|:---:|
| <img src="docs/previews/stitch/place-search-live.png" width="230" alt="공공데이터 후보와 네이버 임시 참고 검색 화면"> | <img src="docs/previews/stitch/photo-editor.png" width="230" alt="방문 기록 작성과 음식 사진 첨부"> | <img src="docs/previews/stitch/photo-preview.png" width="230" alt="첨부 사진 스와이프 전체보기 갤러리"> |

[지도 위치 지정](docs/previews/stitch/naver-location-picker.png) · [확인 대기(방문 후보)](docs/previews/stitch/04-candidate-list.png)

<sub>실제 시뮬레이터 촬영 화면입니다. 샘플 가게·메모·사진은 로컬 검증용 데이터이며, 검색 화면은 실행 중인 Spring Boot + PostgreSQL(MOIS) + NAVER API 실응답입니다.</sub>

---

## 기록하는 흐름

```text
검색어 입력 (200ms 실시간 디바운스 + 현재 위치)
        │
        ├──▶ MOIS 전국 공공데이터 89만 건 (/public-places, 10~33ms, 내 주변 거리순)
        └──▶ NAVER 지역검색 (/places, 임시 참고 전용 · 미저장)
                    ↓
공공데이터 후보 원탭 선택  또는  없는 가게 직접 등록 (지도 핀 지정)
                    ↓
누구랑 · 먹은 메뉴 · 음식 사진(16:10 / 1:1 커스텀 크롭 · EXIF 제거) · 메모 작성
                    ↓
SwiftData 로컬 저장 → 풀스크린 네이버 지도 핀 · 매거진 리스트 즉시 반영
```

- **지도 & 매거진 리스트 홈**: 풀스크린 네이버 지도(`.ignoresSafeArea()`) 위에 iOS 26+ Liquid Glass 헤더·플로팅 컨트롤을 띄우고, 리스트 모드에서는 대표 음식 사진 풀블리드 카드, `전체 / 방문한 곳 / 저장한 곳` 필터, `최근 방문순 / 방문 많은 순 / 이름순` 정렬을 제공합니다.
- **실시간 원스톱 검색·기록**: 타이핑 200ms 후 공공데이터와 네이버를 독립 조회해 공공 후보가 즉시 뜨며, 후보를 선택하면 바로 `누구랑 · 먹은 메뉴 · 사진 · 메모` 작성으로 이어져 지도에 핀까지 한 번에 등록됩니다.
- **음식 사진 & 커스텀 크롭**: 방문당 최대 4장 첨부. 16:10 / 1:1 핀치 줌·드래그 커스텀 크롭 시트를 제공하며, 백그라운드에서 리사이즈 및 EXIF GPS 메타데이터를 제거해 저장하고 `NSCache` 유한 캐시로 부드럽게 표시합니다.
- **20분 체류 자동 방문 감지 (옵트인)**: `CLVisit` 기반으로 20분~4시간 체류를 저전력 감지해 `확인 대기`에 쌓고, 한국 다층 상가 환경을 고려해 `/public-places/nearby`로 주변 상위 5개 후보를 제시합니다. 집·회사 무시 구역과 하루 3회 알림 한도를 지원합니다.

---

## 설계에서 신경 쓴 점

### 1. 네이버 약관 준수와 영구 저장 경계 분리

네이버 지역검색 API는 응답과 파생물의 영구 저장·캐싱을 제한합니다. FoodLog는 **네이버 검색 결과를 절대 DB나 SwiftData에 저장하지 않고** 화면 참고용 임시 조회(`Cache-Control: no-store`, ephemeral `URLSession`)로만 사용합니다. 지도에 영구 핀으로 보관하는 장소 데이터는 이용허락범위 제한이 없는 **행정안전부(MOIS) 공공데이터**와 **사용자가 직접 입력한 가게**로 엄격히 분리했습니다. ([검토 문서](docs/PLACE_PROVIDER_STORAGE_REVIEW.md))

### 2. 전국 89만 건 검색 10ms 응답 & 증분 좌표 보존

- PostgreSQL `pg_trgm` GIN 인덱스와 `V3` 좌표 부분 인덱스(`latitude, longitude`)를 조합하고, 현재 위치가 있으면 **3km → 15km → 60km → 전국** 순으로 링을 확장해 가까운 거리순으로 정렬합니다. 891,548행 실 DB에서 `성수 10ms`, `카페 10ms`, `국밥 33ms`, `스타벅스 7ms`, `/public-places/nearby`는 **5~10ms**에 응답합니다. ([ADR-0004](docs/decisions/0004-postgresql-pg-trgm.md), [ADR-0006](docs/decisions/0006-public-place-nearby-search.md))
- MOIS 증분 갱신 API(`--since`) 실검증에서 증분 응답의 좌표(`CRD_INFO_X/Y`)가 공백으로 내려오는 문제를 발견해, `ON CONFLICT` upsert 시 `COALESCE`로 기존 좌표를 보존하고 디렉터리 청크 수입을 단일 트랜잭션으로 묶어 부분 커밋을 방지했습니다.

### 3. 한국 상권과 배터리를 고려한 `CLVisit` 사후형 감지

`CLCircularRegion`/`CLMonitor`는 앱당 20개 제한이 있어 전국 식당 감지가 불가능합니다. 저전력 `CLVisit`으로 **20분~4시간 체류(`horizontalAccuracy ≤ 150m`)**만 로컬 `DwellEvent`로 수집하고, 같은 건물에 식당이 겹치는 한국 다층 상가 특성상 1곳을 임의 확정하지 않고 **반경 내 상위 5개 후보 + `식사 아님` + `이 위치 무시(집/회사)`**를 제공합니다. ([ADR-0008](docs/decisions/0008-auto-visit-dwell-detection.md))

### 4. 오프메인 이미지 처리와 안전한 마이그레이션

사진 디코딩·크롭·압축을 모두 백그라운드에서 처리하고 취소 시 상태 반영을 차단하며, `NSCache`(120건 / 48MB)로 메모리를 제한합니다. SwiftData는 `V1 → V2 → V3 → V4` 버전드 스키마와 lightweight migration으로 기존 기록을 보존합니다.

---

## 기술 구성

| 역할 | 사용 기술 |
|---|---|
| iOS UI | SwiftUI, iOS 26+ Liquid Glass (`GlassEffectContainer` · `.glassEffect`), 커스텀 `BrandCard` |
| 로컬 저장 | SwiftData (`FoodLogSchemaV1`~`V4`), EXIF 제거 JPEG 파일 저장소, `NSCache` |
| 지도 & 위치 | NAVER Maps SDK 3.24.1, CoreLocation (`CLVisit`, `CLCircularRegion`, `ForegroundMapLocation`) |
| 백엔드 | Java 21, Spring Boot 4.0.10, Spring JDBC, Flyway, PostgreSQL 17 (`pg_trgm`) |
| 공공데이터 | 행정안전부(MOIS) 전국 일반음식점·휴게음식점·제과점영업 (`EPSG:5174 → WGS84` 변환, 증분 갱신) |
| 검증 | XCTest (`FoodLogTests` 70건), JUnit (`./mvnw test` 18건), XCUITest 실서버 E2E |

```text
FoodLog/
├── FoodLog/                iOS 앱 (지도·매거진 리스트·실시간 검색·원스톱 편집·커스텀 크롭·자동 감지)
├── FoodLogTests/           iOS 단위·마이그레이션·크롭·정책 테스트 (70건)
├── FoodLogUITests/         시뮬레이터 UI 및 실서버 E2E 테스트
├── backend/spring/         Spring Boot 4 + PostgreSQL + Flyway 백엔드 (테스트 18건)
│   └── tools/              MOIS 전국·증분 수집 및 WGS84 정규화 스크립트
└── docs/
    ├── decisions/          아키텍처 의사결정 기록 (ADR 0001~0008)
    ├── previews/stitch/    시뮬레이터 UI 스크린샷
    └── mediator-log.md     개발·독립 검증 진행 기록
```

---

## 실행 방법

### 1. 백엔드 (PostgreSQL + Spring Boot)

```sh
cd backend/spring
docker compose up -d
# NAVER 지역검색 임시 참고 기능을 함께 쓰려면 환경변수 설정 (없어도 /public-places는 동작)
./mvnw spring-boot:run
```

- 기본 주소: `http://127.0.0.1:8787` (로컬 전용, `Cache-Control: no-store`)
- 실물 아이폰 LAN QA 시: `./mvnw spring-boot:run -Dspring-boot.run.arguments="--server.address=0.0.0.0 --foodlog.allow-lan=true"`
- 상세 API 명세와 MOIS 공공데이터 적재 방법은 [backend/spring/README.md](backend/spring/README.md)를 참고하세요.

### 2. iOS 앱

1. `FoodLog.xcodeproj`를 Xcode에서 열고 `FoodLog` scheme을 선택합니다.
2. Debug 시뮬레이터는 자동으로 `http://localhost:8787`에 연결됩니다(실물 아이폰 QA 시 `Info.plist`의 `FoodLogSearchBaseURL` 또는 scheme 환경변수 `FOODLOG_SEARCH_BASE_URL` 지정).
3. 실기기 실행 시 **Signing & Capabilities**에서 본인 Team과 고유 Bundle Identifier를 설정하고, 네이버 클라우드 Maps 콘솔에도 해당 Bundle ID를 등록하세요.

### 3. 테스트 실행

```sh
# 백엔드 (18 tests)
cd backend/spring && ./mvnw test

# iOS (70 tests)
xcodebuild test -scheme FoodLog -destination "platform=iOS Simulator,name=iPhone 18 Pro" -only-testing:FoodLogTests
```

---

## 참고 문서

- [백엔드 실행 및 API 명세](backend/spring/README.md)
- [장소 데이터 약관·저장 경계 검토](docs/PLACE_PROVIDER_STORAGE_REVIEW.md)
- [아키텍처 의사결정 기록 (ADR)](docs/decisions/README.md)
- [검증 요약 및 체크리스트](VALIDATION.md)
