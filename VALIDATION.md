# FoodLog 구현·검증 기록

검증일: 2026-11-12 (Asia/Seoul). 상태: M0/M1 최소 구현, 미출시 개발 빌드.

## 구현 범위와 파일

- `FoodLog/Models.swift`: 가게·확정 방문·후보·지역 세션·알림 시도, v1 스키마와 migration 진입점.
- `FoodLog/DiaryStore.swift`, `CandidatePolicy.swift`: 단일 저장 경로, 입력 검증, 저장 실패 rollback, 멱등 확정, 세션/후보 수명과 알림 제한.
- `FoodLog/FoodLogApp.swift`, `GeofenceService.swift`, `NotificationCleanup.swift`: 시작 시 저장소와 delegate 구성, 지역 등록/해제/재대조, 초기 상태와 진입 구분, 후보 저장 후 알림 예약, 알림 탭 라우팅과 삭제된 ID 대안.
- `FoodLog/DiaryViews.swift`, `Editors.swift`, `DetectionView.swift`: 가게/방문 CRUD, 지도·좌표 입력, 확인 대기·가게 정정·지나감·나중에, 권한 상태와 Debug 모의 감지.
- `FoodLog.xcodeproj`, `Tools/generate_project.py`, `Info.plist`, `PrivacyInfo.xcprivacy`: 외부 패키지 없는 프로젝트와 권한 설명. 서명 Team은 지정하지 않음.
- `FoodLogTests/`, `FoodLogUITests/`: 저장·정책 통합 검사와 실행 UI 검사.

기존 기획 문서와 다른 앱은 수정하지 않았습니다. 기존 FoodLog 저장소가 없던 환경에 새 앱을 만들었으며, 사용자 데이터 삭제 또는 기존 데이터 마이그레이션은 수행하지 않았습니다.

## 환경

- Xcode 27.2, build 27B52, iOS SDK 27.2.
- 최소 배포 iOS 17.0, Swift 5 모드 + strict concurrency 검사. SDK의 Sendable key path 추론을 위해 InferSendableFromCaptures 사용.
- 실행 검사: iPhone 18 Pro 시뮬레이터 / iOS 27.2, UDID `4A2540C4-BE8B-4869-9FED-07A79E12D7B5`.
- 페어링된 iPhone 16 Pro를 발견했지만 설치·서명·실기기 실행은 하지 않았습니다.

## 실행 검증 결과

FoodLog 폴더에서 실행한 명령과 동일한 경로 기준입니다.

```sh
xcodebuild -project FoodLog.xcodeproj -scheme FoodLog \
  -destination 'platform=iOS Simulator,id=4A2540C4-BE8B-4869-9FED-07A79E12D7B5' \
  -derivedDataPath .build -parallel-testing-enabled NO test CODE_SIGNING_ALLOWED=NO
```

**TEST SUCCEEDED / exit 0.** 저장·정책 테스트 15개, UI 테스트 2개, 합계 17개 실패 0건.
결과 묶음: `.build/Logs/Test/Test-FoodLog-2026.11.12_23-34-28-+0900.xcresult`.

검사한 동작:

- 공백 가게명, 잘못된/누락/비유한 좌표, 좌표 없는 감지 설정 거부.
- 동일 ID 방문 저장/수정은 하나만 유지, 미래 날짜·긴 메모 거부.
- 알 수 없거나 비활성인 가게 이벤트 무시.
- 반복 진입 병합, 확정 전 방문 수 불변, 반복 확정 방문 하나 유지.
- 이탈 후 새 세션, stale 세션, pending 후보 유지, 후보 만료.
- 가게 정정 시 최초 제안 보존, 모의 감지 출처 표시.
- 삭제된 확정 방문을 후보 확정으로 다시 만들지 않음.
- 가게 삭제 시 해당 가게 데이터만 삭제.
- 조용한 시간·12h 쿨다운·하루 3회 제한·실패한 시도도 상한에 포함, 최근 수동 기록 알림만 생략.
- 디스크 저장소 재오픈 후 방문 ID·메모·후보 연결 보존.
- 저장 불가인 실제 SwiftData 저장소에서 실패를 전달하고 미저장 삽입 rollback 확인. 의도한 실패를 주입하므로 로그에 Cocoa 513 저장 거부가 나옵니다.
- UI에서 권한 없이 가게·메모 방문 저장, 앱 종료/재실행 후 조회.
- UI에서 모의 진입 → 후보 → 직접 확인 → 테스트 출처가 표시된 방문 저장.

