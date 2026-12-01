# 검색/개인 기록 분리 검증 — 2026-11-29

- Python 검색 서버 검사 6개 통과. 잘못된 Host와 브라우저 Origin/Sec-Fetch-Site 요청은 403이며 외부 호출은 0회. 네이티브 로컬 요청은 허용.
- Swift 단위 검사 39개 통과. 사용자 검색어 요청 인코딩, 응답 해석, 방문 전 저장 가게 핀과 마지막 방문 삭제 후 가게 유지 포함.
- 실제 지역 검색 HTTP 200, 결과 5개 수신 확인. 결과 내용·인증 값은 보고서/파일/로그에 저장하지 않음.
- iOS Release 기기 대상 빌드 성공(CODE_SIGNING_ALLOWED=NO). 실제 배포나 서명 검증을 의미하지 않음.
- .env는 Git 제외 및 권한 600 확인. 앱에는 검색 Secret 없음.
- 코드 검토의 로컬 브라우저 요청 방어 지적을 반영하고 회귀 검사를 RED → GREEN으로 확인.

초기 UI 검사에서는 누적 QA 데이터 때문에 화면 밖의 저장 가게를 찾지 못했다. 스크롤 탐색으로 수정 후 UI 검사 2개 모두 통과: 검색 후보 확인 → 사용자 검색어만 이름으로 전달 → 독립 좌표 저장 → 홈 목록/상세 확인, 겹친 핀 선택 → 마지막 방문 삭제 → 재실행 후 저장 가게 유지. 합성 응답만 사용했으며 실제 API 결과는 스크린샷에 포함하지 않았다.

결과 번들: /tmp/foodlog-search-unit-final.xcresult, /tmp/foodlog-search-ui-rerun.xcresult. Release 로그: /tmp/foodlog-search-release.log.

현재 한계: SwiftData 기기 내 저장, 로컬 검색 서버. 서버 DB 동기화·AWS·실기기 검색 서버 연결은 미구현. 검색 결과 자동 영구 등록은 제공하지 않음. 최종 Stitch 디자인 적용 전 기능 UI 초안.
