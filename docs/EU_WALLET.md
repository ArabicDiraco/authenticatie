# EU Digital Identity Wallet in AUTHENTIC

AUTHENTIC holds EU Digital Identity documents (Personal ID / PID, mobile driving licence) and shares them with verifiers. It is built on **EUDI Wallet Kit 1.1.1** (Apache-2.0), the iOS library behind the EU reference wallet. The screens are AUTHENTIC's own, in the Diro style.

The EU reference wallet *app* (`eudi-app-ios-wallet-ui`) is EUPL-1.2 (copyleft). Its code is **not** used. Copying it would require publishing AUTHENTIC's source under EUPL-1.2.

## What the user can do

| Where | What |
|---|---|
| Home › Quick actions › **EU Wallet**, or Profile › EU Wallet | See the documents on this iPhone, open one (details hidden until "Show details"; hidden in screenshots and recordings), remove it |
| EU Wallet › **Add a document** | Ask the issuer for a PID or mDL. The issuer's own login page opens (OpenID4VCI authorization code flow, PAR, DPoP) |
| Scan QR, or a link from another app: `openid-credential-offer://…` | An issuer's credential offer: shows the issuer and documents, asks for the transaction code if the offer needs one |
| Scan QR, or a link: `openid4vp://`, `eudi-openid4vp://`, `mdoc-openid4vp://`, `haip-vp://`, or https with `client_id` + `request_uri` | A verifier's request (OpenID4VP): shows who asks, whether the EU trusted list vouches for them, and every requested detail. Optional details can be switched off. Nothing is sent until Face ID |

## Security choices

- **Keys:** made by the kit in the Secure Enclave; private keys never leave the iPhone. Documents are stored in the Keychain under the service name `org.authic.eudi`.
- **User authentication:** `userAuthenticationRequired: true`, so the kit asks for Face ID or the passcode before every issuance and every share.
- **Verifier trust:** `readerTrustPolicy: .enforce`. A verifier whose certificate does not chain to the EU trusted lists is refused, and the screen says nothing was shared. A verifier using a plain redirect URI (no certificate) gets an orange "identity not confirmed" warning.
- **Issuer trust:** `defaultPolicy: .enforce` and `requireSignedMetadata: true`, so documents from untrusted issuers are rejected.
- **Status lists:** `statusTrustPolicy: .warning`, because the EU *test* lists may not cover revocation-list signers. Set `.enforce` for production.
- **Transaction data:** none is accepted (the kit default), so a payment-style request carrying `transaction_data` is rejected rather than shown generically.
- **Locked app:** wallet sheets never appear over the lock screen, the same rule as login approvals.
- **Redirects:** after sharing, only an https redirect from the verifier is opened.

## Configuration

`Config/Info.plist`. Empty values mean the EU reference **test** services:

| Key | Default | Meaning |
|---|---|---|
| `EUDIIssuerURL` | `https://issuer.eudiw.dev` | Issuer behind "Add a document" |
| `EUDIWalletProviderURL` | `https://wallet-provider.eudiw.dev` | Issues the wallet instance and key attestations the issuer requires |
| `EUDIClientId` | `eudiw-abca` | OAuth client id sent to issuers. Must equal the `sub` in the wallet provider's attestation; the EU test wallet provider always uses `eudiw-abca`. With your own wallet provider, use the id it signs |

The authorization redirect is `authentic://eudi-authorization`, on AUTHENTIC's existing URL scheme. The trust anchors are `Authenticatie/Resources/EUDI/pidissuerca02_*.der`, the EU reference development CA.

While the test services are configured, the wallet screen shows a banner: test documents have no legal value.

## Not verified yet (must do on a Mac)

This code was written against the Wallet Kit 1.3.2 sources (pinned to 1.1.1, same API, for Swift 6.3), but it has **not been compiled or run**: there is no Mac in this environment.

1. Open the project in Xcode 26.4 or newer. The project pins Wallet Kit 1.1.1 (`swift-tools-version: 6.3.3`): 1.2.0 and later declare 6.4, which no released Xcode 26 has (26.6 ships Swift 6.3.3). 1.1.1 → 1.3.2 is bug fixes only; move up once an Xcode with Swift 6.4 is out. Let Xcode resolve the packages, fix any compile errors, then commit `Package.resolved` and update `SBOM.md`.
2. `WalletProviderClient` imports `OpenID4VCI` and `JOSESwift`, which come in through Wallet Kit. If Xcode will not import them, add those two products to the target from the resolved packages.
3. Test against the EU test services:
   - **Add a document:** add a PID. If the issuer answers `invalid_client` ("Client Attestation subject ('sub') must match the request 'client_id'"), the client id doesn't match the wallet provider's attestation. If it rejects the redirect URI, the EU test issuer needs AUTHENTIC registered as a client. Ask the EUDI team, or run your own issuer from `eudi-srv-pid-issuer`.
   - **Credential offer:** scan an offer QR from <https://issuer.eudiw.dev/credential_offer>.
   - **Share:** scan a request QR from <https://verifier.eudiw.dev>. Then check the verifier name, the trust badge and the optional toggles, that Face ID appears, and that the verifier shows the result.
4. Run `WalletLinkTests`.

## Going live (owner decisions)

- **Wallet provider:** a production wallet needs a certified wallet provider (wallet unit attestation, App Attest) and certification under the EUDI Wallet regulations. AUTHENTIC cannot use the EU test wallet provider in production.
- **Trust:** production trust lists (LoTE) and production CA anchors replace the test certificates. Revocation checking goes on and `statusTrustPolicy` becomes `.enforce`.
- **Proximity:** proximity sharing (ISO 18013-5 over Bluetooth, showing a QR at a counter) is supported by the kit but not built into AUTHENTIC yet.
- **Licences:** add an open-source licences screen listing the packages in `SBOM.md`. CryptoSwift requires an acknowledgment in the product documentation.
