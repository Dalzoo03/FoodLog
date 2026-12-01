# FoodLog 네이버 지도 전환 방향

확인일: 2026-11-28. 국내 음식점 중심 서비스에 맞춰 지도 공급자를 네이버 지도로 전환한다는 사용자 요청을 기준으로 작성했다.

## 출시 전에도 시험할 수 있다

네이버 지도 SDK의 인증 준비는 앱스토어 출시와 별개다. 네이버 클라우드 콘솔의 현재 Maps 서비스에서 애플리케이션을 등록하고 Dynamic Map을 선택한 뒤 개발 앱의 iOS Bundle ID를 등록한다. 발급받은 Maps Client ID를 SDK에 연결하면 개발 빌드로 시험할 수 있다. 현재 FoodLog의 Bundle ID는 `com.example.FoodLog`다. 추후 식별자를 바꾸면 콘솔 등록도 맞춰야 한다.

앱 출시 여부 때문에 기다릴 필요는 없다. 사용자가 FoodLog-Dev 애플리케이션을 등록하고 Maps Client ID를 제공해 Info.plist에 연결했다. 이 문서를 작성하며 계정 생성, 콘솔 설정 변경, 유료 서비스 신청은 하지 않았다.

## 1차: 지도 표시 교체

- 공식 Swift Package Manager 저장소 `https://github.com/navermaps/SPM-NMapsMap` 사용. 확인 당시 공식 manifest는 SDK 3.24.1을 가리킨다. 설치 시 버전과 바이너리 다운로드·라이선스를 다시 확인하고 고정한다.
- `NMFMapView`를 SwiftUI `UIViewRepresentable`로 감싸 홈 지도와 가게 위치 선택 지도를 교체한다.
- 현재 위치·전체 가게 보기·방문한 가게 핀·동일 좌표 가게 선택·상세 바텀 시트 동작을 유지한다.
- 현재 `VisitedPlaces.swift`의 `MKCoordinateRegion` 계산은 공급자와 무관한 좌표 범위로 옮긴다. 날짜 변경선 회귀 검증을 보존하고 네이버 카메라 경계와 패딩 변환을 확인한다.
- 현재 위치 요청 및 백그라운드 방문 후보 감지는 기존 CoreLocation 경로를 사용한다. 지도 SDK의 위치 추적을 중복으로 켜지 않는다.
- 저장된 가게·방문 데이터와 위경도는 그대로 사용한다. 데이터 초기화나 SwiftData 스키마 변경은 필요하지 않다.
- 네이버 로고·출처 표시를 가리지 않도록 하단 컨트롤과 시트의 여백을 확인한다.
- 인증·네트워크 실패 시 기록을 잃지 않고 리스트에서 열 수 있도록 한다. 인증 성공과 실제 지도 표시를 확인하기 전 전환 완료로 보고하지 않는다.

현재 SDK 안내의 설정 키는 `NMFNcpKeyId`다. 이전 AI NAVER API용 인증과 혼동하지 않는다. 지도용 Client ID와 검색용 Secret을 구분하고, 검색용 Secret은 앱이나 Git에 넣지 않는다.

## 2차: 음식점 검색 → 선택 → 기록

지도에 보이는 POI를 앱에서 검색할 수 있는 API로 간주하지 않는다. 네이버 Developers의 지역 검색 API는 Maps SDK와 별도 인증을 사용한다. 검색 결과에서 가게명·주소·좌표를 선택해 저장하는 흐름을 따로 구현한다.

현재 지역 검색 문서는 결과 최대 5개, `start` 최대 1을 명시한다. 주변 반경 검색이나 자유로운 페이지 탐색이 가능한 검색으로 설계하지 않는다. 검색 비밀 키는 향후 백엔드에 두고 앱은 백엔드를 호출한다. 이 단계에서 AWS 배포 연습을 연결할 수 있다. 검색 결과의 저장·표시 조건은 구현 시 이용약관을 함께 확인한다.

지역 검색의 좌표는 현재 WGS84이며 오래된 KATECH 예제를 그대로 사용하지 않는다. 공식 변경 공지의 좌표 예시와 검증용 테스트로 단위 변환을 확인한다. 지도 표시 교체 단계에서는 기존 저장 좌표를 재변환하지 않는다.

## 검증할 항목

실제 인증/지도 표시, 홈·위치 선택 화면, 겹친 핀의 개별 선택, 지도/리스트 동일 기록, 시트에서 방문 추가·수정·삭제, 현재 위치 권한 거부/철회/허용, 지도 수동 조작 중 늦은 위치 응답, 다크 모드·큰 글씨·작은 화면, 기존 저장소 재실행, 로고/출처 노출을 확인한다. SDK 다운로드·링크·Release 빌드와 외부 SDK의 개인정보 관련 설정도 확인한다.

## 요금과 진행 상태

개발 중에도 네이버 클라우드의 사용량·무료 제공량 조건은 적용된다. 무료 제공 범위는 대표 계정 등 자격 조건이 있으므로 무조건 무료라고 가정하지 않는다. 가입·신청 전에 현재 콘솔과 공식 요금표를 확인한다. SDK 사용량을 사용자 수·지도 제스처 수와 임의로 동일시하지 않는다.

현재 상태: 공식 SDK 3.24.1 설치, 홈 지도와 위치 선택 지도 교체 및 실제 네이버 지도 타일 표시를 확인했다. 지도 타입 경계 계산은 회귀 테스트 보존을 위해 MapKit의 지역 값 타입만 사용하며 Apple 지도 화면은 사용하지 않는다. 이전 MapKit 품질 개선 검증 결과를 네이버 지도 검증 결과로 재사용하지 않는다.

## 공식 근거

- [iOS SDK 시작하기: 인증, 애플리케이션 등록, Bundle ID](https://navermaps.github.io/ios-map-sdk/guide-ko/1.html)
- [공식 SPM 패키지](https://github.com/navermaps/SPM-NMapsMap)
- [공식 SDK 변경 내역](https://github.com/navermaps/ios-map-sdk/blob/master/CHANGELOG.md)
- [Maps 요금표](https://www.ncloud.com/product/applicationService/maps#pricing)
- [네이버 지역 검색 API](https://developers.naver.com/docs/serviceapi/search/local/local.md)
- [지역 검색 좌표계 변경 공지](https://developers.naver.com/notice/article/12567)
