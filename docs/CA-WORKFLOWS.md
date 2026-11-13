# CA and government workflows

Reviewed 13 November 2026. No government utility has completed Portico acceptance testing. The workspace separates Windows trial candidates from Java, Office and signing dependencies. It does not file returns, install token drivers, manage Java, or claim government certification.

## Current scope

- ITR Offline Utility and GST Returns Offline Tool: official download links and a guided new-environment setup. Select an extracted official EXE/MSI; use dummy data first. The workflow checks are saved as the new profile's notes. Existing environments and runtimes are not reconfigured.
- RPU/FVU: Java requirements and complete-package guidance; no JAR launch action.
- Excel utilities: Windows Office dependency guidance; no automatic Office or macro configuration.
- MCA/DSC: portal and native signer guidance; no token PIN handling or driver installation.

## Sources and limits

- [ITD system instructions](https://www.incometax.gov.in/iec/foportal/downloads/income-tax-returns/read-general-instrutions): Windows/architecture and Excel prerequisites. Check each downloaded assessment-year package; the page includes historical requirements.
- [ITR downloads](https://www.incometax.gov.in/iec/foportal/downloads/income-tax-returns): choose the form and assessment year.
- [GSTN manual](https://tutorial.gst.gov.in/downloads/invoiceuploadofflineutility.pdf) and [downloads](https://www.gst.gov.in/download/returns): offline preparation and separate portal submission. The manual contains legacy browser references; Portico does not prescribe installing obsolete browsers.
- [Protean RPU/FVU downloads](https://tinpan.proteantech.in/downloads/e-tds/eTDS-download-regular.html): Java packages and year-specific distributions. Portico deliberately does not pin a utility version, as releases and applicable years change.
- [MCA](https://www.mca.gov.in/) and [eMudhra emBridge](https://embridge.emudhra.com/): current portal instructions and publisher platform downloads. The MCA FAQ PDF returned HTTP 403 during research; no current MCA acceptance result is claimed. A Mac x64 signer download does not certify Apple-silicon token-driver compatibility.

## Required acceptance work

Record exact utility version, year/form, macOS, chip and Wine version. In a fresh environment use non-client fixtures to test installation, import, validation, export, save/close/reopen, and required printing. Evaluate portal upload and DSC separately on an authorized test workflow; never submit a real return as a software test. Windows ARM is not an automatic fallback for utilities whose publisher excludes it. Preserve production Tally and its pinned runtime throughout testing.
