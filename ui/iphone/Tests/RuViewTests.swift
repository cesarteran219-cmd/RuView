import Foundation
import XCTest
@testable import RuView

final class RuViewTests: XCTestCase {
    func testServerURLCanonicalizationKeepsProxyPathAndPort() async throws {
        let urls = try await MainActor.run {
            try [
                ConnectionSettings.canonicalURL("  HTTPS://RuView.LOCAL:443/proxy///  "),
                ConnectionSettings.canonicalURL("http://192.168.1.21:3000/"),
                ConnectionSettings.canonicalURL("http://[fd00::2]:3000/")
            ]
        }
        XCTAssertEqual(urls[0].absoluteString, "https://ruview.local/proxy")
        XCTAssertEqual(urls[1].absoluteString, "http://192.168.1.21:3000")
        XCTAssertEqual(urls[2].absoluteString, "http://[fd00::2]:3000")
    }

    func testServerURLRejectsCredentialsSuffixesAndInvalidAddresses() async {
        let addresses = [
            "", "ruview.local:3000", "file:///tmp/server", "ws://ruview.local:3000",
            "http://name:secret@ruview.local", "https://ruview.local?token=secret",
            "https://ruview.local#fragment", "http://ruview.local:0",
            "http://ruview.local:65536", "http://ruv iew.local",
            "http://ruview.local\\@example.com"
        ]
        let rejected = await MainActor.run {
            addresses.map { (try? ConnectionSettings.canonicalURL($0)) == nil }
        }
        for (address, isRejected) in zip(addresses, rejected) {
            XCTAssertTrue(isRejected, "Invalid server address was accepted: \(address)")
        }
    }

    func testEmptyFrameDoesNotInventMeasurementsOrProvenance() throws {
        let frame = try decode("{}")
        XCTAssertNil(frame.source)
        XCTAssertNil(frame.personCount)
        XCTAssertNil(frame.meanRSSI)
        XCTAssertNil(frame.breathingBPM)
        XCTAssertNil(frame.heartRateBPM)
        XCTAssertTrue(frame.nodes.isEmpty)
        XCTAssertTrue(frame.persons.isEmpty)
    }

    func testNullableHardwareMeasurementsStayUnknown() throws {
        let frame = try decode("""
        {
          "type": "sensing_update",
          "source": "esp32",
          "features": {"mean_rssi": null},
          "vital_signs": {"breathing_rate_bpm": null, "heart_rate_bpm": null},
          "classification": {"presence": null},
          "estimated_persons": null
        }
        """)
        XCTAssertEqual(frame.source, "esp32")
        XCTAssertNil(frame.personCount)
        XCTAssertNil(frame.meanRSSI)
        XCTAssertNil(frame.breathingBPM)
        XCTAssertNil(frame.heartRateBPM)
    }

    func testSimulatedSourceAndWireMeasurementsRemainExplicit() throws {
        let frame = try decode("""
        {
          "type": "sensing_update",
          "source": "simulated",
          "estimated_persons": 1,
          "features": {"mean_rssi": -53.5, "motion_band_power": 0.2},
          "classification": {"presence": true, "motion_level": "low"},
          "vital_signs": {"breathing_rate_bpm": 15.5, "heart_rate_bpm": 71.0},
          "nodes": [{"node_id": 7, "rssi_dbm": -51.0}],
          "future_server_field": {"ignored": true}
        }
        """)
        XCTAssertEqual(frame.type, "sensing_update")
        XCTAssertEqual(frame.source, "simulated")
        XCTAssertEqual(frame.personCount, 1)
        XCTAssertEqual(frame.meanRSSI, -53.5)
        XCTAssertEqual(frame.breathingBPM, 15.5)
        XCTAssertEqual(frame.heartRateBPM, 71.0)
        XCTAssertEqual(frame.nodes.first?.nodeID, 7)
        XCTAssertEqual(frame.nodes.first?.rssiDBM, -51.0)
    }

    func testSyntheticSourceLabelsCannotBePresentedAsHardwareData() {
        for source in ["simulated", "SIMULATED", "synthetic", "demo", "test", "vendor:simulated"] {
            XCTAssertTrue(RuViewClient.isSynthetic(source), "Unrecognized synthetic source: \(source)")
        }
        XCTAssertFalse(RuViewClient.isSynthetic("esp32"))
        XCTAssertFalse(RuViewClient.isSynthetic("wifi"))
        XCTAssertFalse(RuViewClient.isSynthetic(nil))
    }

    func testZeroOccupancyRequiresAnExplicitServerSignal() throws {
        let absent = try decode(#"{"classification":{"presence":false}}"#)
        let unknown = try decode(#"{"classification":{}}"#)
        let negative = try decode(#"{"estimated_persons":-1}"#)
        let zero = try decode(#"{"estimated_persons":0}"#)
        XCTAssertEqual(absent.personCount, 0)
        XCTAssertNil(unknown.personCount)
        XCTAssertNil(negative.personCount)
        XCTAssertEqual(zero.personCount, 0)
    }

    func testAuxiliaryMessagesRetainTheirTypeForStreamFiltering() throws {
        let frame = try decode(#"{"type":"edge_vitals","node_id":1}"#)
        XCTAssertEqual(frame.type, "edge_vitals")
        XCTAssertNil(frame.personCount)
        XCTAssertNil(frame.source)
    }

    func testMalformedMeasurementTypesAreRejected() {
        XCTAssertThrowsError(try decode(#"{"vital_signs":{"heart_rate_bpm":"71"}}"#))
        XCTAssertThrowsError(try decode(#"{"nodes":[{"node_id":"not-an-id"}]}"#))
    }

    func testActualOfflineDemoFixtureDecodesAndRemainsSimulated() {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let frame = DemoData.frame(at: date)
        XCTAssertEqual(frame.source, "simulated")
        XCTAssertEqual(frame.type, "sensing_update")
        XCTAssertEqual(frame.nodes.count, 2)
        XCTAssertEqual(frame.personCount, 1)
        XCTAssertNotNil(frame.heartRateBPM)
        XCTAssertEqual(DemoData.history(at: date).count, 45)
    }

    private func decode(_ text: String) throws -> SensingFrame {
        try JSONDecoder().decode(SensingFrame.self, from: Data(text.utf8))
    }
}
