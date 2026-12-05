# Architecture and decisions

The specification is authoritative. The intended release architecture is a single Kotlin Multiplatform shared module, initially targeting macOS arm64, iOS arm64 and iOS simulator arm64, with native SwiftUI interfaces and a small Swift-facing facade. A single session owner serializes lifecycle and supported commands. Acquisition, decoding, thermometry, measurements and display are distinct; display palettes do not alter temperature data. Device-specific adapters implement transport interfaces; no proprietary Android binaries ship in the app.

## Decisions

- **2026-12-04 — Evidence before interpretation.** A captured UYVY frame supports separating a preview and candidate big-endian sensor plane. Units, calibration and device-specific commands remain unverified. Symbol names and archive entries are leads, not a protocol; no generic device writes or inferred temperatures are exposed.
- **2026-12-04 — macOS first; mobile is a separate gate.** Start with AVFoundation enumeration and investigate whether it preserves required payload, then consider a narrow native adapter if evidence warrants it. An iOS simulator or Mac build cannot prove mobile USB support.
- **2026-12-04 — Shared decoding after recording evidence.** The owner-supplied recording supports a narrowly scoped KMP decoder for the observed layout. Native capture retains row stride and timing separately. The decoder does not assert that candidate values are calibrated measurements.
- **2026-12-04 — Private research data stays local.** APKs, raw captures and device descriptors go into ignored directories. Public fixtures must be independently generated or sanitized with recorded provenance.

## Risk register

| Risk | Impact / mitigation |
|---|---|
| Proprietary protocol and calibration | Incorrect readings; compare independently captured frames and reference values before enabling thermometry. |
| AVFoundation changes or strips raw data | Display may work without radiometry; compare source captures and advertised formats. |
| Device interface ownership and Apple restrictions | Verify on each real device and signed configuration; document exact failure. |
| Unavailable reference binary or hardware | No validated protocol or Gate A/B/C; maintain reproducible tooling and prioritize owner inputs. |
| Captures contain identifiers | Keep ignored locally; sanitize explicitly before publication. |
