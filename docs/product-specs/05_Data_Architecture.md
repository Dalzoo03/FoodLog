# 데이터·기술 설계서

## 기술 기본안

Swift + SwiftUI + SwiftData, 최소 iOS 17 제안
Core Location / UserNotifications / PhotosUI
P1 OCR은 Vision·VisionKit, 위젯은 WidgetKit·App Intents
기록·검색·백업은 로컬 우선, 장소 검색은 외부 공급자 adapter
AI는 별도 feature flag와 가용성 확인 후 추가
Foundation Models의 기능은 OS·SDK·모델 경로에 따라 확인하고, 클라우드 경로를 온디바이스라고 표시하지 않음

## 책임 분리

View → 화면 상태·입력 → UseCase → Repository / Platform Service

| 구성 | 책임 |
|---|---|
| VisitRepository | 확정 방문·메뉴·동행 저장·조회 |
| CandidateRepository | 후보·세션·확정 연결의 멱등 처리 |
| RestaurantRepository | 가게·장소 ID·좌표·메뉴 사전 |
| GeofenceService | 지역 등록·해제·상태 대조·이벤트 전달 |
| CandidatePolicy | 중복·쿨다운·알림 적격 판단, 순수 로직 |
| NotificationService | 권한·예약·취소·탭 라우팅 |
| MediaStore | 가져오기·축소·썸네일·참조 정리 |
| BackupService | 버전 포함 export/import·검증·충돌 처리 |
| PlaceSearchProvider | 외부 장소 검색 결과를 앱 DTO로 변환 |
| Clock / IDGenerator | 시간·식별자 주입으로 정책 테스트 |

단순 View마다 불필요한 ViewModel·UseCase를 기계적으로 추가하지 않음
UI는 MainActor, 모델 저장은 한 actor 또는 명확한 context 경계로 직렬화
SwiftData 모델 객체를 actor 사이로 직접 넘기지 않고 ID·값 타입 DTO 사용
무거운 사진 처리·OCR·압축은 메인 스레드 밖에서 수행

## 엔터티 사전

| 엔터티 | 주요 필드 | 설명 |
|---|---|---|
| Restaurant | id(UUID), name, branchName?, address?, latitude?, longitude?, provider?, externalPlaceID?, createdAt, updatedAt | 장소 이름만으로 동일성 판단 금지 |
| Visit | id, restaurantID, visitedAt, visitTimeZoneID, createdAt, updatedAt, totalAmount?, currencyCode, memo?, revisitIntent?, source | 확정 기록만 보관 |
| Menu | id, restaurantID, displayName, normalizedName, isArchived | 가게별 메뉴 사전 |
| VisitMenu | id, visitID, menuID?, nameSnapshot, rating?, repeatPreference?, sortOrder | 방문 당시 메뉴명 보존 |
| Companion | id, displayName, normalizedName | 개인 태그, 연락처·계정 관계 아님 |
| VisitCompanion | visitID, companionID | 방문과 동행의 다대다 연결 |
| MediaAttachment | id, visitID 또는 draftID, relativePath, thumbnailPath, sortOrder, importedAt | 앱 보관 파일 참조 |
| VisitCandidate | id, proposedRestaurantID, selectedRestaurantID?, detectedAt, lastDetectedAt, status, confirmedVisitID?, sessionID, updatedAt | 확정 기록과 분리 |
| RegionSession | id, restaurantID, enteredAt, exitedAt?, state, updatedAt | 한 방문 후보 구간 관리 |
| GeofencePreference | restaurantID, desiredEnabled, isPinned, radius, lastAlertRequestedAt? | 사용자 희망 설정 |
| GeofenceRuntimeState | restaurantID, regionID, state, reason?, reconciledAt | 실제 감시·대기·실패 상태 |
| NotificationAttempt | id, candidateID, requestID, restaurantID, reservedAt, localDateKey, timeZoneID, status, errorCode? | 일일 요청 상한·쿨다운·예약 결과 추적 |
| VisitDraft | id, payload, sourceCandidateID?, updatedAt | 작성 중 데이터, 확정 통계 제외 |
| AppSettings | schemaVersion, policyVersion, notificationCap, quietHours, lastExportAt? | 앱 전역 설정 |

DTO와 실제 @Model 관계 문법은 별도 구현 단계에서 결정
위 표의 ID 관계는 논리 스키마이며 구현 완료된 SwiftData 코드가 아님
모든 엔터티는 앱 UUID 사용, 외부 장소 ID를 기본키로 사용하지 않음
각 기록의 source는 manual / geofence / receipt / widget / photoImport
수정한다고 원래 생성 출처를 덮어쓰지 않음

## 관계와 삭제

