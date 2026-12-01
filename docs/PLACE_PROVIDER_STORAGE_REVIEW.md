# FoodLog 장소 데이터의 장기 보관·지도 표시 검토

확인일: 2026-12-01 (Asia/Seoul). 공식 약관·제품 문서·공공데이터 제공 페이지 기준. 이 문서는 제공자의 공개 조건을 비교한 기술 의사결정 자료이며 개별 계약에 대한 법률 판단은 아니다.

## 검토하는 사용 방식

음식점을 검색해 하나를 선택하고, 이름·주소·좌표 또는 제공자 장소 ID를 자체 서버에 장기 보관한다. 저장한 장소는 NAVER Maps에 핀으로 표시한다. 사용자가 직접 작성한 메모와 직접 촬영한 사진은 별도 기록으로 보관한다. API가 필드를 반환한다는 사실과 그 필드를 영구 저장할 수 있다는 허가는 구분한다.

## 비교 결과

| 제공원 | 이름·주소·좌표 장기 보관 | ID 보관 | NAVER 지도 표시 | 판단 |
|---|---|---|---|---|
| NAVER API HUB 지역 검색 | 검색 약관의 저장·캐시·DB 구축 제한 | 공식 응답에 안정적 장소 ID 확인 안 됨 | 같은 제공자의 지도라도 검색 저장권은 별도 | 전체 흐름에 부적합 |
| Kakao Local | 사용자 선택 건도 이름·주소·좌표 저장 불허라는 공식 답변 | ID/URL은 카카오맵 링크용 보관 가능 | 실시간 표시 허용과 영구 저장은 구분 | 저장 후 핀 재표시 요구에 부적합 |
| Google Places API | 이름·주소 저장 금지, 좌표는 최대 연속 30일 임시 캐시 예외 | Place ID는 기한 없이 보관 가능 | Places 콘텐츠와 비 Google 지도 결합 금지 | 요구하는 전체 흐름에 부적합 |
| Google Places UI Kit | 이름·주소 영구 저장은 여전히 제한, 좌표는 30일 캐시 예외 | Google ID 보관 예외에 따라 ID 중심 설계 검토 | 서비스별 약관16.1에서 비 Google 지도 허용 | ID+조회 구성의 조건부 후보. SDK UI/출처·호출 비용·국내 품질 확인 필요 |
| Foursquare OS Places 데이터셋 | Apache 2.0에 따라 장기 복제·보관 가능 | fsq_place_id 제공, merge 변경 처리 필요 | 라이선스에 특정 지도 제한 없음 | 조건에 맞는 유력 후보. 국내 품질 미측정 |
| 행정안전부 일반음식점 공공데이터 | 제공 페이지가 ‘이용허락범위 제한 없음’으로 표시 | 행정 인허가 식별자와 소비자 장소 ID를 구분해야 함 | 확인한 제공 페이지에 특정 지도 제한 없음 | 장기 보관용 후보. 실제 스키마·좌표·범위 확인 필요 |

## Google Places: ID 예외가 전체 장소 레코드 저장 허가는 아니다

