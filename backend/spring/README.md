# FoodLog Spring backend foundation

Java 21 · Spring Boot 4.0.10 · Maven Wrapper · JDBC · Flyway · PostgreSQL 17 + pg_trgm (Docker). 결정 근거: [docs/decisions](../../docs/decisions/README.md).
레거시 Python 검색 중계를 대체한 로컬 단일 사용자 백엔드다. Python과 같은 포트 8787을 사용하므로 둘 중 하나만 실행한다. iOS 검색 화면은 `/public-places`(공공데이터 후보)와 `/places`(네이버 임시 참고)를 함께 사용한다. 개인 기록은 여전히 기기 SwiftData에 저장하며 서버 기록 API와의 동기화는 구현하지 않았다.

## 실행

```sh
cd backend/spring
docker compose up -d   # PostgreSQL 17 (127.0.0.1:5432, DB foodlog / 테스트 DB foodlog_test)
# Java 21이 PATH에 없으면 JAVA_HOME을 설치 경로로 지정한다(선택).
./mvnw spring-boot:run
```

Wrapper가 Maven을 내려받는다. 기본 바인딩은 `127.0.0.1:8787`, DB는 Docker의 PostgreSQL(`FOODLOG_DB_URL`로 변경 가능)이다. 테스트(`./mvnw test`)도 같은 컨테이너의 `foodlog_test` DB를 쓴다. Flyway가 최초 스키마를 생성한다. 기존 데이터가 있으면 삭제/초기화하지 않는다.

선택 환경변수:

- `NAVER_SEARCH_CLIENT_ID`, `NAVER_SEARCH_CLIENT_SECRET`: 두 값이 없으면 `/places`만 503. 지도 SDK 키와 별개. Python용 `.env`를 자동으로 읽지 않는다. 로컬 환경/IDE에서 설정하고 비밀을 파일·커밋·실행 로그에 남기지 않는다.
- `FOODLOG_DB_PASSWORD`: 로컬 DB 비밀번호(기본 `foodlog-local`, compose와 같은 값).
- `FOODLOG_CATALOG_FILE`: 아래 형식의 운영자 지정 JSON 파일 경로. 시작 시 트랜잭션으로 upsert, 잘못된 입력이면 시작을 실패시킨다. 없으면 기존 카탈로그를 그대로 사용한다.

서버 인증·사용자별 권한은 아직 없다. 개인 기록은 단일 로컬 사용자 기준이다. 외부 Host와 Origin/Sec-Fetch-Site 요청을 차단하며 body는 64 KiB, URL은 2,000자까지 받는다. localhost 바인딩을 유지하고 포트 포워딩/인터넷 공개는 하지 않는다. 모든 응답은 `Cache-Control: no-store`, 접근 로그 및 외부 응답/검색어 로깅은 비활성화한다.

## 저장 경계

1. `GET /places`: NAVER 지역 검색 임시 응답. 기존 앱과 같은 `{ "places": [...] }` 형식. 최대5개, WGS84 단위변환, 강조 태그·HTML 엔티티 정리, 부적절한 링크/잘못된 좌표 제외. 8초 timeout, 프로세스 내 직렬화와 400ms 호출 제한, 응답 최대1MB. 결과·검색어·비밀을 DB/파일에 저장하지 않는다. ID는 응답용 해시이며 저장 장소 ID가 아니다.
2. `public_place`: 독립 공공 원천 카탈로그. HTTP 쓰기 API가 없으며 운영자 로컬 파일만 수입한다. UUID는 source+districtCode+managementId로 결정한다.
3. `restaurant`: 개인 식당. 공공 레코드 ID로 서버 카탈로그에서 snapshot을 복사하거나 별도 직접 입력으로 만든다. 공공 레코드 중복 선택은 같은 개인 식당을 반환한다. 카탈로그 갱신은 개인 snapshot/방문을 덮어쓰지 않는다.
4. `visit`: 내 식당 ID에 방문 날짜와 메모/리뷰를 연결한다. 실제 방문 확정의 자동 감지는 여기서 하지 않는다.

직접 등록 API는 입력이 실제로 사용자의 독립 작성인지 증명할 수 없다. 클라이언트에서 NAVER 결과를 미리 채우거나 좌표를 자동 복사하면 안 된다. 공공 검색에도 사용자 원래 검색어를 보내며 NAVER 결과를 자동 매칭 키로 사용하지 않는다.

## 공공데이터 수입 계약