Restaurant 1:N Visit, Restaurant 1:N Menu
Visit 1:N VisitMenu, Visit N:M Companion, Visit 1:N MediaAttachment
Candidate 0..1:1 확정 Visit
삭제 시 SwiftData cascade만으로 디스크 파일 삭제를 해결했다고 가정하지 않음
파일 참조 수 확인 후 미디어 정리, orphan 파일은 다음 maintenance 기회에 제거
가게 삭제 시 감지 등록 해제·알림 취소·후보 처리까지 use case에서 수행
사진은 Visit와 Draft 중 한 소유자에만 연결하거나 명시적인 소유권 전이 수행

## 사진 저장

PhotosPicker로 선택한 파일을 앱 관리 디렉터리로 복사 [SRC-04]
PHAsset ID만 저장해 원본에 의존하는 설계 제외
긴 변 2048px 보관본·썸네일 생성 제안, 사진별 크기·방향·메모리 검증 후 조정
원본 무손실 보관은 v1 제품 약속에 포함하지 않음
메타데이터 위치는 기본적으로 보관본에서 제거, 날짜는 사용자 확인된 방문 필드로 저장
임시 가져오기 파일 → 검증·변환 → 최종 경로 이동 → DB 연결 순서
DB 실패 시 임시 파일 정리, 최종 파일이 남은 경우 정리 대상 표시
사진은 iCloud 다운로드가 필요해 가져오기에 실패할 수 있으므로 항목별 재시도 제공

## 시간·검색·집계

Date는 절대 시각, visitTimeZoneID는 기록 당시 로컬 날짜 해석용
캘린더는 방문 시간대 기준 날짜를 기본으로 제안, 기기 시간대 변경 시 의미 유지
알림 일일 상한은 현재 기기 날짜 기준이며 정책은 별도 Clock 사용
문자열 검색은 앞뒤 공백·대소문자·유니코드 정규화 적용
한국어 초성·오타 검색은 P1, 의미 검색은 P2
가게 방문 횟수는 확정 Visit 수, 메뉴 평균은 rating != nil인 행만 계산
소량 데이터는 조회 집계, 병목이 확인되면 캐시·인덱스 도입

## 백업 포맷과 복원

사용자 파일명: FoodLog_Backup_YYYYMMDD.zip
manifest.json: formatVersion, exportID, exportedAt, appVersion, entityCounts, fileChecksums
records.json: 확정 가게·방문·메뉴·동행·연결·사진 메타데이터
media/: 앱 보관본과 필요한 썸네일
포함 안 함: 감지 이력·후보·세션·알림 상태·권한·임시 작성본·진단 로그
v1 내보내기 아카이브는 암호화하지 않음을 안내, 저장·공유 위치는 사용자 선택

복원은 임시 staging 디렉터리에서 포맷·ID·참조 무결성·파일 크기·해시 검증
절대 경로·상위 경로 탈출·심볼릭 링크·압축 폭탄 방지
허용 formatVersion만 처리, 더 최신 포맷은 안내하고 원본 데이터 유지
기본 병합: 같은 UUID의 동일 내용은 skip, 충돌은 현재 기기 기록 유지하고 건수 안내
새 UUID의 논리적 중복은 미리보기에서 경고하되 이름만으로 병합 금지
쓰기 실패 시 기존 DB·사진을 보존하도록 transaction·파일 journal 설계
복원 미리보기에서 자동 감지 중지를 안내, 성공 후 기존 감시·알림도 해제하고 전체 자동 감지 OFF
실패한 복원은 기존 감지 설정을 유지, 성공 후 사용자가 가게별로 다시 활성화
백업은 장기 데이터 보호 수단이며 클라우드 자동 동기화와 다름

## 마이그레이션·확장

첫 저장 스키마부터 버전 선언, 기존 샘플 데이터로 migration 검증
새 필드는 기본값·optional·변환 규칙과 함께 추가
마이그레이션 오류 시 store 삭제·자동 초기화 금지
CloudKit은 후속 단계에서 관계 optional·고유성 제약 등 호환성을 검토 [SRC-05]
로컬에서 UUID 충돌 방지를 위한 규칙과 앱 수준 중복 복원 정책을 분리
자동 동기화와 다중 사용자 공유를 같은 작업으로 취급하지 않음

## 권장 폴더

```text
FoodLog/
  App/                  # 앱 시작, dependency 구성, 라우팅
  Domain/               # 값 타입, enum, 정책
  Data/                 # SwiftData 모델, repository, migration
  Services/             # 위치, 알림, 미디어, 백업, 장소 검색
  Features/
    Timeline/
    Entry/
    Candidates/
    Restaurants/
    Search/
    Settings/
  Shared/               # 공통 UI, formatter
FoodLogTests/
FoodLogUITests/
```