```sh
xcodebuild -project FoodLog.xcodeproj -scheme FoodLog -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath .build-device \
  build CODE_SIGNING_ALLOWED=NO
```

**BUILD SUCCEEDED / exit 0.** iOS 기기용 Release 컴파일·링크 검사이며 설치 가능한 서명 빌드 또는 현장 테스트가 아닙니다. Info.plist 방향 설정을 최종 반영한 재빌드도 통과했습니다. plist·privacy manifest·pbxproj의 `plutil -lint` 검사 통과.

Swift 컴파일 경고는 정리했습니다. App Intents를 사용하지 않아 Xcode가 내는 metadata extraction skipped 경고가 남으며 해당 기능을 구현했다고 주장하지 않습니다.

실행 후 시뮬레이터 화면을 캡처하여 `docs/previews/diary.png`에서 목록·모의 표시·탭 표시를 육안 확인했습니다. 화면의 데이터는 UI 테스트가 생성한 샘플입니다. 접근성 전체 검증은 아닙니다.

## 별도 리뷰와 수정

독립된 읽기 전용 리뷰에서 두 문제를 찾았고, 각각 실패하는 회귀 테스트를 확인한 뒤 수정했습니다.

1. 알림 조회 중 새 후보가 만들어지면 과거 후보 목록으로 새 알림을 삭제할 수 있었음 → 시스템 조회가 끝난 뒤 유효 후보를 읽도록 변경. `testNotificationCleanupPreservesCandidateCreatedDuringSystemLookup` RED→GREEN.
2. 가게 좌표 변경 후 이전 물리 방문 세션이 남아 새 위치의 진입을 막을 수 있었음 → 좌표 변경 트랜잭션에서 물리 세션 종료, 모의 세션 보존. `testCoordinateChangeClosesPhysicalSessionWithoutTouchingSimulation` RED→GREEN.

새 기본 프로젝트라 Git 기준 커밋·기존 main 브랜치가 없으며 작업은 전용 `IOS/FoodLog`에 격리했습니다. Git 초기화·커밋·푸시는 하지 않았습니다.

## 요구사항·티켓의 실제 상태

- T-01: 환경 조사와 시뮬레이터/unsigned 기기 빌드 완료, 실기기 서명/실행 미완료.
- T-02: 단일 가게의 실제 Core Location delegate 경로와 진단 UI 구현, 현장 관측 미완료.
- T-04: 기본 스키마·트랜잭션·재오픈 검사 구현. 이전 버전 스토어 migration 실험은 아직 대상 없음.
- T-05: 가게·방문 CRUD 최소 구현, 자동 초안 저장 제외.
- T-07·08·09: 최소 후보·정책·알림·라우팅 구현. 실기기·콜드 스타트·20개 대상 관리 등은 미완료.
- F-01·03·07·08·09·10·11·12·18·19·20의 일부 기반을 구현했으며 해당 P0 전체 완료 표시가 아님.
- Q-01·02·03·08·10·11·14·15·16·22·24를 일부 자동 검사했지만 각 QA 항목의 모든 수용 기준을 통과한 것은 아님. 나머지는 계획 상태.

## 미검증·알려진 한계와 다음 단계