```sh
# 합성 예제로 개발 DB를 채운다. 실제 식당 데이터가 아니다.
FOODLOG_CATALOG_FILE=./examples/catalog.synthetic.json ./mvnw spring-boot:run
```

파일 상단 `crs`는 정확히 `EPSG:4326`이어야 한다. `places`는 1~10,000행, 파일은 최대10MB. 알 수 없는 JSON 필드는 거부한다. 예제는 [catalog.synthetic.json](examples/catalog.synthetic.json).

| 정규화 필드 | 값/원천 대응 |
|---|---|
| source | `SEOUL_GENERAL`, `SEOUL_REST`, `SEOUL_BAKERY`, `MOIS_GENERAL`, `MOIS_REST`, `MOIS_BAKERY` 중 하나 |
| districtCode / managementId | 서울 표본의 `OPNSFTEAMCODE` / `MGTNO`. 원천별 실제 스키마 확인 후 대응 |
| name | `BPLCNM`, 앞뒤 공백 제거 |
| address | 도로명주소 우선, 공백이면 지번주소. 필수 |
| category | 업태 문자열, 없으면 빈 문자열 |
| latitude / longitude | **변환 완료 WGS84 숫자** 또는 둘 다 null. 한쪽 누락·NaN·무한대·범위 초과는 전체 수입 실패 |
| businessStatus | `OPEN` / `CLOSED` / `OTHER`. 상태코드를 원천별 확인 후 정규화 |
| sourceUpdatedAt | 원천 수정 시각 문자열(1~40자). 수입 시각과 별개이며 정렬/갱신 충돌 판정에 사용하지 않음 |

`FOODLOG_CATALOG_FILE`에 디렉터리를 주면 그 안의 `*.json` 조각을 이름순으로 모두 읽고 검증(조각마다 위 제한 적용)한 뒤 **단일 트랜잭션**으로 수입한다. 어느 조각이라도 실패하면 전체가 롤백되며, 오류에는 레코드·경로 대신 조각 순번과 실패 유형(크기 초과/JSON 파싱/검증 필드 경로)만 표시한다.

### 전국 적재 (`tools/mois_catalog.py`)

data.go.kr 행정안전부 일반음식점·휴게음식점·제과점영업 API(`https://apis.data.go.kr/1741000/<service>/info`)에서 영업 중인 곳만 받아 정규화한다. 좌표는 EPSG:5174 → WGS84. 깊은 페이지가 느려서(300페이지 27초, 3,000페이지 이후 시간 초과) 지자체 코드(230개)별로 나눠 요청한다. 근거: [0005](../../docs/decisions/0005-nationwide-mois-source.md).

```sh
python3 -m venv .venv && .venv/bin/pip install pyproj
DATA_GO_KR_SERVICE_KEY=... .venv/bin/python tools/mois_catalog.py --out catalog-local/mois          # 전체, 약 70분
DATA_GO_KR_SERVICE_KEY=... .venv/bin/python tools/mois_catalog.py --since 20261205173724 --out catalog-local/mois-delta   # 이후 변경분(폐업 포함)
FOODLOG_CATALOG_FILE=./catalog-local/mois ./mvnw spring-boot:run                                   # 수입 약 35초
```

`--since`에는 직전 전체/증분 수집을 **시작한** 시각(YYYYMMDDHHMMSS)을 준다. 2026-12-05 기준 영업 891,209곳(좌표 있음 860,439곳), 90개 조각. 서울 전용 수집(`seoul_catalog.py`)은 전국 데이터와 중복이라 폐기했다.

- 검색 순서: 상호에 검색어 토큰이 많이 들어간 곳 → 상호가 첫 토큰으로 시작하는 곳 → 짧은 상호 순. 주소로만 맞은 곳은 뒤로 간다.
- 속도(89만 행, HTTP): 3글자 이상 토큰 4~18ms, 2글자 토큰 85~97ms. DB 연결에 `plan_cache_mode=force_custom_plan`이 없으면 5번째 실행부터 2글자 검색이 약 0.7초로 느려진다. 근거: [0004](../../docs/decisions/0004-postgresql-pg-trgm.md).

원시 CSV/서울 API JSON은 이 파일과 다른 형식이다. 원시 `X/Y`를 latitude/longitude로 옮기면 안 된다. 전국 파일 다운로드는 아직 포함하지 않았다. 수입자가 원천·라이선스·CRS·변환 결과를 확인하고 정규화 파일을 준비해야 한다. enum/숫자 범위 검사만으로 데이터의 실제 출처나 좌표 정확도가 보장되지는 않는다.

