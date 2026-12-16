# AUTHENTIC: software bill of materials (SBOM)

Last updated 2026-12-15. This file must be updated with every dependency change. Licences were read from each package's own metadata (`.nuspec` license expression). The vulnerability scan is `dotnet list package --vulnerable --include-transitive` against nuget.org.

**Scan result (2026-12-15):** no known vulnerable packages in `Authentic.Api` or `Authentic.Api.Tests`. The test project used to pull in `System.Net.Http 4.3.0` and `System.Text.RegularExpressions 4.3.0` (GHSA-7jgj-8wvc-jh57, GHSA-cmhx-cq75-c4mj, High) through xunit 2.4.2 and Test.Sdk 17.6. Those were upgraded, and all 50 tests pass afterwards.

## iOS app (`Authenticatie/`)

Apple system frameworks, under the Apple SDK terms: SwiftUI, Observation, Foundation, CryptoKit, Security (Keychain), LocalAuthentication, AuthenticationServices, VisionKit, AVFoundation, UIKit, XCTest (tests only).

| Asset | Where | Licence |
|---|---|---|
| Inter typeface (glyph outlines converted to paths in the wordmark SVG/PNG) | `brand/`, `Authenticatie/Assets.xcassets/Wordmark*` | SIL OFL 1.1 (`brand/tools/Inter-LICENSE.txt`) |
| EUDI reference environment CA certificates `pidissuerca02_eu.der`, `pidissuerca02_ut.der` (test trust anchors, public certificates) | `Authenticatie/Resources/EUDI/` | Taken from EUDI Wallet Kit's test resources (Apache-2.0) |

### Swift packages (EU Digital Identity Wallet, added 2026-12-15)

One direct dependency, pinned to an exact version in `Authenticatie.xcodeproj`:

| Package | Version | Licence |
|---|---|---|
| [eudi-lib-ios-wallet-kit](https://github.com/eu-digital-identity-wallet/eudi-lib-ios-wallet-kit) (`EudiWalletKit`) | 1.1.1 (exact) | Apache-2.0 |

Transitive packages, as resolved by the EU reference wallet with Wallet Kit 1.3.2 (the project pins 1.1.1). Xcode writes the final list to `Package.resolved` on the first build; compare and update this table then.

| Package | Version | Licence |
|---|---|---|
| eu-digital-identity-wallet/eudi-lib-ios-iso18013-data-model | 1.0.0 | Apache-2.0 |
| eu-digital-identity-wallet/eudi-lib-ios-iso18013-data-transfer | 1.1.0 | Apache-2.0 |
| eu-digital-identity-wallet/eudi-lib-ios-iso18013-security | 1.1.0 | Apache-2.0 |
| eu-digital-identity-wallet/eudi-lib-ios-openid4vci-swift | 1.0.0 | Apache-2.0 |
| eu-digital-identity-wallet/eudi-lib-ios-openid4vp-swift | 1.0.0 | Apache-2.0 |
| eu-digital-identity-wallet/eudi-lib-ios-statium-swift | 1.0.1 | Apache-2.0 |
| eu-digital-identity-wallet/eudi-lib-ios-wallet-storage | 1.1.0 | Apache-2.0 |
| eu-digital-identity-wallet/eudi-lib-sdjwt-swift | 1.0.0 | Apache-2.0 |
| eu-digital-identity-wallet/SwiftCopyableMacro | 0.0.5 | Apache-2.0 |
| apple/swift-asn1 | 1.7.6 | Apache-2.0 |
| apple/swift-certificates | 1.21.2 | Apache-2.0 |
| apple/swift-collections | 1.7.7 | Apache-2.0 |
| apple/swift-crypto | 4.5.2 | Apache-2.0 |
| apple/swift-log | 1.17.2 | Apache-2.0 |
| apple/swift-log-oslog | 0.1.0 | Apache-2.0 |
| swiftlang/swift-syntax (macros, build time) | 602.0.0 | Apache-2.0 |
| airsidemobile/JOSESwift | 3.0.0 | Apache-2.0 |
| beatt83/jose-swift | 6.0.5 | Apache-2.0 |
| GigaBitcoin/secp256k1.swift | 0.24.0 | MIT |
| krzyzanowskim/CryptoSwift | 1.10.0 | zlib-style; **requires the acknowledgment** "This product includes software developed by the "Marcin Krzyzanowski" (http://krzyzanowskim.com/)." in the product documentation |
| SwiftyJSON/SwiftyJSON | 5.0.2 | MIT |
| scinfu/SwiftSoup | ≥ 2.6.0 (resolved by Xcode) | MIT |
| niscy-eudiw/SwiftCBOR | 0.7.0 | Unlicense (public domain) |
| dltastudio/zlib | 1.0.2 | MIT |

Build tools only, not shipped: apple/swift-docc-plugin, and secp256k1.swift's development plugins (SwiftFormat, lefthook, tuist), which are only used when that package is the root.

Apache-2.0 requires keeping the licence and NOTICE files when distributing: add an "Open-source licences" screen (or Settings bundle) listing these packages before App Store release (RELEASE_CHECKLIST.md).

**Not used:** the EU reference wallet app (`eudi-app-ios-wallet-ui`) is EUPL-1.2 (copyleft). None of its code or screens are copied into AUTHENTIC; only its public documentation was read for the service endpoints.

## Backend runtime (`server/src/Authentic.Api`, .NET 8)

Direct dependencies:

| Package | Version | Licence |
|---|---|---|
| Microsoft.AspNetCore.Authentication.JwtBearer | 8.0.11 | MIT |
| Npgsql.EntityFrameworkCore.PostgreSQL | 8.0.11 | PostgreSQL |
| Swashbuckle.AspNetCore | 6.9.0 | MIT |
| QRCoder (QR code SVG for login requests) | 1.6.0 | MIT |
| Fido2 (passkeys / WebAuthn, fido2-net-lib) | 4.3.3 | MIT |
| Microsoft.EntityFrameworkCore.Design (build-time only, PrivateAssets) | 8.0.11 | MIT |

Transitive dependencies (resolved; Fido2 4.3.3 raised Microsoft.Extensions.* to 9.0.0 and Microsoft.IdentityModel.* to 8.2.0 on 2026-12-15):

| Package | Version | Licence |
|---|---|---|
| Fido2.Models | 4.3.3 | MIT |
| Humanizer.Core | 2.14.1 | MIT |
| libsodium (native, via NSec) | 1.0.20.1 | ISC |
| Microsoft.Bcl.AsyncInterfaces | 6.0.0 | MIT |
| Microsoft.Bcl.Memory | 9.0.14 | MIT |
| Microsoft.Bcl.TimeProvider | 8.0.1 | MIT |
| Microsoft.CodeAnalysis.Analyzers | 3.3.3 | MIT |
| Microsoft.CodeAnalysis.Common | 4.5.0 | MIT |
| Microsoft.CodeAnalysis.CSharp | 4.5.0 | MIT |
| Microsoft.CodeAnalysis.CSharp.Workspaces | 4.5.0 | MIT |
| Microsoft.CodeAnalysis.Workspaces.Common | 4.5.0 | MIT |
| Microsoft.EntityFrameworkCore | 8.0.11 | MIT |
| Microsoft.EntityFrameworkCore.Abstractions | 8.0.11 | MIT |
| Microsoft.EntityFrameworkCore.Analyzers | 8.0.11 | MIT |
| Microsoft.EntityFrameworkCore.Relational | 8.0.11 | MIT |
| Microsoft.Extensions.ApiDescription.Server | 6.0.5 | MIT |
| Microsoft.Extensions.Caching.Abstractions | 8.0.0 | MIT |
| Microsoft.Extensions.Caching.Memory | 8.0.1 | MIT |
| Microsoft.Extensions.Configuration | 9.0.0 | MIT |
| Microsoft.Extensions.Configuration.Abstractions | 9.0.0 | MIT |
| Microsoft.Extensions.Configuration.Binder | 9.0.0 | MIT |
| Microsoft.Extensions.DependencyInjection | 9.0.0 | MIT |
| Microsoft.Extensions.DependencyInjection.Abstractions | 9.0.0 | MIT |
| Microsoft.Extensions.DependencyModel | 8.0.2 | MIT |
| Microsoft.Extensions.Diagnostics | 9.0.0 | MIT |
| Microsoft.Extensions.Diagnostics.Abstractions | 9.0.0 | MIT |
| Microsoft.Extensions.Http | 9.0.0 | MIT |
| Microsoft.Extensions.Logging | 9.0.0 | MIT |
| Microsoft.Extensions.Logging.Abstractions | 9.0.0 | MIT |
| Microsoft.Extensions.Options | 9.0.0 | MIT |
| Microsoft.Extensions.Options.ConfigurationExtensions | 9.0.0 | MIT |
| Microsoft.Extensions.Primitives | 9.0.0 | MIT |
| Microsoft.IdentityModel.Abstractions | 8.2.0 | MIT |
| Microsoft.IdentityModel.JsonWebTokens | 8.2.0 | MIT |
| Microsoft.IdentityModel.Logging | 8.2.0 | MIT |
| Microsoft.IdentityModel.Protocols | 7.1.2 | MIT |
| Microsoft.IdentityModel.Protocols.OpenIdConnect | 7.1.2 | MIT |
| Microsoft.IdentityModel.Tokens | 8.2.0 | MIT |
| Microsoft.OpenApi | 1.6.14 | MIT |
| Mono.TextTemplating | 2.2.1 | MIT |
| Npgsql | 8.0.6 | PostgreSQL |
| NSec.Cryptography | 25.4.0 | MIT |
| Swashbuckle.AspNetCore.Swagger | 6.9.0 | MIT |
| Swashbuckle.AspNetCore.SwaggerGen | 6.9.0 | MIT |
| Swashbuckle.AspNetCore.SwaggerUI | 6.9.0 | MIT |
| System.CodeDom | 4.4.0 | MIT (.NET Foundation, licence URL) |
| System.Collections.Immutable | 6.0.0 | MIT |
| System.Composition | 6.0.0 | MIT |
| System.Composition.AttributedModel | 6.0.0 | MIT |
| System.Composition.Convention | 6.0.0 | MIT |
| System.Composition.Hosting | 6.0.0 | MIT |
| System.Composition.Runtime | 6.0.0 | MIT |
| System.Composition.TypedParts | 6.0.0 | MIT |
| System.Diagnostics.DiagnosticSource | 9.0.0 | MIT |
| System.Formats.Cbor | 9.0.24 | MIT |
| System.IdentityModel.Tokens.Jwt | 7.1.2 | MIT |
| System.IO.Pipelines | 6.0.3 | MIT |
| System.Reflection.Metadata | 6.0.1 | MIT |
| System.Runtime.CompilerServices.Unsafe | 6.0.0 | MIT |
| System.Text.Encoding.CodePages | 6.0.0 | MIT |
| System.Threading.Channels | 6.0.0 | MIT |

The runtime platform is the .NET 8 runtime and ASP.NET Core (MIT). The database is PostgreSQL 16 (PostgreSQL licence).

## Backend tests (`server/tests/Authentic.Api.Tests`, not shipped)

| Package | Version | Licence |
|---|---|---|
| Microsoft.AspNetCore.Mvc.Testing | 8.0.11 | MIT |
| Microsoft.Extensions.TimeProvider.Testing | 8.10.0 | MIT |
| Microsoft.NET.Test.Sdk | 17.12.0 | MIT |
| xunit | 2.9.2 | Apache-2.0 |
| xunit.runner.visualstudio | 2.8.2 | Apache-2.0 |
| coverlet.collector | 6.0.2 | MIT |

## Tooling (not shipped)

| Tool | Version | Licence |
|---|---|---|
| dotnet-ef | 8.0.11 | MIT |
| Playwright + Chromium (preview renders in `docs/preview/`) | preinstalled | Apache-2.0 / BSD-3-Clause |

## Evaluated, not included

See `docs/OPEN_SOURCE_EVALUATION.md`. Planned next: OpenIddict (Apache-2.0) and Fido2NetLib (MIT). Avoided: Zitadel (AGPL-3.0), SuperTokens `ee/` (proprietary), the FacePlugin SDKs (proprietary binaries), and Proton Authenticator code (GPL-3.0, reference only). NL Wallet (EUPL-1.2) can only be integrated as a separate verifier service: there is no iOS SDK.

## SDKs (`sdk/`)

| Component | Dependencies | Licence notes |
|---|---|---|
| `sdk/node` (server helper, example backend) | none (Node 18+ built-ins) | own code |
| `sdk/web` (button + QR widget) | none | own code |
| `sdk/swift/AuthenticLogin` (Swift package for the Diro app) | none (Foundation, SwiftUI) | own code |
| `sdk/id-authic-org` (fallback page) | none | own code |
| `sdk/web/test/browser-e2e.cjs` (test only, not shipped) | jsQR 1.4.0, Playwright | Apache-2.0 |

## Third-party service

| Service | Use | Notes |
|---|---|---|
| logo.dev | Company logos in the app (`img.logo.dev`) | Publishable key only (`pk_…`, Info.plist). The secret key is never used or stored. Free-tier terms ask for attribution; the Security Settings footer credits logo.dev. The user can turn logos off. |