- **실제 위치 감지, 알림 전달/탭, 백그라운드 재실행, 강제 종료, 재부팅, 잠금 상태, 권한 철회, 정확한 위치 OFF는 미검증.** 서비스 등록 성공을 기능 보장으로 표기하지 않음.
- 직접 감시는 1곳·최대 반경 150m만 제공. 20곳 관리/우선순위/자동 교체는 후속 T-09 범위.
- iOS 17 런타임, VoiceOver·큰 글씨·다크 모드 전체 화면, 1,000개 방문, 디스크 가득 참 조건은 미검증. 저장 실패 주입은 디스크 부족 실험을 대체하지 않음.
- 사진·메뉴·동행·금액·검색·백업/복원·자동 초안 복구 미구현. 저장 버튼을 누르기 전 앱이 종료되면 입력이 복구되지 않음.
- 사용자가 감지를 꺼도 이미 저장된 후보는 확인 가능하게 보존하고 알림만 정리함. 앱 시작/복귀 시 정리 가능한 기회에 만료와 알림을 대조함.
- Release에는 모의 감지 버튼이 없음. Debug에서 만든 모의 기록은 출처가 표시된 채 남으며 필요하면 사용자가 삭제 가능.
- **다음 우선 작업:** 서명 Team 지정 후 실제 iPhone에서 T-02/Q-25 현장 경계 진입·이탈과 알림 탭·백그라운드 경로 확인. 이후 T-06 사진과 T-05 초안 복구, T-10 메뉴·동행 순으로 확장.

---

## 2026-11-26 UI 개선 검증

기록 홈·가게 목록·방문 후보·상세·입력·자동 감지 화면을 숲색과 회녹색 기반으로 통일했습니다. 날짜 스탬프, 메모 중심 기록 카드, 확인 대기 바로가기, 빈 상태 안내를 적용했습니다. 방문 기록의 연도를 유지하고, 큰 글씨에서는 장식용 날짜 스탬프와 아이콘을 숨깁니다. 다크 모드의 주요 버튼은 고정된 숲색 배경과 흰 글자로 구분합니다.

변경 파일: `FoodLogStyle.swift`, `DiaryViews.swift`, `Editors.swift`, `DetectionView.swift`, `FoodLogApp.swift`, 프로젝트 소스 참조, `DiaryUITests.swift`. 모델·저장소·감지 서비스·알림 정책·저장 데이터 구조는 변경하지 않았습니다.

### 최종 결과

- **전체 테스트 18개 통과: 저장/정책 15개 + UI 3개, 실패 0건.** 저장·재실행, 모의 후보 확정, 새로운 홈→후보 바로가기와 기록 연도 표시를 포함합니다.
- **unsigned iOS Release BUILD SUCCEEDED.** 실제 아이폰 설치/실행 결과는 아닙니다.
- 결과 묶음: `.build/UIRefresh-Verified-20261126.xcresult`.
- 원본 로그: `.build/ui-verified-tests.log`, `.build-device/ui-verified-build.log`.
- UI 테스트 첨부에서 실제 시뮬레이터 캡처 11장을 추출했습니다. 실제 시스템 appearance를 dark로 설정하고 추가 캡처 1장을 확인했습니다.
- 주요 텍스트/배경 색상 조합 계산 결과: 주요 버튼 8.69:1, 밝은/어두운 일반 배지 7.14:1 / 6.83:1, 밝은/어두운 후보 배지 5.70:1 / 7.61:1. 전체 접근성 인증을 의미하지 않습니다.

### 검증 경로와 환경 제한

작업 폴더에서 Xcode가 프로젝트를 여는 과정의 `NSFileCoordinator` 대기에 머물렀습니다. 앱 컴파일 오류에 도달한 상태는 아니었습니다. 시스템 서비스나 사용자 데이터를 초기화하지 않고, 앱/테스트/프로젝트 16개 파일을 임시 디렉터리에 복사해 SHA-256 동일성을 확인한 뒤 실행했습니다. 검증 후에도 동일성을 다시 확인했고 결과 묶음과 로그를 작업 폴더에 보관했습니다.

