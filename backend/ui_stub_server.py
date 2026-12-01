"""Synthetic, credential-free UI test fixture. Not NAVER result data."""
from http.server import ThreadingHTTPServer
from search_service import handler

class FixtureService:
    def search(self, query):
        return [{'id':'fixture','name':'검색제공 식당','address':'테스트 검색 주소','category':'음식점', 'latitude':37.55,'longitude':127.2,'link':''}]

if __name__ == '__main__':
    ThreadingHTTPServer(('127.0.0.1',8788),handler(FixtureService())).serve_forever()
