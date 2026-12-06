# FoodLog · 음식점 다이어리

> 내가 다녀온 맛집과 가고 싶은 곳을 **지도·리스트·사진·메모**로 차곡차곡 남기는 iOS 음식점 다이어리 앱입니다.

![Platform](https://img.shields.io/badge/Platform-iOS%2017%2B-3F5E36?style=flat-square)
![Framework](https://img.shields.io/badge/UI-SwiftUI%20%2B%20SwiftData-5A7D4E?style=flat-square)
![Map](https://img.shields.io/badge/Map-NAVER%20Maps%20SDK%203.24.1-03C75A?style=flat-square)
![Stage](https://img.shields.io/badge/Build-Dev%20%2B%20Local%20Backend-80500F?style=flat-square)

> **안내**: 개인 음식점 다이어리와 방문 자동 감지를 검증하는 **개발 빌드**입니다(로컬 Spring 백엔드 연동). 백업 기능이 없으므로 유일한 원본 기록 보관용으로 사용하지 마세요.

---

## 화면 미리보기

올리브(`#3F5E36`) · 크림(`#FCF9F2`) · 세이지(`#E1EAD9`) 팔레트와 다크 모드, Dynamic Type(큰 글씨)을 지원합니다.

### 핵심 흐름 · 지도 · 바텀시트 · 리스트 · 확인 대기

<table>
  <tr>
    <td align="center" width="25%">
      <img src="docs/previews/stitch/01-map-home.png" width="210" alt="지도 홈 화면" /><br />
      <sub><b>지도 홈</b><br />방문/저장 핀 구분 · 플로팅 컨트롤</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/previews/stitch/02-pin-bottom-sheet.png" width="210" alt="핀 상세 바텀시트" /><br />
      <sub><b>핀 상세 바텀시트</b><br />방문 이력 · 최근 메모 · 빠른 기록</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/previews/stitch/03-recent-place-list.png" width="210" alt="리스트 보기" /><br />
      <sub><b>리스트 보기</b><br />검색 · 방문/저장 필터 · 정렬</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/previews/stitch/04-candidate-list.png" width="210" alt="방문 후보 목록" /><br />
      <sub><b>확인 대기(방문 후보)</b><br />자동·모의 감지 후보 검토</sub>
    </td>
  </tr>
</table>

### 위치 지정 · 사진 첨부 & 갤러리 · 실제 API 검색

<table>
  <tr>
    <td align="center" width="25%">
      <img src="docs/previews/stitch/naver-location-picker.png" width="210" alt="지도에서 위치 지정" /><br />
      <sub><b>지도 위치 지정</b><br />현재 위치 이동 · 핀으로 좌표 선택</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/previews/stitch/photo-editor.png" width="210" alt="방문 기록 및 사진 첨부" /><br />
      <sub><b>방문 기록 & 사진 첨부</b><br />최대 4장 · 위치 메타데이터 제외</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/previews/stitch/photo-preview.png" width="210" alt="첨부 사진 전체보기" /><br />
      <sub><b>사진 전체보기</b><br />스와이프 페이지 갤러리</sub>
    </td>
    <td align="center" width="25%">
      <img src="docs/previews/stitch/place-search-live.png" width="210" alt="실제 API 음식점 검색" /><br />
      <sub><b>실제 API 음식점 검색</b><br />공공데이터(MOIS) 후보 · 네이버 참고 결과</sub>
    </td>
  </tr>
</table>

<sub>미리보기의 가게·메모·사진은 시뮬레이터 검증용 샘플 데이터입니다. 음식점 검색 화면은 로컬 Spring 백엔드에 실제로 연결해 캡처했습니다.</sub>

---

## 주요 기능

- **네이버 지도 & 리스트 홈**
  - 네이버 지도 SDK 3.24.1 기반 홈 화면. 같은 가게를 여러 번 방문해도 핀·목록 행은 하나로 묶이며, 방문한 가게(`fork.knife`)와 방문 전 저장 가게(`bookmark.fill`)를 시각적으로 구분합니다.
  - 리스트 모드에서 가게 이름·주소·메모 검색, `전체` / `방문한 곳` / `저장한 곳` 필터, `최근 방문순` / `방문 많은 순` / `이름순` 정렬을 제공합니다.
  - 좌표가 없는 가게도 방문 기록을 남길 수 있으며, 상세 화면에서 지도나 좌표 입력으로 나중에 위치를 추가할 수 있습니다.
  - `현재 위치`는 앱 사용 중 권한으로 한 번 확인하며, 권한을 거절해도 저장된 가게 지도·리스트를 그대로 사용할 수 있습니다. `전체 가게`로 저장된 핀 전체 범위로 돌아갑니다.
- **가게·방문 기록 & 음식 사진**
  - 가게 이름만으로 등록할 수 있고 주소로 지점을 구분합니다. 가게·방문 수정/삭제 시 확인 다이얼로그를 제공하며, 검색 가능한 가게 선택 시트를 지원합니다.
  - 방문 기록마다 최대 **4장**의 사진을 첨부할 수 있습니다. 용량을 줄여 기기 내에 저장하고 원본 촬영 위치 정보(EXIF GPS)는 제거합니다. 스와이프 전체보기 갤러리를 제공하며, 리스트 카드에는 사진이 있는 가장 최근 방문의 첫 사진을 대표 썸네일로 보여 줍니다.
- **방문 자동 감지 실험 & 확인 대기**
  - 선택한 **1개 가게**를 대상으로 지오펜싱 진입/이탈을 실험하고, 감지된 방문은 자동 확정하지 않고 `확인 대기` 후보로 보관해 사용자가 직접 확인·수정·제외할 수 있습니다.
  - Debug 빌드에서는 위치 권한 없이 `자동 감지 → 개발용 모의 감지`로 후보 생성·확정 흐름을 시험할 수 있습니다(모의 기록 표시, 알림 미발송, Release 빌드 제외).
- **음식점 검색 (로컬 Spring 백엔드 연동)**
  - 전국 행정안전부(MOIS) 공공데이터 가게를 저장 가능한 후보로, 네이버 검색 결과를 임시 참고용으로 함께 보여 줍니다. 외부 조회 정보와 사용자가 직접 작성한 개인 기록은 분리해 보관합니다.

---

## 실행 방법

1. `FoodLog.xcodeproj`를 Xcode에서 열고 `FoodLog` scheme을 선택합니다.
2. 지도용 NAVER Cloud Maps Client ID(`NMFNcpKeyId`)는 `FoodLog/Info.plist`에 설정하며, 등록된 iOS Bundle ID와 일치해야 합니다(Client Secret은 앱에 사용하지 않습니다).
3. 시뮬레이터에서는 위치·알림 권한 없이도 가게 등록·방문 기록·사진 첨부를 바로 사용할 수 있습니다.
4. 실제 기기 실행 시 **Signing & Capabilities**에서 본인의 Team과 고유 Bundle Identifier를 지정하세요(현재 개발용 식별자 `com.example.FoodLog`, Team 미지정).

### 음식점 검색 서버 (선택)

```sh
cd backend/spring
docker compose up -d   # PostgreSQL 17 + pg_trgm
./mvnw spring-boot:run # http://127.0.0.1:8787
```

Debug 시뮬레이터의 `가게 검색·등록`에서 조회합니다. MOIS 카탈로그 수입, 네이버 검색 키(`NAVER_SEARCH_CLIENT_ID`/`NAVER_SEARCH_CLIENT_SECRET`) 설정과 엔드포인트는 [backend/spring/README.md](backend/spring/README.md)를 참고하세요.

---

## 검증 및 테스트

```sh
xcodebuild -project FoodLog.xcodeproj -scheme FoodLog \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  -parallel-testing-enabled NO test CODE_SIGNING_ALLOWED=NO
```

- 동명 시뮬레이터가 있으면 `id=<UDID>`로 대상을 지정하세요.
- 단위 테스트는 메모리/임시 저장소를 사용해 기존 데이터를 건드리지 않습니다.
- 새 Swift 파일을 추가한 뒤 프로젝트 참조를 갱신하려면 `python3 Tools/generate_project.py`를 실행합니다(서명 설정 후에는 Xcode에서 직접 파일 참조를 추가하세요).

---

<details>
<summary><b>자동 감지 실험 흐름 및 알림 정책 보기</b></summary>

1. 가게를 등록하고 지도 또는 위도·경도로 좌표를 지정합니다.
2. `자동 감지` 탭에서 감시할 가게 **1곳**을 선택합니다(다른 가게를 선택하면 기존 감시 해제).
3. 위치 권한을 `앱 사용 중` → `항상` 순서로 요청하고, 정확한 위치와 알림 권한 상태를 확인합니다.
4. 시스템 등록 성공과 실제 경계 감지는 다르며, 등록 당시 이미 구역 안에 있는 경우 후보를 만들지 않습니다. 실제 이동 후 진입·이탈 수신 여부를 진단 화면에서 확인합니다.
5. `진입 이벤트 → 후보 저장 → 알림 정책 → 알림 탭 → 후보 확인 → 방문 저장` 순으로 동작합니다.

**알림 및 세션 정책**
- 알림 제한: 가게별 **12시간** 간격 · 로컬 날짜 하루 최대 **3건** · **22:00~08:00** 제외 · 최근 **2시간** 내 직접 기록한 방문이 있으면 중복 알림 생략
- 예약 시도를 먼저 저장하며, 실패·결과 미확인도 일일 상한에 포함됩니다. 알림 권한이 꺼져 있어도 후보는 `확인 대기`에 남습니다.
- 동일 세션·대기 후보는 중복 생성하지 않습니다. 이탈이 없으면 **12시간** 후 세션을 stale 처리하고, 후보는 **14일** 후 만료합니다.
- 원래 제안된 가게와 사용자가 최종 선택한 가게를 별도 보관하며, 확인 전 후보는 확정 방문 수에 포함하지 않습니다.

</details>

---

## 현재 구현 범위와 후속 작업

| 구분 | 항목 |
| --- | --- |
| **구현됨** | 네이버 지도/리스트 홈, 방문/저장 핀 구분, 검색·필터·정렬, 가게·방문 CRUD, 방문 사진 최대 4장(압축·EXIF 위치 제거·갤러리), 지도 좌표 선택, 단일 가게 지오펜싱 실험 & 확인 대기, Debug 모의 감지, 리스트 대표 사진 썸네일, Spring Boot + PostgreSQL 공공데이터(MOIS 전국) 검색 백엔드, 다크 모드 & Dynamic Type |
| **후속 작업** | 메뉴·동행인·지출 금액·카테고리, 월별 캘린더, 작성 중 초안 복구, 여러 가게 동시 감지, iCloud 백업/복원, 서버 동기화·AWS 배포, 실기기 현장 이동·콜드 스타트 알림·VoiceOver 최종 검증 |

---

## 문서 안내

| 문서 | 설명 |
| --- | --- |
| [기획·개발 마스터 명세](docs/product-specs/00_README.md) | 제품 PRD, 기능·UX·지오펜싱·데이터 아키텍처 기준 문서 |
| [Stitch UI 반영 및 리뷰](docs/STITCH_UI_REVIEW.md) | Stitch 디자인 토큰 적용 내역과 기능 차이 정리 |
| [방문 사진 저장과 검증](docs/VISIT_PHOTOS.md) | 사진 압축·메타데이터 제거·저장소 정책 및 테스트 기록 |
| [네이버 지도 전환 안내](docs/NAVER_MAP_MIGRATION.md) · [검증 기록](docs/NAVER_MAP_VALIDATION.md) | MapKit → 네이버 지도 SDK 전환 및 화면 검증 |
| [Spring 백엔드](backend/spring/README.md) · [기술 결정 기록](docs/decisions/README.md) | Spring Boot + PostgreSQL 백엔드 실행·MOIS 카탈로그 수입·API, 결정 근거 |
| [음식점 검색 설계](docs/PLACE_SEARCH_DRAFT.md) · [외부 데이터 보관 검토](docs/PLACE_PROVIDER_STORAGE_REVIEW.md) | 외부 검색 정보와 개인 기록 분리 설계 및 약관 검토 |
| [품질 점검 보고서](docs/QUALITY_PASS_2026-11-28.md) · [VALIDATION.md](VALIDATION.md) | 품질 개선 내역과 상세 검증 로그 |
