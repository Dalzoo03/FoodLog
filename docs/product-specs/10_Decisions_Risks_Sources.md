# 결정 기록·위험·참고 근거

## 결정 기록

| ID | 결정 | 이유 | 재검토 조건 |
|---|---|---|---|
| D-01 | 자동 지오펜싱을 P0에 포함 | 사용자가 원하는 제품 핵심 | 실기기 품질과 제품 약속 조정 |
| D-02 | 후보와 확정 방문 분리 | 통과·다른 매장 오탐으로 데이터 오염 방지 | 유지 |
| D-03 | 등록 가게 대상부터 시작 | 감시 수·정확도·장소 데이터 범위 통제 | 첫 방문 수요와 필드 결과 |
| D-04 | 앱 내부 사진 보관 | 사진첩 원본 변경에도 기록 유지 | 용량·백업 비용 |
| D-05 | 로컬 우선·계정 없음 | 초기 운영·개인정보 범위 최소화 | 기기 간 사용·공유 수요 |
| D-06 | iOS 17 기본 제안 | 기존 초안 계승, 고급 AI와 분리 | 최신 SDK·지원 비용 확인 |
| D-07 | Core Location 직접 처리 | 후보 저장·세션·알림 정책 제어 | 단순 알림 경로와 비교 실험 |
| D-08 | 사진·메뉴는 선택 입력 | 기록 부담 감소 | 데이터 부족으로 가치 검증 실패 |
| D-09 | 백업·복원은 공개 출시 필수 | 장기 기록의 이동·보존 | 유지 |
| D-10 | OCR·AI는 후속 실험 | 정확도·가용성·입력 시간 검증 필요 | 핵심 사용 안정화 |

## 아직 확정하지 않은 항목

앱 최종 이름·상표·아이콘·bundle identifier
장소 검색 공급자·키 관리 방식·이용 조건·예상 비용
최소 지원 OS·실제 보유 테스트 기기 범위
150m 반경·12시간 쿨다운·하루 3건·조용한 시간의 현장 적합성
후보 14일·로컬 진단 30일 정리의 사용자 수요
첫 버전 정확한 디자인 토큰·최종 화면 시안
고급 AI를 사용할 OS·기기·모델·추론 경로
결제·가격·유료 기능·공개 출시일

미결이지만 독립 개발을 막지 않는 항목은 제안 기본값으로 진행
외부 서비스 계약·비용·심사와 관련한 미결은 해당 연동 확정 전에 해소

## 위험 목록

| ID | 위험 | 영향 | 대응·확인 |
|---|---|---|---|
| R-01 | 인접 가게 오탐 | 신뢰·알림 피로 | 후보 정정, 빈도 상한, 상권별 필드 테스트 |
| R-02 | 진입·이탈 지연·누락 | 자동 기록 누락 | 확인 대기·직접 입력, 시스템 단계 로그 |
| R-03 | 20개 감시 제한 | 대상 일부 미감지 | 활성·대기 구분, 고정·교체 정책 |
| R-04 | 권한 거부·철회 | 감지 제한 | 목적 시점 요청·상태 안내·수동 대안 |
| R-05 | 사진·DB 불일치 | 기록 손실·용량 누적 | staging·journal·orphan 정리·복원 테스트 |
| R-06 | 후보·방문 중복 | 통계 오염 | 세션·멱등 확정·직렬 저장 |
| R-07 | 장소 API 조건·비용 | 운영·기능 지속성 | 공급자 adapter·조건 검토·수동 등록 |
| R-08 | 데이터 축적 전 가치 부족 | 첫 사용 이탈 | 최소 기록·지난 주문 경험, 사진 초안 확장 |
| R-09 | AI 잘못된 메뉴·가게 | 허위 기록 | 후보 제안·수정·확정 분리 |
| R-10 | 동기화·공유 범위 확대 | 충돌·운영 부담 | 별도 PRD·접근 제어·데이터 정책 |

