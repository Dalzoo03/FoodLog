# Spring backend foundation implementation plan

**Goal:** Spring에서 NAVER 임시 검색과 독립 공공장소·개인 기록 저장을 제공한다.
**Architecture:** Java 21, Spring Boot 4.0.10 (Initializr 제공 버전), Maven Wrapper, JDBC, Flyway, 파일 H2. 단일 사용자 loopback 개발 서버이며 사용자 인증·공개 배포·기기 동기화는 범위 밖이다.
**Spec:** 이 대화의 승인 범위와 docs/PUBLIC_PLACE_DATA_REVIEW.md.

사용자가 구현을 바로 요청했고 테스트를 Gemini에 맡겼으므로 별도 승인 대기/TDD 실행 없이 구현한다. writing-plans 및 executing-plans 원칙을 적용하되 테스트 실행·독립 검증은 인계한다.

## Boundaries
- backend/spring/만 앱 구현. Python 서버·Swift/UI·Xcode 프로젝트 보존.
- 기존 GET /places 응답 {places:[id,name,address,category,latitude,longitude,link]} 유지, 결과 미보관.
- 공공 카탈로그 수입은 운영자가 지정한 로컬 정규화 JSON 파일만 사용. HTTP에서 임의 공급자 응답을 수입하지 않는다.
- 좌표는 WGS84 명시, 유한 범위·쌍 존재 검증. 원본 TM 좌표 자동 추정 금지. 변환·전국 다운로드는 후속 데이터 파이프라인 작업.
- 공공 장소 저장 요청은 ID만 받는다. 서버 카탈로그에서 snapshot을 복사한다. 직접 입력은 별도 API.
- 리뷰는 방문 메모로 저장. 사진·로그인·AWS·SwiftData migration/sync는 이번 범위 밖.

## Tasks
- [x] Maven Wrapper / Spring application / Flyway migration, localhost:8787, body/host/browser 경계 설정.
- [x] NAVER 서버 중계: 환경변수 키, 8초 timeout, 최대5개, 응답 정규화, 무저장, 비밀 없는 오류, burst 제한.
- [x] 공공 카탈로그: source+district+management ID 기반 ID, transactional upsert, 검색·상태·누락좌표 표시. 기본 정상 영업 검색, 과거 데이터 조회 opt-in.
- [x] 내 식당: 공공 레코드 선택/직접 등록, snapshot·출처 분리, 목록/상세/삭제. 방문: 날짜·메모 CRUD, 식당 FK.
- [x] API/정규화 JSON 예제와 Gemini 검증 인계. compile만 수행하고 테스트는 실행하지 않는다.

## Review focus / Gemini
- 공공 저장 요청에 name/latitude 등 추가 필드를 보내도 저장값을 덮어쓸 수 없어야 한다(unknown fields 거부).
- 잘못된 좌표·반쪽좌표·빈 입력·과도한 body·잘못된 날짜는 400/413, 비밀/DB 내용 노출 금지.
- 원천 재수입은 카탈로그만 갱신하고 기존 개인 snapshot/방문을 바꾸지 않는다. 잘못된 수입은 전체 rollback.
- NAVER 미설정·오류에서도 카탈로그/개인기록 API는 작동. NAVER 응답은 DB/로그에 남지 않는다.
- 재시작 보존, 동시 공공 가게 중복 저장, 외부 Host/Origin 거부, 삭제 FK 동작을 검증.

## Implementation record
- Initializr parent version 4.0.10.RELEASE was not published under that name; Maven Central metadata confirmed 4.0.10 and the parent was corrected.
- main 9 files/test 2 files compiled successfully using Java21 and `-DskipTests test-compile`; tests/server runtime deliberately not executed.
- Public selection is serialized per source row; individual snapshots are not refreshed from catalog. Restaurant deletion with existing visits returns409. Manual records may have no location.
- Source transform not guessed: importer consumes normalized EPSG:4326 file only. Sample data is synthetic. Actual data preparation remains separate.