임시 복사본에서 실행한 명령:

```sh
xcodebuild -project FoodLog.xcodeproj -scheme FoodLog \
  -destination 'platform=iOS Simulator,id=8E3B2447-83B6-40E5-BA6C-AF7FB6519B61' \
  -derivedDataPath build -resultBundlePath UIRefresh-Verified.xcresult \
  -parallel-testing-enabled NO test CODE_SIGNING_ALLOWED=NO

xcodebuild -project FoodLog.xcodeproj -scheme FoodLog -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath build-device \
  build CODE_SIGNING_ALLOWED=NO
```

사용한 기기는 새로 만든 `FoodLog UI Final` / iPhone 18 Pro / iOS 27.2입니다. 테스트 가게와 기록은 이 별도 시뮬레이터에서만 추가했습니다. 기존 앱/실기기 데이터를 삭제하지 않았습니다. 기록 화면·후보 화면·큰 글씨 홈·실제 다크 모드 홈을 육안으로 확인했습니다. VoiceOver, 실기기 화면, iPad/가로 화면 전체 검증과 실제 위치 감지/알림 전달은 미실행입니다. 큰 글씨에서는 내용이 길어져 스크롤이 필요합니다.

### 화면 미리보기

사진은 실제 식사/가게 데이터가 아닌 UI 검증용 샘플 기록입니다.

- [기록 홈](docs/previews/ui-refresh/05-populated-diary.png)
- [방문 후보](docs/previews/ui-refresh/08-candidate-list.png)
- [입력 화면](docs/previews/ui-refresh/04-visit-editor.png)
- [큰 글씨](docs/previews/ui-refresh/11-large-text-diary.png)
- [실제 다크 모드](docs/previews/ui-refresh/12-dark-diary.png)

독립 리뷰에서 연도 누락과 어두운 모드의 주요 버튼 대비를 점검·보완했습니다. 기존 저장/삭제/방문 확정 흐름은 유지합니다. App Intents 미사용에 따른 metadata extraction skipped 도구 경고와 의도적으로 저장 실패를 주입하는 테스트 로그는 기존 검증과 동일합니다.

---

## 2026-11-26 MapKit 지도 홈 구현

### 변경한 동작

첫 탭은 지도로 시작하며 ‘지도 / 리스트’로 전환합니다. 확정된 방문을 가게 ID로 모아 한 가게에 핀/리스트 행 하나를 표시합니다. 최근 방문일 내림차순으로 정렬하고, 후보만 있거나 저장만 한 가게는 방문 목록에 포함하지 않습니다. 좌표 없는 방문 가게는 리스트에 남기며 지도 하단에서 해당 목록으로 이동할 수 있습니다.

핀과 리스트 행은 같은 가게 상세 바텀시트를 엽니다. medium/large 크기, 닫기, 가게 수정, 최근 메모·방문 횟수·지난 방문일, 기존 방문 이력과 추가/수정/삭제 흐름을 제공합니다. 위치를 나중에 지정하면 지도의 핀에 반영합니다. 모의 기록은 목록·지도 핀·상세에서 구분합니다.

현재 위치는 별도 전경 CLLocationManager의 `requestLocation()`으로 한 번 가져옵니다. 이전에 권한이 있으면 첫 진입에 한 번 시도하고, 권한이 없으면 버튼을 눌렀을 때만 앱 사용 중 권한을 요청합니다. 항상 권한 요청이나 이동 경로 저장은 추가하지 않았습니다. MapKit의 실시간 UserAnnotation 대신 마지막 확인 좌표로 고정 마커를 그려 별도 연속 추적을 켜지 않습니다. 현재 위치 권한이 없어도 저장된 지도/리스트를 사용합니다.

### 변경 파일

