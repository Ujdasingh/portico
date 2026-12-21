import XCTest
@testable import PorticoCore

final class CAWorkflowTests: XCTestCase {
    func testUnsupportedDependenciesDoNotOfferWineTrial() throws {
        for id in ["tds", "excel", "mca", "dsc"] {
            let workflow = try XCTUnwrap(CAWorkflow.catalog.first { $0.id == id })
            XCTAssertFalse(workflow.allowsWindowsTrial, "Do not offer Wine setup for unsupported Java, Office or signing workflows")
        }
        let itr = try XCTUnwrap(CAWorkflow.catalog.first { $0.id == "itr" })
        XCTAssertTrue(itr.allowsWindowsTrial)
        XCTAssertFalse(itr.allowsManagedGST)
        XCTAssertTrue(itr.trialNotes.contains("not verified"))
        let gst = try XCTUnwrap(CAWorkflow.catalog.first { $0.id == "gst" })
        XCTAssertTrue(gst.allowsManagedGST)
        XCTAssertFalse(gst.allowsWindowsTrial, "GST installer crashes under Wine; use the managed local runner")
        XCTAssertTrue(gst.summary.contains("127.0.0.1"))
        XCTAssertFalse(gst.checks.isEmpty)
        XCTAssertEqual(CAWorkflow.catalog.filter(\.allowsManagedGST).map(\.id), ["gst"])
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