## 기존 문서 대비 변경

지오펜싱 핵심 유지, 출시 후로 미루지 않고 실기기 검증을 앞당김
원탭 기록 표현을 원탭 진입·짧은 확인으로 구체화
사진 첨부를 마지막 단계에서 첫 구현 범위로 이동
PHAsset ID 단독 보관 대신 앱 내부 보관본
확정 방문과 자동 감지 후보·세션 모델 분리
가게·메뉴·동행의 식별자 및 스냅샷 설계 추가
블랙리스트는 초기 제외, 방문별 재방문 의사는 선택 입력
백업·복원·실패 정책·출시 기준 추가
현재 제품 범위는 새 음식점 추천보다 기록·기억 재사용에 집중

## 근거와 확인 범위

기준일 2026-10-17
이번 재개 시 Apple 지역 모니터링 아카이브와 SRC-08 포럼 본문 재확인
일부 현재 문서는 JavaScript 렌더링으로 본문 확인이 제한되어 최신 SDK 검증 항목으로 유지
원본: 사용자 제공 ‘음식점 다이어리 앱 기획 초안.md’와 ‘맛집 다이어리 앱 레퍼런스.html’
레퍼런스의 개별 경쟁 앱 기능·출시일·서비스 종료 주장은 이 패키지에서 전수 재검증하지 않음
‘경쟁사가 하지 않으므로 미개척 시장’이라는 결론은 채택하지 않음
공식 문서 링크는 기술 판단 근거, 실행 검증의 대체가 아님

| ID | 공식 자료 | 적용 |
|---|---|---|
| SRC-01 | [Apple: Region Monitoring and iBeacon](https://developer.apple.com/library/archive/documentation/UserExperience/Conceptual/LocationAwarenessPG/RegionMonitoring/RegionMonitoring.html) | 지역 수 제한·등록 시 내부 상태·경계 완충·백그라운드 설명, 구문서는 최신 SDK와 교차 확인 |
| SRC-02 | [Apple: Choosing the Location Services Authorization to Request](https://developer.apple.com/documentation/bundleresources/choosing-the-location-services-authorization-to-request) | 위치 권한 선택 |
| SRC-03 | [Apple: UNLocationNotificationTrigger](https://developer.apple.com/documentation/usernotifications/unlocationnotificationtrigger) | 시스템 위치 알림 경로의 권한 차이 |
| SRC-04 | [Apple: Bringing Photos picker to your SwiftUI app](https://developer.apple.com/documentation/photokit/bringing-photos-picker-to-your-swiftui-app) | 선택 파일 가져오기·앱 디렉터리 복사 |
| SRC-05 | [Apple: Syncing model data across a person’s devices](https://developer.apple.com/documentation/swiftdata/syncing-model-data-across-a-persons-devices) | 후속 CloudKit 호환성 |
| SRC-06 | [Kakao: 로컬 API 개발 가이드](https://developers.kakao.com/docs/ko/local/dev-guide) | 장소 검색 공급자 후보, 도입 확정 아님 |
| SRC-07 | [Apple: Monitoring geographic regions](https://developer.apple.com/documentation/corelocation/monitoring-the-user-s-proximity-to-geographic-regions) | 현재 지역 모니터링 문서, 구현 시 재확인 |
| SRC-08 | [Apple Developer Forums: Reliable region monitoring](https://developer.apple.com/forums/thread/818908) | 강제 종료 관련 Apple 엔지니어 설명, 보편적 전달 보장 아님 |
| SRC-09 | [Apple: startMonitoring(for:)](https://developer.apple.com/documentation/corelocation/cllocationmanager/startmonitoring(for:)) | 네트워크와 이벤트 시의성 관련 제약 |

알림 상한·보관 기간·사진 제한·성능 예산·일정은 이 문서의 설계 제안
기술 API의 플랫폼 지원·폐기·권한 변화는 구현 시 설치 SDK 및 최신 공식 문서로 확인
