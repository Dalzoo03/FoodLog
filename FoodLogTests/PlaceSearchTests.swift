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
    func testPublicRequestUsesUserQueryOnPublicPlacesPath() throws {
        let request = try PlaceSearchClient.publicRequest(query: "  을지로 냉면 ", baseURL: URL(string: "http://localhost:8787")!)
        let components = try XCTUnwrap(URLComponents(url: request.url!, resolvingAgainstBaseURL: false))
        XCTAssertEqual(components.path, "/public-places")
        XCTAssertEqual(components.queryItems?.first?.value, "을지로 냉면")
        XCTAssertEqual(request.cachePolicy, .reloadIgnoringLocalCacheData)
        XCTAssertThrowsError(try PlaceSearchClient.publicRequest(query: " ", baseURL: URL(string: "http://localhost:8787")))
        XCTAssertThrowsError(try PlaceSearchClient.publicRequest(query: "식당", baseURL: nil))
    }
    func testDecodesPublicPlacesIncludingNullCoordinates() throws {
        let data = Data(#"{"places":[{"id":"7b0c1f3e-0000-0000-0000-000000000001","source":"SEOUL_GENERAL","districtCode":"3000000","managementId":"M-1","name":"을지면옥","address":"서울 중구 충무로14길 2-1","category":"한식","latitude":37.5665,"longitude":126.9918,"businessStatus":"OPEN","sourceUpdatedAt":"2026-11-01"},{"id":"7b0c1f3e-0000-0000-0000-000000000002","source":"SEOUL_GENERAL","districtCode":"3000000","managementId":"M-2","name":"을지면옥","address":null,"category":null,"latitude":null,"longitude":null,"businessStatus":"OPEN","sourceUpdatedAt":null}]}"#.utf8)
        let places = try JSONDecoder().decode(PublicPlaceResponse.self, from: data).places
        XCTAssertEqual(places.count, 2)
        XCTAssertEqual(places[0].name, "을지면옥")
        XCTAssertEqual(places[0].validCoordinate?.latitude, 37.5665)
        XCTAssertEqual(places[0].validCoordinate?.longitude, 126.9918)
        XCTAssertNil(places[1].latitude)
        XCTAssertNil(places[1].validCoordinate)
        XCTAssertNil(places[1].address)
    }
}