- 추가: `FoodLog/VisitedPlaces.swift`, `ForegroundMapLocation.swift`, `VisitedPlacesHome.swift`, `FoodLogTests/VisitedPlacesTests.swift`.
- 수정: `DiaryViews.swift`의 홈 연결/상세 최근 메모와 모의 표시, `Info.plist`의 앱 사용 중 위치 설명, 프로젝트 소스 참조, 기존 UI 테스트, README/작업 기록.
- 기존 SwiftData 스키마·저장소·지오펜싱/알림 정책은 변경하지 않았으며, 기존 데이터를 삭제하거나 migration하지 않았습니다. API 키·서버·새 외부 패키지는 필요하지 않습니다.

### 최종 검증

**TEST SUCCEEDED / exit 0: 24개, 실패 0건.**

- 기존 저장·정책 15개.
- 가게별 그룹화, 최근 방문 정렬, 동명 가게 구분, pending/미방문 제외, 좌표 누락/범위/NaN 처리, 모의 기록 출처, 삭제된 가게 제외, 한 핀·근거리 핀의 지도 범위와 떨어진 핀 포함 범위 등 6개.
- UI 3개: 기본 지도 → 핀 → 상세 시트 → 반복 방문 추가 → 지도/리스트 한 가게 유지; 좌표 없는 방문 저장/재실행/좌표 추가; 모의 후보 직접 확정과 지도/리스트의 모의 표시. 확인 대기 바로가기와 큰 글씨 화면 캡처도 포함.

**Unsigned iOS Release BUILD SUCCEEDED / exit 0.** 실제 기기 설치·서명·GPS 필드 테스트 결과가 아닙니다.

프로젝트 경로의 파일 조정 대기 이력을 고려해 동일한 20개 앱·테스트·프로젝트 파일을 임시 복사본에서 검사했고 SHA-256 일치를 확인했습니다. 원본 위치의 저장 데이터는 변경하지 않았습니다. 임시 복사본에서 실행한 명령:

```sh
xcodebuild -project FoodLog.xcodeproj -scheme FoodLog \
  -destination 'platform=iOS Simulator,id=96478BCD-F7A6-4B37-86B6-B408CED5A32B' \
  -derivedDataPath build -resultBundlePath MapHome-Final.xcresult \
  -parallel-testing-enabled NO test CODE_SIGNING_ALLOWED=NO

xcodebuild -project FoodLog.xcodeproj -scheme FoodLog -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath build-device \
  build CODE_SIGNING_ALLOWED=NO
```

결과 묶음: `.build/MapHome-Verified-20261126.xcresult`.
로그: `.build/map-verified-tests.log`, `.build-device/map-verified-build.log`.

독립 리뷰에서 지도의 모의 출처 누락과 UserAnnotation의 별도 위치 추적 가능성을 발견해 수정했습니다. 시뮬레이터 런너 시작 중 한 번 발생한 Mach -308 오류는 부팅 완료 후 다시 실행해 구분했고 최종 성공 결과에 포함하지 않습니다. 초기 시트 UI 테스트의 중복 버튼 선택은 상세 목록으로 범위를 지정해 수정했습니다. 지도 범위 테스트와 모의 핀 표시는 실패를 확인한 뒤 통과했습니다.

### 시각·위치 검증과 한계

새로 만든 `FoodLog Map QA` / iPhone 18 Pro / iOS 27.2에서 실행했습니다. 반복 실행 과정의 샘플 기록을 보존했으며 모두 검증용 이름/좌표입니다. 지도·상세 시트·최근 방문순 리스트를 육안 확인했습니다.

추가로 이 시뮬레이터의 해당 앱에만 앱 사용 중 위치 권한을 부여하고 가상 좌표 `37.5730,126.9795`를 넣어 중심 이동과 마지막 위치 마커를 확인했습니다. 이어 실제 dark appearance와 권한 철회 후 위치 마커 제거/지도 유지 화면을 캡처했습니다. 검증 후 가상 위치와 테스트용 권한 설정을 해제했습니다. 이는 실제 사용자 위치·네이티브 권한 팝업·GPS 정확도/에너지 검증이 아닙니다.

