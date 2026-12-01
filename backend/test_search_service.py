import unittest
import threading
import http.client
from http.server import ThreadingHTTPServer
from search_service import handler
import urllib.parse
from unittest.mock import patch
from search_service import normalize_places, SearchError, SearchService

class SearchTests(unittest.TestCase):
    def test_decodes_highlight_entities_and_wgs84_coordinates(self):
        rows = normalize_places({'items':[{'title':'<b>작은</b> &amp; 식탁','roadAddress':'서울 종로구 길 1','address':'서울','category':'음식점>한식','mapx':'1269730000','mapy':'375796000','link':'https://example.com'}]})
        self.assertEqual(rows[0]['name'], '작은 & 식탁')
        self.assertAlmostEqual(rows[0]['latitude'],37.5796)
        self.assertAlmostEqual(rows[0]['longitude'],126.973)
        self.assertEqual(rows[0]['address'], '서울 종로구 길 1')
    def test_invalid_coordinates_and_names_are_not_selectable(self):
        self.assertEqual(normalize_places({'items':[{'title':'','mapx':'126','mapy':'37'}, {'title':'bad','mapx':'nan','mapy':'inf'}, {'title':'bad','mapx':'1900000000','mapy':'370000000'}]}), [])
    def test_malformed_payload_is_an_error_not_an_empty_search(self):
        for data in [{}, {'items':None}, {'items':'bad'}]:
            with self.assertRaises(SearchError): normalize_places(data)
    def test_blank_query_does_not_make_an_upstream_request(self):
        service=SearchService('identifier','private-value')
        with patch('search_service.urlopen') as call:
            with self.assertRaises(SearchError): service.search('  ')
            call.assert_not_called()
    def test_upstream_errors_do_not_expose_credentials(self):
        service=SearchService('identifier','private-value')
        with patch('search_service.urlopen',side_effect=OSError('private-value')):
            with self.assertRaises(SearchError) as error: service.search('서울 식당')
            self.assertNotIn('private-value',str(error.exception))
if __name__=='__main__':unittest.main()

class LocalRequestTests(unittest.TestCase):
    def test_browser_requests_cannot_spend_upstream_quota(self):
        calls=[]
        class FakeService:
            def search(self, query):
                calls.append(query)
                return []
        server=ThreadingHTTPServer(('127.0.0.1',0),handler(FakeService()))
        thread=threading.Thread(target=server.serve_forever,daemon=True)
        thread.start()
        try:
            for headers in [{'Host':'evil.example'}, {'Origin':'https://evil.example'}, {'Sec-Fetch-Site':'cross-site'}]:
                connection=http.client.HTTPConnection('127.0.0.1',server.server_port)
                connection.request('GET','/places?q=test',headers=headers)
                response=connection.getresponse()
                self.assertEqual(response.status,403)
                response.read()
                connection.close()
            self.assertEqual(calls,[])
            connection=http.client.HTTPConnection('127.0.0.1',server.server_port)
            connection.request('GET','/places?q=test')
            response=connection.getresponse()
            self.assertEqual(response.status,200)
            response.read()
            connection.close()
            self.assertEqual(calls,['test'])
        finally:
            server.shutdown()
            server.server_close()
            thread.join()
