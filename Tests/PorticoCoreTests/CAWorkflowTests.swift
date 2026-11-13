import XCTest
@testable import PorticoCore

final class CAWorkflowTests: XCTestCase {
    func testUnsupportedDependenciesDoNotOfferWineTrial() throws {
        for id in ["tds", "excel", "mca", "dsc"] {
            let workflow = try XCTUnwrap(CAWorkflow.catalog.first { $0.id == id })
            XCTAssertFalse(workflow.allowsWindowsTrial, "Do not offer Wine setup for unsupported Java, Office or signing workflows")
        }
        for id in ["itr", "gst"] {
            let workflow = try XCTUnwrap(CAWorkflow.catalog.first { $0.id == id })
            XCTAssertTrue(workflow.allowsWindowsTrial)
            XCTAssertTrue(workflow.trialNotes.contains("not verified"))
            XCTAssertFalse(workflow.checks.isEmpty)
        }
    }
    func testWorkflowSearchAndOfficialSources() {
        XCTAssertEqual(CAWorkflow.matching("  fVu  ").map(\.id), ["tds"])
        XCTAssertTrue(CAWorkflow.matching("DSC").contains { $0.id == "mca" })
        XCTAssertEqual(CAWorkflow.matching("   ").count, CAWorkflow.catalog.count)
        XCTAssertTrue(CAWorkflow.matching("nonexistent utility").isEmpty)
        let officialHosts: Set<String> = ["www.incometax.gov.in", "www.gst.gov.in", "tinpan.proteantech.in", "www.mca.gov.in", "embridge.emudhra.com"]
        for workflow in CAWorkflow.catalog {
            XCTAssertEqual(workflow.source.scheme, "https")
            XCTAssertTrue(officialHosts.contains(workflow.source.host ?? ""))
        }
    }
}