수입은 행 단위 upsert이며 파일에서 빠진 원천은 삭제하지 않는다. 폐업은 `CLOSED`로 명시적으로 수입한다. 증분 수집 행은 원천에 좌표가 비어 오는 경우가 많아, 새 행의 좌표가 null이면 기존 좌표를 유지한다(2026-12-06 증분 1,407건 실검증: OPEN 870 / CLOSED 537, 기존 좌표 1,010건 보존). 원천 수정 시각 역전 방지는 없으므로 오래된 파일로 재수입하지 않는다. 전국 원본·개인 DB는 저장소에 커밋하지 않는다.

## API

모든 body는 `Content-Type: application/json`. 오류는 `{ "error": "안내용 문구" }`. 기본 입력 오류 400, 없음 404, 기록 충돌 409, 큰 body 413, 잘못된 콘텐츠형식 415, 호출 제한 429, NAVER 오류 502, 미설정/DB 불가 503. DB/외부 예외 내용은 반환하지 않는다.

| 메서드·경로 | 입력 / 결과 |
|---|---|
| GET `/health` | `{ "status": "ok" }` (외부 공급자 상태는 확인하지 않음) |
| GET `/places?q=...` | 기존 NAVER 검색 계약 유지 |
| GET `/public-places?q=...&includeClosed=false` | `{ "places": [...] }`, 기본 정상 영업만. 이름·주소의 공백 구분 토큰 AND 포함 검색, 최대50개. 검색어 1~100자. 더 구체적인 지역/상호로 좁혀 검색 |
| GET `/public-places/{id}` | 공공 장소 상세 |
| POST `/restaurants/from-public` | `{ "publicPlaceId": "UUID" }` → 개인 식당. 추가 name/좌표 필드는 거부. 최초/재선택 모두 200 |
| POST `/restaurants/manual` | `{ "name":"내 식당", "address":"", "latitude":null, "longitude":null }` → 201 |
| GET `/restaurants?offset=0` | `{ "restaurants": [...] }`, 최근 생성순 최대200개. 다음 페이지 offset=200,400… |
| GET `/restaurants/{id}` | 개인 식당 상세 |
| PUT `/restaurants/{id}` | 직접 등록 식당만 이름·주소·좌표 전체 수정. body는 직접 등록과 같음. 공공 식당은 409 |
| DELETE `/restaurants/{id}` | 방문이 없을 때만 204. 방문이 있으면 409, 자동 연쇄 삭제하지 않음 |
| POST `/restaurants/{id}/visits` | `{ "visitedOn":"2026-12-03", "memo":"내 리뷰" }` → 201. 미래 날짜는 400 |
| GET `/restaurants/{id}/visits?offset=0` | `{ "visits": [...] }`, 방문일 내림차순 최대200개, offset 페이지 |
| GET `/visits/{id}` | 방문 상세 |
| PUT `/visits/{id}` | 방문 날짜·메모 전체 수정. 생성과 같은 body(미래 날짜 400) |
| DELETE `/visits/{id}` | 204 |

식당 응답: `id, origin(MANUAL/PUBLIC_DATA), publicPlaceId, name, address, latitude, longitude, createdAt`.
공공 응답: `id, source, districtCode, managementId, name, address, category, latitude, longitude, businessStatus, sourceUpdatedAt`.
방문 응답: `id, restaurantId, visitedOn, memo, createdAt, updatedAt`. 시간은 UTC offset 포함, 방문일은 시간대 없는 달력 날짜다.
좌표 없는 식당은 기록·목록 사용이 가능하고 지도 핀은 만들 수 없다. 프런트는 서버에서 받은 저장 좌표로 NAVER 지도 핀을 그리며 NAVER 검색을 재호출할 필요가 없다.

## 검증 상태

`./mvnw test`(Docker PostgreSQL의 `foodlog_test` 사용)가 통과한다. 카탈로그 원자적 수입·재수입 좌표 보존·방문 선삭제 409·미래 방문일 거부 등을 검사한다. iOS `PublicPlaceLiveUITests`(`TEST_RUNNER_FOODLOG_LIVE_BACKEND=1`)로 실행 중인 서버와 앱 검색·저장·지도 핀 흐름을 확인했다. 초기 수용 기준: [인계 문서](../../docs/SPRING_BACKEND_GEMINI_HANDOFF.md).
