# FoodLog 백엔드

기본 백엔드는 Spring Boot + PostgreSQL입니다([spring/README.md](spring/README.md)). 기존 `/places`(네이버) 계약을 유지하면서 MOIS 전국 공공데이터 검색(`/public-places`)·내 식당·방문 API를 제공하며, iOS 앱 검색 화면이 이를 사용합니다. `./mvnw test`가 통과합니다.

아래 Python 서버는 **레거시/폴백**입니다(`/places`만 제공). 두 서버는 포트 8787을 공유하므로 하나만 실행하세요.

# 레거시 Python 로컬 검색 서버

API HUB 지역 검색을 중계하는 개발용 서버입니다. Python 표준 라이브러리만 사용합니다.

## 실행

`backend/.env`에 검색용 `NAVER_SEARCH_CLIENT_ID`, `NAVER_SEARCH_CLIENT_SECRET`을 로컬 편집기로 설정한 뒤:

```sh
python3 backend/search_service.py
```

서버는 `127.0.0.1:8787`에만 바인딩합니다. `/health`, `/places?q=검색어`를 제공합니다. 검색 응답에는 `Cache-Control: no-store`를 붙이고, 검색어·인증정보·검색 결과를 로그/파일/DB에 남기지 않습니다. 로컬 요청을 직렬화하고 0.4초 이내 중복 호출을 제한합니다.

## 인증

현재 API HUB 엔드포인트는 `https://naverapihub.apigw.ntruss.com/search/v1/local`이며 `X-NCP-APIGW-API-KEY-ID`, `X-NCP-APIGW-API-KEY` 헤더를 사용합니다. 지도 SDK의 Client ID와는 별도입니다. 비밀 키를 앱이나 Git에 넣지 않습니다.

## 검증

```sh
python3 -m unittest discover -s backend -p 'test_*.py'
```

강조 태그/HTML 엔티티 제거, 공식 좌표 예시 기반 WGS84 단위 변환, 잘못된 결과 제외, 응답 오류 구분, 빈 검색어 방어 및 외부 오류에서 비밀 값 미노출을 검사합니다. 실제 인증으로 HTTP 200과 검색 결과 5개 수신을 확인했으며 결과 내용은 저장하지 않았습니다.

## 현재 범위

앱 검색 UI와 연결했습니다. Debug 시뮬레이터는 localhost:8787을 사용합니다. 검색 결과는 화면 메모리에서만 사용하며, 앱이 비활성화되거나 검색어가 바뀌면 비우고 다시 조회합니다. 내 기록에는 사용자가 직접 입력한 이름·주소·지도 위치·방문 기록만 저장합니다. 공급자 결과의 이름·주소·좌표·파생 ID를 영구 기록으로 옮기지 않습니다.

검색 서버에는 가게/방문 DB가 없습니다. 현재 개인 기록은 기기의 SwiftData에 저장하며, 서버 DB 동기화와 AWS 배포는 다음 단계입니다. Release 앱에는 별도 HTTPS 검색 서버 주소 설정이 필요합니다.

브라우저 요청과 비로컬 Host를 거부합니다. UI 회귀 검사용 `python3 backend/ui_stub_server.py`는 인증 없이 가짜 데이터만 8788에서 제공합니다.

이 서버는 로컬 초안입니다. 외부 배포용 사용자 인증·HTTPS·분산 호출 제한은 구현하지 않았으며 인터넷에 공개하지 마세요. 실제 기기의 localhost는 Mac 서버를 가리키지 않습니다.
