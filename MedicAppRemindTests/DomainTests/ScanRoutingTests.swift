//
//  ScanRoutingTests.swift
//  MedicAppRemindTests
//
//  FX.S3 — The pure routing extracted from the camera bridge: (value, symbology)
//  → MedicineIdentifier, the debounce that collapses ~30 fps repeats, and the
//  AVFoundation type mapping. DataMatrix/EAN payloads are real (research §5.5).
//

import Testing
import AVFoundation
@testable import MedicAppRemind

@Suite("Scan routing")
struct ScanRoutingTests {

    // MARK: - Symbology → identifier

    @Test("DataMatrix routes to the CN parsed from its GS1 payload")
    func dataMatrixRoutesToNationalCode() {
        let identifier = ScanRouter.identifier(
            for: "01084700065849341727083110BZ4137\u{1D}21K4G1S4G5A",
            symbology: .dataMatrix
        )
        #expect(identifier == .cn("658493"))
    }

    @Test("A Spanish EAN-13 (847000…) routes to its CN")
    func ean13RoutesToNationalCode() {
        #expect(ScanRouter.identifier(for: "8470006819579", symbology: .ean13) == .cn("681957"))
    }

    @Test("A leaflet QR on cima.aemps.es routes to its nregistro")
    func cimaQRRoutesToNregistro() {
        let identifier = ScanRouter.identifier(
            for: "https://cima.aemps.es/cima/dochtml/p/68477/P_68477.html",
            symbology: .qr
        )
        #expect(identifier == .nregistro("68477"))
    }

    @Test("A foreign EAN-13 carries no Spanish CN")
    func foreignEAN13IsIgnored() {
        #expect(ScanRouter.identifier(for: "4006381333931", symbology: .ean13) == nil)
    }

    @Test("A QR on any other host is refused (anti-phishing)")
    func nonCimaQRIsIgnored() {
        #expect(ScanRouter.identifier(for: "https://evil.example/p/123", symbology: .qr) == nil)
    }

    // MARK: - Symbology → full scanned code (FX.S5 — expiry/serial for the confirmation sheet)

    @Test("DataMatrix carries expiry and serial through, order-agnostic across AIs", arguments: [
        // 01 GTIN · 17 expiry · 10 lot (GS) · 21 serial — the usual SEVeM order.
        "01084700065849341727083110BZ4137\u{1D}21K4G1S4G5A",
        // 01 GTIN · 21 serial (GS) · 17 expiry · 10 lot — same box, AIs reordered.
        "010847000658493421K4G1S4G5A\u{1D}1727083110BZ4137",
    ])
    func dataMatrixCarriesExpiryAndSerial(payload: String) throws {
        let code = try #require(ScanRouter.scannedCode(for: payload, symbology: .dataMatrix))
        #expect(code.nationalCode == "658493")
        #expect(code.expiry == "270831")
        #expect(code.serial == "K4G1S4G5A")
    }

    @Test("EAN-13 carries only the national code — no expiry, no serial")
    func ean13CarriesOnlyNationalCode() throws {
        let code = try #require(ScanRouter.scannedCode(for: "8470006819579", symbology: .ean13))
        #expect(code.nationalCode == "681957")
        #expect(code.expiry == nil)
        #expect(code.serial == nil)
    }

    @Test("A foreign EAN-13 yields no scanned code")
    func foreignEAN13YieldsNoScannedCode() {
        #expect(ScanRouter.scannedCode(for: "4006381333931", symbology: .ean13) == nil)
    }

    @Test("QR never carries a GS1 payload")
    func qrYieldsNoScannedCode() {
        #expect(ScanRouter.scannedCode(for: "https://cima.aemps.es/cima/dochtml/p/68477/P_68477.html", symbology: .qr) == nil)
    }

    // MARK: - Debounce

    // F11.S10 (bug 1) — a box routes again once it has been out of frame for the
    // quiet period (1 s); while it stays in front of the camera it never re-fires,
    // so cancelling the sheet with the box still in view can't reopen it in a loop.

    @Test("A box held in frame routes once, even across short dropouts")
    func boxHeldInFrameRoutesOnce() {
        let start = ContinuousClock.now
        var debouncer = ScanDebouncer()
        #expect(debouncer.shouldHandle("ABC", at: start) == true)
        #expect(debouncer.shouldHandle("ABC", at: start.advanced(by: .milliseconds(30))) == false)
        // A 900 ms dropout (blur, a shaky hand) is shorter than the quiet period.
        #expect(debouncer.shouldHandle("ABC", at: start.advanced(by: .milliseconds(930))) == false)
        // Each sighting restarts the quiet period: 1.8 s after the first read, but
        // only 870 ms after the last one.
        #expect(debouncer.shouldHandle("ABC", at: start.advanced(by: .milliseconds(1_800))) == false)
    }

    @Test("The same box routes again after 1 s out of frame")
    func sameBoxRoutesAgainAfterLeavingFrame() {
        let start = ContinuousClock.now
        var debouncer = ScanDebouncer()
        #expect(debouncer.shouldHandle("ABC", at: start) == true)
        #expect(debouncer.shouldHandle("ABC", at: start.advanced(by: .milliseconds(200))) == false)
        // Last seen at 200 ms; back in frame exactly 1 s later.
        #expect(debouncer.shouldHandle("ABC", at: start.advanced(by: .milliseconds(1_200))) == true)
        #expect(debouncer.shouldHandle("ABC", at: start.advanced(by: .milliseconds(1_230))) == false)
    }

    @Test("The two codes printed on one box each route once")
    func twoCodesOnOneBoxEachRouteOnce() {
        // A Spanish box shows its DataMatrix and its EAN-13 side by side: the camera
        // alternates between them frame by frame.
        let dataMatrix = "01084700065849341727083110BZ4137\u{1D}21K4G1S4G5A"
        let ean13 = "8470006584934"
        let start = ContinuousClock.now
        var debouncer = ScanDebouncer()
        #expect(debouncer.shouldHandle(dataMatrix, at: start) == true)
        #expect(debouncer.shouldHandle(ean13, at: start.advanced(by: .milliseconds(30))) == true)
        #expect(debouncer.shouldHandle(dataMatrix, at: start.advanced(by: .milliseconds(60))) == false)
        #expect(debouncer.shouldHandle(ean13, at: start.advanced(by: .milliseconds(90))) == false)
    }

    // MARK: - AVFoundation type mapping

    @Test("Only the three scanned metadata types map; anything else is ignored")
    func metadataTypeMapping() {
        #expect(ScanSymbology(metadataType: .dataMatrix) == .dataMatrix)
        #expect(ScanSymbology(metadataType: .qr) == .qr)
        #expect(ScanSymbology(metadataType: .ean13) == .ean13)
        #expect(ScanSymbology(metadataType: .face) == nil)
    }
}
