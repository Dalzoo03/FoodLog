"""Loopback-only development search proxy. Search results are never persisted."""
import hashlib
import json
import math
import os
import time
import threading
from html.parser import HTMLParser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode, urlparse, parse_qs
from urllib.request import Request, urlopen

ENDPOINT = 'https://naverapihub.apigw.ntruss.com/search/v1/local'

class SearchError(Exception):
    def __init__(self, message='검색 응답을 확인하지 못했어요.', status=502):
        super().__init__(message)
        self.status = status

class PlainTitle(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.parts = []
    def handle_data(self, data): self.parts.append(data)

def normalize_places(payload):
    if not isinstance(payload, dict) or not isinstance(payload.get('items'), list):
        raise SearchError()
    results = []
    for item in payload['items'][:5]:
        if not isinstance(item, dict): continue
        title = PlainTitle()
        title.feed(str(item.get('title', '')))
        name = ''.join(title.parts).strip()
        try:
            lon, lat = float(item['mapx']) / 10_000_000, float(item['mapy']) / 10_000_000
        except (KeyError, ValueError, TypeError, OverflowError): continue
        if not name or not math.isfinite(lat) or not math.isfinite(lon) or not (-90 <= lat <= 90 and -180 <= lon <= 180): continue
        address = str(item.get('roadAddress') or item.get('address') or '').strip()
        link = str(item.get('link') or '')
        parsed = urlparse(link)
        if parsed.scheme not in ('https', 'http') or not parsed.netloc: link = ''
        identity = hashlib.sha256(f'{name}\0{address}\0{lat}\0{lon}'.encode()).hexdigest()
        results.append(dict(id=identity, name=name, address=address,
                            category=str(item.get('category') or ''), latitude=lat, longitude=lon, link=link))
    return results

class SearchService:
    def __init__(self, client_id, client_secret):
        self.client_id, self.client_secret = client_id, client_secret
        self._lock = threading.Lock()
        self._last_request = 0.0
    def search(self, query):
        query = query.strip()
        if not 1 <= len(query) <= 100: raise SearchError('검색어를 1~100자로 입력해 주세요.', 400)
        if not self.client_id or not self.client_secret: raise SearchError('지금은 검색을 사용할 수 없어요.', 503)
        # Local development only: serialize upstream calls and avoid accidental bursts.
        with self._lock:
            if time.monotonic() - self._last_request < 0.4: raise SearchError('잠시 후 다시 검색해 주세요.', 429)
            self._last_request = time.monotonic()
            request = Request(ENDPOINT + '?' + urlencode(dict(query=query, display=5, start=1, sort='random', format='json')),
                              headers={'X-NCP-APIGW-API-KEY-ID': self.client_id,
                                       'X-NCP-APIGW-API-KEY': self.client_secret, 'Accept':'application/json'})
            try:
                with urlopen(request, timeout=8) as response:
                    data = response.read(1_000_001)
                    if len(data) > 1_000_000: raise SearchError()
                    payload = json.loads(data)
            except HTTPError as error:
                if error.code == 429: raise SearchError('검색 요청 한도를 확인해 주세요. 잠시 후 다시 시도해 주세요.', 429) from None
                raise SearchError('검색 서비스를 사용할 수 없어요. 잠시 후 다시 시도해 주세요.') from None
            except (URLError, OSError, ValueError):
                raise SearchError('검색 서비스에 연결하지 못했어요. 잠시 후 다시 시도해 주세요.') from None
        return normalize_places(payload)

def load_configuration():
    values = {}
    file = Path(__file__).with_name('.env')
    if file.exists():
        for row in file.read_text(encoding='utf-8-sig').splitlines():
            if not row.strip() or row.lstrip().startswith('#') or '=' not in row: continue
            key, value = row.split('=', 1)
            value = value.strip()
            if len(value) >= 2 and value[0] == value[-1] and value[0] in ('"', "'"): value = value[1:-1]
            values[key.strip()] = value
    return [os.environ.get(key, values.get(key, '')).strip() for key in ('NAVER_SEARCH_CLIENT_ID', 'NAVER_SEARCH_CLIENT_SECRET')]

def handler(service):
    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *args): pass  # No query strings, result payloads or credentials in logs.
        def send_json(self, status, body):
            data = json.dumps(body, ensure_ascii=False).encode()
            self.send_response(status)
            self.send_header('Content-Type', 'application/json; charset=utf-8')
            self.send_header('Content-Length', str(len(data)))
            self.send_header('Cache-Control', 'no-store')
            self.end_headers()
            try: self.wfile.write(data)
            except (BrokenPipeError, ConnectionResetError): pass
        def do_GET(self):
            # Only native local clients; browser requests must not consume API quota.
            host = urlparse('//' + self.headers.get('Host', '')).hostname
            if host not in ('localhost', '127.0.0.1', '::1') or self.headers.get('Origin') or self.headers.get('Sec-Fetch-Site'):
                return self.send_json(403, {'error':'로컬 앱 요청만 허용합니다.'})
            parsed = urlparse(self.path)
            if parsed.path == '/health': return self.send_json(200, {'status':'ok'})
            if parsed.path != '/places': return self.send_json(404, {'error':'요청을 찾지 못했어요.'})
            if len(self.path) > 2000: return self.send_json(400, {'error':'검색어가 너무 길어요.'})
            query = parse_qs(parsed.query).get('q', [''])[0]
            try: self.send_json(200, {'places':service.search(query)})
            except SearchError as error: self.send_json(error.status, {'error':str(error)})
    return Handler

if __name__ == '__main__':
    config = load_configuration()
    if not all(config): raise SystemExit('Search credentials are not configured; check backend/.env locally.')
    server = ThreadingHTTPServer(('127.0.0.1', 8787), handler(SearchService(*config)))
    print('FoodLog development search: http://127.0.0.1:8787 (no search result persistence)', flush=True)
    try: server.serve_forever()
    except KeyboardInterrupt: pass
    finally: server.server_close()
