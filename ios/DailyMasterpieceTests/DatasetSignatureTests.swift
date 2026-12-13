//
//  DatasetSignatureTests.swift
//  DailyMasterpieceTests — 데이터셋 Ed25519 서명 검증 (P2 무결성)
//
//  앱이 신뢰하는 공개키는 `DatasetSignature.publicKeyBase64` 하나뿐입니다.
//  여기서는 ① 저장소에 커밋된 서명이 번들 데이터셋 바이트에 실제로 맞는지,
//  ② 바이트가 1비트라도 바뀌면 거부되는지, ③ 형식이 깨진 서명(빈 값·base64 오류·
//  길이 오류·상한 초과)이 모두 `.signatureFormat` 으로 떨어지는지를 확인합니다.
//  네트워크를 쓰지 않습니다.
//

import Foundation
import XCTest

@testable import DailyMasterpiece

final class DatasetSignatureTests: XCTestCase {
    // MARK: - 내장 상수

    func testEmbeddedPublicKeyIsRawEd25519Key() throws {
        let keyData = try XCTUnwrap(
            Data(base64Encoded: DatasetSignature.publicKeyBase64),
            "publicKeyBase64 가 base64 가 아닙니다"
        )
        XCTAssertEqual(keyData.count, 32, "Ed25519 공개키는 32바이트 raw 여야 합니다")
        XCTAssertEqual(DatasetSignature.signatureByteCount, 64)
        XCTAssertEqual(
            RemoteFetchPolicy.maxSignatureBytes,
            DatasetSignature.maxSignatureFileBytes,
            "서명 파일 상한은 한 곳(DatasetSignature)에서만 정해야 합니다"
        )
    }

    // MARK: - 정상 경로 (저장소에 커밋된 서명)

    func testCheckedInSignatureVerifiesBundledDataset() throws {
        let payload = try TestBundles.appDatasetData()
        let signatureFile = try TestBundles.signatureFixtureData()
        XCTAssertEqual(
            DatasetSignature.verify(payload: payload, signatureFile: signatureFile).rawValue,
            DatasetSignature.VerificationResult.valid.rawValue
        )
    }

    func testSignatureWithWhitespaceIsAccepted() throws {
        let payload = try TestBundles.appDatasetData()
        var signatureFile = try TestBundles.signatureFixtureData()
        signatureFile.append(0x0A)                       // 뒤 개행
        let spaced = Data(" \n\t".utf8) + signatureFile   // 앞 공백·개행·탭
        XCTAssertEqual(
            DatasetSignature.verify(payload: payload, signatureFile: spaced).rawValue,
            DatasetSignature.VerificationResult.valid.rawValue
        )
    }

    // MARK: - 변조 거부

    func testSingleBitPayloadChangeIsRejected() throws {
        var payload = try TestBundles.appDatasetData()
        let signatureFile = try TestBundles.signatureFixtureData()
        let index = payload.count / 2
        payload[index] = payload[index] ^ 0x01
        XCTAssertEqual(
            DatasetSignature.verify(payload: payload, signatureFile: signatureFile).rawValue,
            DatasetSignature.VerificationResult.invalidSignature.rawValue
        )
    }

    func testAppendedBytePayloadIsRejected() throws {
        var payload = try TestBundles.appDatasetData()
        let signatureFile = try TestBundles.signatureFixtureData()
        payload.append(0x20)
        XCTAssertEqual(
            DatasetSignature.verify(payload: payload, signatureFile: signatureFile).rawValue,
            DatasetSignature.VerificationResult.invalidSignature.rawValue
        )
    }

    func testEditedFieldIsRejectedEvenThoughJSONStillParses() throws {
        // 서명 대상은 '파일 원문 바이트'입니다. 내용을 고쳐 다시 쓴 JSON 은 형식은 멀쩡해도 통과해서는 안 됩니다.
        let payload = try TestBundles.appDatasetData()
        let signatureFile = try TestBundles.signatureFixtureData()
        let json = try JSONSerialization.jsonObject(with: payload)
        var object = try XCTUnwrap(json as? [String: Any])
        object["generated_at"] = "2027-01-01T00:00:00+09:00"
        let edited = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        XCTAssertNotEqual(edited, payload)
        XCTAssertNotNil(try? JSONSerialization.jsonObject(with: edited), "변조본은 여전히 JSON 으로 읽혀야 합니다")
        XCTAssertEqual(
            DatasetSignature.verify(payload: edited, signatureFile: signatureFile).rawValue,
            DatasetSignature.VerificationResult.invalidSignature.rawValue
        )
    }

    // MARK: - 형식 오류 / 빈 서명

    func testEmptySignatureIsRejected() {
        let payload = Data("{}".utf8)
        XCTAssertEqual(
            DatasetSignature.verify(payload: payload, signatureFile: Data()).rawValue,
            DatasetSignature.VerificationResult.signatureFormat.rawValue
        )
        XCTAssertEqual(
            DatasetSignature.verify(payload: payload, signatureBase64: "").rawValue,
            DatasetSignature.VerificationResult.signatureFormat.rawValue
        )
        XCTAssertEqual(
            DatasetSignature.verify(payload: payload, signatureBase64: "   \n ").rawValue,
            DatasetSignature.VerificationResult.signatureFormat.rawValue
        )
    }

    func testCorruptedBase64IsRejected() {
        let payload = Data("{}".utf8)
        XCTAssertEqual(
            DatasetSignature.verify(payload: payload, signatureBase64: "!!!not-base64!!!").rawValue,
            DatasetSignature.VerificationResult.signatureFormat.rawValue
        )
        XCTAssertEqual(
            DatasetSignature.verify(payload: payload, signatureBase64: "%%%%").rawValue,
            DatasetSignature.VerificationResult.signatureFormat.rawValue
        )
    }

    func testTruncatedSignatureIsRejected() {
        let payload = Data("{}".utf8)
        let truncated = Data(repeating: 0, count: DatasetSignature.signatureByteCount - 1)
            .base64EncodedString()
        XCTAssertEqual(
            DatasetSignature.verify(payload: payload, signatureBase64: truncated).rawValue,
            DatasetSignature.VerificationResult.signatureFormat.rawValue
        )
    }

    func testOversizedSignatureFileIsRejected() {
        let payload = Data("{}".utf8)
        let oversized = Data(repeating: 0x41, count: DatasetSignature.maxSignatureFileBytes + 1)
        XCTAssertEqual(
            DatasetSignature.verify(payload: payload, signatureFile: oversized).rawValue,
            DatasetSignature.VerificationResult.signatureFormat.rawValue
        )
    }

    func testCorrectLengthButWrongSignatureIsRejected() {
        let payload = Data("{}".utf8)
        let wrong = Data(repeating: 0x2A, count: DatasetSignature.signatureByteCount)
            .base64EncodedString()
        XCTAssertEqual(
            DatasetSignature.verify(payload: payload, signatureBase64: wrong).rawValue,
            DatasetSignature.VerificationResult.invalidSignature.rawValue
        )
    }

    // MARK: - 화면에 쓰지 않는 사유 문자열

    func testDetailStringsStayInternalAndStable() {
        XCTAssertNil(DatasetSignature.detail(for: .valid))
        XCTAssertEqual(DatasetSignature.detail(for: .publicKey), "public_key")
        XCTAssertEqual(DatasetSignature.detail(for: .signatureFormat), "signature_format")
        XCTAssertEqual(DatasetSignature.detail(for: .invalidSignature), "signature")
    }
}
