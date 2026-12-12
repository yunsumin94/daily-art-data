//
//  DatasetSignature.swift
//  하루 한 점 (Daily Masterpiece) — 원격 데이터셋 서명 검증 (P2)
//
//  원격 daily-art.json 은 저장소에 함께 올린 detached 서명 `daily-art.json.sig` 로만
//  받아들입니다. 서명 대상은 **JSON 파일의 원문 바이트 그대로**이고, 서명은 Ed25519
//  (CryptoKit `Curve25519.Signing`) 64바이트를 base64 한 줄로 적은 값입니다.
//
//  · 공개키는 아래 `publicKeyBase64` 에 32바이트 raw/base64 로 박혀 있습니다. 공개 정보라
//     저장소·앱에 있어도 안전합니다.
//  · 개인키는 저장소·앱 어디에도 없습니다. 오프라인 도구 `ios/tools/sign_dataset.py` 로만
//    쓰고, 저장소 바깥(예: `~/.dailyart/keys/dailyart-ed25519.key`, mode 0600)에 둡니다.
//  · 서명이 없거나(404·다운로드 실패) 검증에 실패하면 데이터셋을 `.invalid` 로 거부하고
//    기존 캐시·번들은 그대로 둡니다. (반쪽 수용 없이 **서명 필수**)
//

import CryptoKit
import Foundation

enum DatasetSignature {
    /// 앱이 신뢰하는 Ed25519 공개키 (32바이트 raw → base64). 개인키가 아닙니다.
    /// 키 교체 시 `python3 ios/tools/sign_dataset.py public-key --key <개인키>` 로 얻은 값으로 바꾸고
    /// `daily-art.json.sig` 를 새 키로 다시 만듭니다.
    static let publicKeyBase64 = "63xqQ1rwLRw2s+klFXs2LnongU19LOrXJQoyGfdRGuo="

    /// 서명 파일 상한 (base64 88자 + 개행 여유). `RemoteFetchPolicy.maxSignatureBytes` 와 같은 값.
    static let maxSignatureFileBytes = 512

    /// Ed25519 서명 길이 (바이트).
    static let signatureByteCount = 64

    enum VerificationResult: String {
        case valid                // 서명 일치
        case publicKey            // 내장 공개키를 읽지 못함 (빌드 설정 오류)
        case signatureFormat      // base64·길이 문제 (빈 파일·잘린 서명·상한 초과)
        case invalidSignature     // 키는 정상인데 서명이 다름 (변조)
    }

    /// `.sig` 파일 본문(공백·개행 허용)을 검증합니다.
    static func verify(payload: Data, signatureFile: Data) -> VerificationResult {
        guard signatureFile.count <= maxSignatureFileBytes else { return .signatureFormat }
        let text = String(decoding: signatureFile, as: UTF8.self)
            .filter { !$0.isWhitespace }
        return verify(payload: payload, signatureBase64: text)
    }

    static func verify(payload: Data, signatureBase64: String) -> VerificationResult {
        guard let keyData = Data(base64Encoded: publicKeyBase64),
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: keyData)
        else { return .publicKey }

        guard !signatureBase64.isEmpty,
              let signature = Data(base64Encoded: signatureBase64),
              signature.count == signatureByteCount
        else { return .signatureFormat }

        return key.isValidSignature(signature, for: payload) ? .valid : .invalidSignature
    }

    /// 검증 결과를 화면에 띄우지 않고 로그·디버깅에만 쓰는 짧은 사유 문자열.
    static func detail(for result: VerificationResult) -> String? {
        switch result {
        case .valid: return nil
        case .publicKey: return "public_key"
        case .signatureFormat: return "signature_format"
        case .invalidSignature: return "signature"
        }
    }
}