[Google Maps Platform 약관](https://cloud.google.com/maps-platform/terms#3.-license.) §3.2.3(a) No Scraping은 콘텐츠의 외부 이용을 위한 저장 등을 제한하며, 사업체 이름·주소를 복사해 저장하는 행위를 구체적 예로 든다. §3.2.3(b) No Caching은 서비스별 약관의 예외를 제외한 캐싱을 제한한다. 이름·주소를 한 번 선택한 뒤 사용자의 일기 레코드에 붙인다는 이유로 영구 보관이 허용되는 예외는 확인되지 않았다.

[서비스별 약관](https://cloud.google.com/maps-platform/terms/maps-service-terms) §15.3 Caching은 Places 위도·경도에 대해 최대 연속 30일 캐싱을 허용한 뒤 삭제하도록 한다. 따라서 좌표를 영구 기록으로 유지할 수 있다는 근거가 되지 않는다. [Places API 정책](https://developers.google.com/maps/documentation/places/web-service/policies)도 캐싱·보관 제한을 안내한다.

반면 [Place IDs 가이드](https://developers.google.com/maps/documentation/places/web-service/place-id)는 “You can therefore store place ID values indefinitely.”라고 명시한다. 서비스별 약관 §3 Google ID Caching도 ID 보관 예외를 둔다. ID 자체는 오래 보관할 수 있지만 변경·폐기 가능성이 있어 가이드는 12개월이 지난 ID 갱신을 권고한다. 이후 조회한 이름·주소·좌표까지 ID와 같은 보관 예외를 받는 것은 아니다.

서비스별 약관 §15.2 No Use With Non-Google Maps는 Places 콘텐츠를 비 Google 지도와 함께 이용하는 것을 금지한다. §15.1의 지도 없이 이용할 수 있다는 허용은 NAVER 지도에 해당 데이터를 표시할 수 있다는 뜻이 아니다. 저장된 ID를 재조회해서 얻은 좌표로 NAVER 지도 핀을 만드는 흐름도 이 조건을 해결하지 못한다. [공식 서비스별 약관](https://cloud.google.com/maps-platform/terms/maps-service-terms).

직접 작성한 메모나 직접 촬영한 사진은 Google이 공급한 Places 콘텐츠와 출처가 다르므로, 위 Places 캐싱 조항의 대상과 구분할 수 있다. 이는 조항의 적용 대상에 대한 해석이며 ‘개인 일기이므로 장소 데이터도 저장 가능’이라는 명시적 예외가 아니다. Places 기반 장소 핀에는 지도 결합 조건이 계속 적용된다. [Google 약관](https://cloud.google.com/maps-platform/terms), [Places 정책](https://developers.google.com/maps/documentation/places/web-service/policies).

## 공공데이터 후보: 행정안전부 일반음식점

공공데이터포털의 [행정안전부 일반음식점 API](https://www.data.go.kr/data/15154916/openapi.do)와 [전국일반음식점표준데이터](https://www.data.go.kr/data/15096283/standard.do)는 비용을 무료, 이용허락범위를 ‘제한 없음’으로 표시한다. 검색 API의 임시 결과를 저장하는 대신, 이용이 허락된 음식점 등록 데이터를 자체 검색·장소 레코드의 원천으로 삼는 후보이다. 확인한 제공 페이지에서 Google과 같은 특정 지도 제공자 결합 금지는 발견하지 못했다. 다만 이는 NAVER와의 모든 계약 조건까지 대신 검토했다는 뜻은 아니다.

API 설명은 일반음식점 등록·영업 상태 자료와 EPSG:5174 좌표계를 안내하고, 매일 갱신하되 이틀 전 기준 자료가 반영된다고 설명한다. 소비자 장소 검색 서비스와는 목적이 달라 휴·폐업 상태, 중복 인허가, 상호 표기, 카페 등 다른 업종 포함 여부를 확인해야 한다. EPSG:5174 좌표를 그대로 위경도로 사용해서는 안 된다. 실제 다운로드·API 스키마에서 좌표 필드와 좌표 누락률, 안정적인 원천 식별자, 레코드 갱신·폐업 처리 규칙을 확인한 뒤 채택해야 한다. 이 조사에서는 표본 데이터를 내려받거나 실제 API를 호출하지 않았다. [공식 API 설명](https://www.data.go.kr/data/15154916/openapi.do), [표준데이터 설명](https://www.data.go.kr/data/15096283/standard.do).

공공데이터포털 [이용정책](https://www.data.go.kr/ugs/selectPortalPolicyView.do)은 제3자 권리가 포함된 경우 해당 권리자의 허락이 필요함을 안내한다. 제공 페이지의 ‘제한 없음’ 표시는 장기 이용 후보로 삼을 근거지만, 실제 제공물의 별도 고지·출처 조건은 받아서 확인해야 한다. 본 조사에서 해당 데이터셋의 별도 CC 라이선스나 상세한 지도 표시 조항은 확인하지 못했다.

## Foursquare OS Places: 공개 데이터셋 후보

[Foursquare OS Places](https://opensource.foursquare.com/os-places/)는 유료 Places API와 별개의 무료 다운로드 데이터셋이다. [공식 NOTICE](https://opensource.foursquare.com/places-notice-txt)는 Apache License 2.0 적용을 명시한다. [Apache 2.0](https://www.apache.org/licenses/LICENSE-2.0) §2는 영구적·전 세계적·무상 복제 및 공개 표시 권리를 부여하고, §4는 재배포 시 라이선스 사본과 관련 고지 보존 등의 조건을 둔다. 공식 NOTICE는 Foursquare 출처 표시와 NOTICE.txt 전체 내용 포함, 변경 데이터에 대한 고지를 요구한다. 확인한 라이선스와 NOTICE에는 특정 지도 제공자와의 결합 제한이 없다. 따라서 필요한 고지를 지키면서 레코드를 자체 보관하고 NAVER 지도에 표시하는 근거가 있는 후보이다. NAVER 지도 자체의 조건은 별도로 준수해야 한다.

[공식 스키마](https://docs.foursquare.com/data-products/docs/places-os-data-schema)는 fsq_place_id, name, address, latitude, longitude 필드를 정의하고 좌표를 WGS84 십진도라고 명시한다. 장소 ID는 고유 식별자이지만 불변 보장은 아니다. delta 스키마에 merge와 살아남는 ID로의 redirect가 있으므로 자체 ID와 원천 ID를 구분하고 병합을 처리해야 한다.

홈페이지의 200개 이상 국가·지역 제공 주장은 한국 음식점의 완전성·정확도를 증명하지 않는다. [공식 릴리스 노트](https://docs.foursquare.com/data-products/docs/fsq-os-places-release-notes)의 2026년 11월 설명에서도 한국 음식점 품질을 보장하는 근거는 확인하지 못했다. 국내 품질은 미측정이며, 출시 전 실제 관심 지역의 상호·주소·좌표·폐업 정보를 표본 검증해야 한다. 현재 접근 안내에 따르면 Places Portal 계정과 access token으로 다운로드한다. 이 조사에서 가입·토큰 발급·데이터 다운로드는 하지 않았다.

## NAVER API HUB 지역 검색

[NCP 공식 약관 개정 공지](https://www.ncloud.com/support/notice/all/2243)는 2026-09-20 시행 검색 특약 2.3에서 데이터와 파생물의 복사·저장·캐싱을 제한하고, 2.4에서 목적별 임시 캐시만 예외로 둔다. 기기 캐시는 24시간 또는 새 질의까지 중 짧은 기간, 서버 이력 목적 캐시는 최대21일 등이다. 개인 다이어리의 선택 가게를 이름·주소·좌표와 함께 영구 저장하는 예외는 확인하지 못했다. [공식 FAQ](https://developers.naver.com/products/intro/faq/faq.md)도 별도 저장·재가공을 원칙적으로 허용하지 않는다고 안내하나, 이는 구 Developers 안내이므로 API HUB의 최신 계약을 대신하는 근거로 삼지 않는다.

이전에 인용한 2026-10-07 PDF는 검색 색인에서 Search1.3/1.4 문구를 확인했지만, Aside 원문 열기는404였다. 따라서 이 보고서는 그 PDF를 직접 접근 검증된 최신 약관이라고 표시하지 않고, 작동하는 공식 개정 공지의 2.3/2.4를 별도 근거로 사용한다. FoodLog 계정에 실제 적용되는 최신 약관과 별도 계약/승인은 제공자에게 확인해야 한다. [현재 지역 검색 응답 문서](https://api.ncloud-docs.com/docs/naver-api-hub-search-local)에는 안정적인 장소 ID 필드가 없다.

## Kakao Local

공식 DevTalk의 [사용자 선택 기반 개인 일정 저장 문의](https://devtalk.kakao.com/t/api/152683)에서 카카오 표시 C.L의 2026-11-11 답변은 사용자가 직접 선택한 결과라도 장소명·주소·좌표·카테고리 저장 후 재사용을 허용하지 않는다고 설명한다. ID와 장소 URL은 카카오맵의 해당 장소 연결용으로 보관 가능하고, 독자 메모·방문 날짜는 응답과 분리하도록 안내한다. 세션 내 메모리 유지는 가능하지만 주기적 재조회로 장기 보관이 허용되는 의미는 아니라고 명시한다.

[2026-10-28 DB 저장 문의 답변](https://devtalk.kakao.com/t/api-db/152427)은 장소 ID만으로 최신 이름·주소·좌표를 조회하는 공개 API가 없다고 답한다. [2026-05-08 단일 장소 문의](https://devtalk.kakao.com/t/local-api/149619) 역시 ID/URL과 나머지 응답 필드를 구별하며, 독자 보유 좌표의 카카오 지도 표시는 가능하다고 안내한다. [타사 지도 조합 문의](https://devtalk.kakao.com/t/local-api/151190)는 다른 지도 API와의 조합 자체를 제한하지 않으나 데이터 저장 조건은 별개라고 안내한다.

통합 [서비스 약관](https://developers.kakao.com/terms/latest/ko/site-terms)과 [운영정책](https://developers.kakao.com/terms/latest/ko/site-policies)의 일반 캐시 규정을 영구 보관 허가로 확대 해석하지 않는다. 이 결론은 앱별 별도 계약 승인 대신, FoodLog와 유사한 흐름에 대한 공식 공개 답변에 근거한다.

## 중요한 예외: Google Places UI Kit

일반 Places API와 Places UI Kit는 동일한 지도 결합 조건이 아니다. [현재 서비스별 약관](https://cloud.google.com/maps-platform/terms/maps-service-terms) §16.1은 UI Kit를 비 Google 지도와 함께 사용할 수 있다고 명시하며 일반 금지보다 우선한다. §16.2는 위경도 캐시 최대30일, §16.3–16.4는 계속 적용되는 캐시·반출 제한과 Google 표시/출처를 유지하도록 한다. ID 예외는 일반 서비스 약관 A.3 및 [ID 보관 정책](https://developers.google.com/maps/documentation/places/web-service/policies)에 근거해 검토하되, 이 예외가 장소 이름·주소 영구 저장까지 허용하지는 않는다.

[iOS Places UI Kit 개요](https://developers.google.com/maps/documentation/places/ios-sdk/places-ui-kit-overview)는 검색·자동완성·상세·마커 컴포넌트를 제공한다. [상세 컴포넌트](https://developers.google.com/maps/documentation/places/ios-sdk/place-details-ui-kit)는 SwiftUI View이며 Place ID로 다시 불러올 수 있다. [Place Markers](https://developers.google.com/maps/documentation/places/ios-sdk/place-markers-ui-kit)는 ID를 입력해 마커와 현재 좌표를 얻는 예제를 제공하고, 탭 시 관련 상세 컴포넌트/Lightbox를 열어 출처·문제 신고 경로를 제공해야 한다고 명시한다. 컴포넌트를 숨겨 API처럼 정보만 추출하거나 Google 표기를 제거하는 구조를 제안하는 것이 아니다.

따라서 ‘사용자 방문·사진 + providerPlaceID만 장기 저장 → UI Kit로 현재 정보를 조회·표시 → 네이버 지도와 결합’은 검토할 가치가 있는 구성이다. 이것은 공개 조건을 종합한 설계 판단이며, FoodLog의 구체적인 구현 승인이나 국내 검색 품질을 검증했다는 뜻은 아니다. 재조회 때 비용이 발생하고 오프라인에서 업체 정보가 보장되지 않는다. 원래의 자유로운 커스텀 UI와 구별해 Google UI 컴포넌트를 통합해야 한다. 검색/마커/상세 각각의 실제 단가·호출량 및 한국 데이터 품질은 아직 측정하지 않았다.

## 구현 결정에 필요한 최소 조건

장기 보관을 원하면 해당 이름·주소·좌표의 보관과 원하는 지도 표시를 모두 허용하는 원천을 선택해야 한다. Google Place ID 저장 예외만으로는 NAVER 핀 요구를 충족하지 않는다. Foursquare OS Places와 공공데이터 방식은 장기 보관용 검토 후보지만, 실제 국내 음식점 범위·좌표 품질과 고지 조건을 확인하기 전에는 즉시 대체 가능하다고 확정하지 않는다. 개인 메모·사진과 원천 장소 정보는 출처와 보관 조건을 각각 관리하는 것이 좋다.

## FoodLog에 대한 권고

- 이름·주소·좌표를 자체 식당 DB로 영구 보관하려면 공공 인허가 데이터 또는 Foursquare OS Places처럼 보관권이 있는 원천을 쓴다. 그 원천에서 직접 검색해야 하며, 네이버 결과를 저장한 뒤 출처만 공공데이터라고 바꾸는 우회는 제안하지 않는다.
- ‘ID만 저장하고 새로 조회’ 방향을 유지하려면 Google Places UI Kit가 추가 후보다. 일반 Google Places API를 네이버 지도와 섞는 구현으로 대체하면 안 된다.
- 국내 음식점 중심 자체 DB에는 행안부 데이터를 우선 후보로, 외부 UI/계속 조회 비용을 수용할 경우 UI Kit를 대안으로 둔다. 일반음식점 외 휴게음식점/카페 데이터 범위도 별도로 확보해야 한다.
- 이번 조사는 공식 문서 검토뿐이다. 앱 코드 변경, 제공자 문의 발송, 유료 서비스 신청, 데이터셋 다운로드/API 실호출, 앱 QA는 하지 않았다.
