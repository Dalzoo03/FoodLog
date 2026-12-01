import XCTest
@testable import FoodLog

final class PlaceSearchTests: XCTestCase {
    func testRequestEncodesUserQueryAndNeverContainsProviderCredentials() throws {
        let request = try PlaceSearchClient.request(query: "  성수 점심 & 카페  ", baseURL: URL(string: "http://localhost:8787")!)
        let components = try XCTUnwrap(URLComponents(url: request.url!, resolvingAgainstBaseURL: false))
        XCTAssertEqual(components.path, "/places")
        XCTAssertEqual(components.queryItems?.first?.value, "성수 점심 & 카페")
        XCTAssertNil(request.value(forHTTPHeaderField: "X-NCP-APIGW-API-KEY"))
        XCTAssertEqual(request.cachePolicy, .reloadIgnoringLocalCacheData)
    }
    func testBlankQueryAndUnavailableServiceFailBeforeNetwork() {
        XCTAssertThrowsError(try PlaceSearchClient.request(query: "  ", baseURL: URL(string: "http://localhost:8787")))
        XCTAssertThrowsError(try PlaceSearchClient.request(query: "식당", baseURL: nil))
    }
    func testDecodesBackendSearchResponse() throws {
        let data = Data(#"{"places":[{"id":"temporary","name":"검색 제공 가게","address":"검색 제공 주소","category":"음식점","latitude":37.5,"longitude":127.0,"link":"https://example.com"}]}"#.utf8)
        let response = try JSONDecoder().decode(PlaceSearchResponse.self, from: data)
        XCTAssertEqual(response.places.first?.name, "검색 제공 가게")
        XCTAssertEqual(response.places.first?.id, "temporary")
    }
}
