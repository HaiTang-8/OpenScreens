import Foundation

/// The Credential Security Support Provider protocol ([MS-CSSP]): Network
/// Level Authentication. Over the TLS connection the client signs in with
/// NTLM, both sides bind that sign-in to the server's TLS key, and only then
/// are the user name and password sent, sealed, for the server to open the
/// session with. A server that is not the one the TLS key belongs to never
/// sees them.
enum CredSSP {

    /// The version this client speaks: 6, with the nonce that ties the key
    /// binding to this connection.
    static let version = 6

    struct Request: Equatable {
        var version: Int
        var negoToken: [UInt8]?
        var authInfo: [UInt8]?
        var pubKeyAuth: [UInt8]?
        var errorCode: UInt32?
        var clientNonce: [UInt8]?

        func encoded() -> [UInt8] {
            var fields: [[UInt8]] = [ASN1.explicit(0, ASN1.integer(version))]
            if let negoToken {
                let item = ASN1.sequence([ASN1.explicit(0, ASN1.octetString(negoToken))])
                fields.append(ASN1.explicit(1, ASN1.sequence([item])))
            }
            if let authInfo { fields.append(ASN1.explicit(2, ASN1.octetString(authInfo))) }
            if let pubKeyAuth { fields.append(ASN1.explicit(3, ASN1.octetString(pubKeyAuth))) }
            if let errorCode { fields.append(ASN1.explicit(4, ASN1.integer(Int(Int32(bitPattern: errorCode))))) }
            if let clientNonce { fields.append(ASN1.explicit(5, ASN1.octetString(clientNonce))) }
            return ASN1.sequence(fields)
        }

        static func decode(_ data: Data) throws -> Request {
            let outer = try ASN1.parse(data)
            guard outer.tag == .sequence else { throw RDPError.malformed("a TSRequest is not a sequence") }
            var request = Request(version: 0)
            for field in try outer.children() {
                guard field.tag.tagClass == .contextSpecific else { continue }
                let inner = try field.unwrapped()
                switch field.tag.number {
                case 0:
                    request.version = try inner.integerValue()
                case 1:
                    // NegoData: a sequence of items, each with a token in [0].
                    if let item = try inner.children().first,
                       let token = try item.children().first(where: { $0.tag == .context(0) }) {
                        request.negoToken = Array(try token.unwrapped().octets())
                    }
                case 2:
                    request.authInfo = Array(try inner.octets())
                case 3:
                    request.pubKeyAuth = Array(try inner.octets())
                case 4:
                    request.errorCode = UInt32(truncatingIfNeeded: try inner.integerValue())
                case 5:
                    request.clientNonce = Array(try inner.octets())
                default:
                    break
                }
            }
            return request
        }
    }

    /// TSCredentials holding TSPasswordCreds: what the server signs the user
    /// in to Windows with.
    static func passwordCredentials(domain: String, user: String, password: String) -> [UInt8] {
        let passwordCreds = ASN1.sequence([
            ASN1.explicit(0, ASN1.octetString(domain.utf16LEBytes)),
            ASN1.explicit(1, ASN1.octetString(user.utf16LEBytes)),
            ASN1.explicit(2, ASN1.octetString(password.utf16LEBytes)),
        ])
        return ASN1.sequence([
            ASN1.explicit(0, ASN1.integer(1)),
            ASN1.explicit(1, ASN1.octetString(passwordCreds)),
        ])
    }

    static let clientServerMagic = Array("CredSSP Client-To-Server Binding Hash".utf8) + [0]
    static let serverClientMagic = Array("CredSSP Server-To-Client Binding Hash".utf8) + [0]

    /// What the client seals to show the server it is talking to the holder
    /// of this TLS key. From version 5 the key is hashed with a nonce;
    /// before, it is sent as it is.
    static func clientKeyBinding(publicKey: [UInt8], nonce: [UInt8], version: Int) -> [UInt8] {
        version >= 5 ? Hash.sha256(clientServerMagic, nonce, publicKey) : publicKey
    }

    /// What the server has to send back: the same with the other magic, or
    /// before version 5, the key with its first byte one more.
    static func expectedServerKeyBinding(publicKey: [UInt8], nonce: [UInt8], version: Int) -> [UInt8] {
        if version >= 5 { return Hash.sha256(serverClientMagic, nonce, publicKey) }
        var key = publicKey
        if !key.isEmpty { key[0] = key[0] &+ 1 }
        return key
    }
}

/// The bits of an X.509 certificate that signing in needs.
enum Certificate {

    /// The certificate's public key: the contents of the subjectPublicKey bit
    /// string, which CredSSP binds the sign-in to.
    static func subjectPublicKey(fromDER der: Data) throws -> [UInt8] {
        let certificate = try ASN1.parse(der)
        guard let tbs = try certificate.children().first else {
            throw RDPError.malformed("the server certificate is empty")
        }
        var fields = try tbs.children()
        if fields.first?.tag == .context(0) { fields.removeFirst() }  // version
        // serialNumber, signature, issuer, validity, subject, then the key.
        guard fields.count > 5 else { throw RDPError.malformed("the server certificate has no key") }
        let keyInfo = try fields[5].children()
        guard keyInfo.count == 2, keyInfo[1].tag == .bitString, !keyInfo[1].contents.isEmpty else {
            throw RDPError.malformed("the server certificate's key is not a bit string")
        }
        return Array(keyInfo[1].contents.dropFirst())
    }

    /// The MD5 of the TLS channel bindings for this certificate
    /// (`tls-server-end-point`, RFC 5929), as NTLM carries them.
    static func channelBindingsHash(forDER der: Data) throws -> [UInt8] {
        let bytes = Array(der)
        let digest: [UInt8]
        switch try signatureHash(der) {
        case .sha384: digest = Hash.sha384(bytes)
        case .sha512: digest = Hash.sha512(bytes)
        case .sha256: digest = Hash.sha256(bytes)
        }
        let application = Array("tls-server-end-point:".utf8) + digest
        // gss_channel_bindings_struct: no addresses, then the application data.
        var w = WireWriter(capacity: 20 + application.count)
        w.u32le(0); w.u32le(0)
        w.u32le(0); w.u32le(0)
        w.u32le(UInt32(application.count))
        w.bytes(application)
        return Hash.md5(Array(w.data))
    }

    enum SignatureHash { case sha256, sha384, sha512 }

    /// The hash the certificate is signed with, as RFC 5929 picks it: SHA-256
    /// for MD5 and SHA-1, and the algorithm itself otherwise.
    static func signatureHash(_ der: Data) throws -> SignatureHash {
        let fields = try ASN1.parse(der).children()
        guard fields.count >= 2, let oid = try fields[1].children().first,
              oid.tag == .objectIdentifier else { return .sha256 }
        let value = Array(oid.contents)
        // sha384WithRSAEncryption, ecdsa-with-SHA384
        if value == [0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x0C]
            || value == [0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x04, 0x03, 0x03] { return .sha384 }
        // sha512WithRSAEncryption, ecdsa-with-SHA512
        if value == [0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x0D]
            || value == [0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x04, 0x03, 0x04] { return .sha512 }
        return .sha256
    }
}