- [지도 홈](docs/previews/map-home/01-map-home.png)
- [핀 상세 바텀시트](docs/previews/map-home/02-pin-bottom-sheet.png)
- [최근 방문순 리스트](docs/previews/map-home/03-recent-place-list.png)
- [큰 글씨 지도](docs/previews/map-home/05-large-text-map.png)
- [가상 현재 위치](docs/previews/map-home/06-current-location-simulated.png)
- [다크 모드](docs/previews/map-home/07-dark-map.png)
- [권한 철회 후 지도](docs/previews/map-home/08-location-revoked.png)

남은 제한: 실제 iPhone의 권한 요청·반복 위치 요청·측위 실패/정확도/배터리, VoiceOver, iPad/가로 화면과 대용량 성능은 미검증입니다. 지도 바탕은 네트워크/Apple 지도 가용성의 영향을 받습니다. 같은 좌표의 가게 핀이 겹치면 리스트에서 각각 선택할 수 있으며 자동 군집화는 아직 없습니다. 테스트 샘플 중 같은 좌표가 있어 캡처의 방문 가게 수와 눈에 보이는 핀 수가 다를 수 있습니다. 사진·메뉴·백업/복원 등 이전 미구현 범위는 그대로입니다.


## 2026-11-28 최적화·회귀 점검

기존 데이터와 v1 스키마를 유지하면서 지도 집계, 겹친 핀 선택, 큰 글씨 UI, 방문 정정 연결, 시간대 표시, 위치 권한/취소, 지역 식별자와 알림 오류 처리 문제를 수정했습니다.

단위·저장소 통합 테스트 34개 통과. UI 고유 시나리오 5개는 전체 실행과 보강 후 재검증을 합쳐 통과했습니다. 전체 실행의 삭제 시트 닫힘 타이밍 assertion 실패와 해당 검사 보강·재통과 내역을 포함한 결과는 [품질 점검 보고서](docs/QUALITY_PASS_2026-11-28.md)에 기록했습니다. 마지막 숫자 핀 표시 변경 후 지도/리스트·큰 글씨 UI 검사를 다시 통과했습니다.

10,000 방문 / 100 가게 집계의 최종 10회 평균은 33ms, 최초 기준 실행은 59ms였습니다. 호스트 부하에 따른 변동이 있고 실제 기기의 프레임률·배터리 측정은 아닙니다. 기기 대상 unsigned Release 빌드도 성공했습니다. 실기기 감지·알림 전달·서명·배포는 수행하지 않았습니다.

최종 빌드는 원본과 파일 내용이 일치하는 임시 복사본에서 확인했고, 결과 묶음·로그·소스 해시는 `.build/quality-pass-20261128/`에 보관했습니다. 이번 변경은 로컬 `codex/foodlog-quality-20261128` 브랜치이며 GitHub push와 AWS 리소스 생성은 진행하지 않았습니다.


## 2026-11-28 네이버 지도 연결

홈 지도와 위치 선택 지도를 공식 SDK 3.24.1로 교체하고 Maps Client ID를 연결했습니다. 실제 네이버 타일 표시, 단위 테스트 34개, 고유 UI 시나리오 7개(전체 실행과 위치 접근성 보강 후 재검증 합산), unsigned Release 빌드, 테스트 러너 밖의 단독 실행을 확인했습니다. 전체 UI 실행의 접근성 assertion 1건 실패와 수정·재검증을 포함한 상세 근거는 [네이버 지도 검증 기록](docs/NAVER_MAP_VALIDATION.md)에 있습니다. 아직 실기기 검증·서명·배포·음식점 검색은 완료하지 않았습니다.
