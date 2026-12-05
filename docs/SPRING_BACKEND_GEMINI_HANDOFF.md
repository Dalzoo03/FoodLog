# Spring backend Gemini 검증 인계

작성일: 2026-12-03. 브랜치 `feature/codex-backend`. 구현은 `backend/spring/`. 사용자 요청에 따라 Codex는 테스트를 실행하지 않았으며 **main/test 소스 컴파일만 통과**했다. 아래는 검증 요청이며 통과 결과가 아니다.

## 실행 환경

Java 21, Maven Wrapper. Python 서버와 Spring은 둘 다 8787이므로 동시에 실행하지 않는다. 실제 NAVER 키는 필요하지 않으며 mock으로 검증하고 인증 값을 로그에 남기지 않는다.

```sh
cd backend/spring
export JAVA_HOME=/Library/Java/JavaVirtualMachines/jdk-21.jdk/Contents/Home
./mvnw test
```

준비된 `PlaceStoreTests`는 메모리 DB에서 재수입 snapshot 보존·stable source ID·폐업 필터·수입 rollback·unknown selection fields 거부·방문 삭제 순서·반쪽좌표 거부·NAVER 정규화를 검사한다. 생성된 context test도 별도 메모리 DB를 사용한다. 아직 실행하지 않았다.

## 추가 확인할 수용 기준

- 합성 카탈로그로 별도 임시 디렉터리/임시 DB에서 서버를 기동하고 종료·재시작 후 식당/방문 보존을 확인한다. 실사용 SwiftData/개인 DB를 사용하거나 삭제하지 않는다.
- 사용자 검색어로 `/public-places` 조회 → 선택 ID만 POST → `/restaurants`의 snapshot 좌표/출처 확인. 응답 형식과 기본 OPEN 필터, includeClosed=true, 지번주소 사용, null 좌표 처리 확인.
- 공공 선택 JSON에 name/주소/좌표를 끼워넣으면 400. 미등록 UUID 404. 원시 NAVER `/places`의 해시는 UUID/공공 카탈로그로 저장할 수 없어야 함.
- 동일 공공 ID 동시 POST 시 개인 식당은 하나. 원천 upsert 후 개인 이름·주소·좌표와 방문 메모는 유지. 부분 실패 수입 전체 rollback. 식당별 방문 FK와 방문 보유 식당 삭제409 확인.
- 직접 등록/수정과 방문 생성/수정/삭제, 200행 offset 페이지. 공공 식당 직접 수정409. SQL 문자열/퍼센트 검색어가 주입·전체 wildcard 검색을 만들지 않는지 확인.
- 문자열 null/공백/과도한 길이, 잘못된 enum·UUID·날짜·JSON, latitude만 존재·NaN/Infinity·잘못된 범위, null 수입 행, crs 누락/잘못된 CRS, 알 수 없는 JSON 필드의 응답/rollback 확인.
- Origin/Sec-Fetch-Site·비로컬 Host 거부403. JSON 아닌 쓰기415. body 64KiB 초과는 Content-Length 및 chunked 모두413. 정상 JSON body wrapper를 통해 controller에 도달하는지 확인. 모든 성공/오류 no-store 확인.
- NAVER 키 미설정503이어도 개인 DB 기능 작동. 400ms 이내 중복429, 외부429 보존, 나머지 외부 오류502. upstream timeout·1MB 초과·잘못된 응답이 비밀이나 검색 결과를 로그/DB에 남기지 않는지 확인.
- Python `/places` JSON 계약과 Swift `PlaceSearchResponse` 호환 확인. ephemeral ID가 실제 장소 식별자로 쓰이지 않는지 확인.
- Flyway 최초 migration과 재기동, 잘못된 로컬 파일 수입 시 시작 실패 및 기록/경로 미노출 확인.

## 범위와 미구현

로컬 단일 사용자 foundation이다. 인증/사용자별 권한·AWS·PostgreSQL·사진 업로드·SwiftData 동기화·UI 연결·실제 전국 수입·좌표 변환 파이프라인은 없다. 운영용 완료로 판단하면 안 된다. 카탈로그는 운영자가 검증한 WGS84 정규화 JSON만 받는다. 실제 원천의 관리번호 불변성·검색 적중률·CRS 정확도는 별도 데이터 검증이다.

Python 서버는 fallback으로 그대로 두었고 앱/UI/Xcode 파일은 변경하지 않았다. API 계약과 실행 방법은 `backend/spring/README.md`를 참고한다. 발견한 문제는 재현 요청/응답 및 수정 파일과 함께 보고하고 실제 비밀/사용자 기록은 포함하지 않는다.
