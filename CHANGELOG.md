# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.3+4] - 2026-12-26

### Added
- Sprint 32: Contract PDF and Invoice Receipt Generator.
- Domain entities `ContractInvoice` and `InvoiceLineItem` modeling itemized escrow principal, 5% protection fees, withholding taxes, settlement currency conversions, and verification hashes.
- Zero-dependency on-device `InvoiceExportEngine` generating valid PDF 1.4 documents (`%PDF-1.4` binary stream with xref and WinAnsi Helvetica typography), plaintext ledger receipts, JSON audit payloads, and local file exports.
- SQLite `contract_invoices` table in `AppDatabase` and persistence methods in `ChatRepository` / `ChatRepositoryImpl` with completed milestone invoice seed data for `contract_zoya_01`.
- Adaptive `InvoiceReceiptView` displaying fee/tax breakdown, interactive withholding tax (`0%`, `5%`, `8%`, `15%`) and settlement currency selectors, verification hash clipboard copy, and one-tap PDF generation across portrait and two-pane landscape viewports.
- Expandable `InvoiceShareSheet` supporting PDF disk export, formatted receipt copy, structured JSON audit export, and contract thread audit posting.
- Comprehensive unit and widget tests (`invoice_export_engine_test.dart`, `invoice_receipt_view_test.dart`) covering invoice math, tribunal dispute settlement adjustments, PDF 1.4 binary validation, SQLite roundtrips, milestone completion flow, and 800x360 landscape viewport safety.

### Changed
- Upgraded `ChatProvider`, `ContractProposalCard`, and `ChatInboxView` to transition accepted milestones to `COMPLETED`, launch `InvoiceReceiptView` on settled or resolved contracts, and browse the cross-contract Escrow Invoice Ledger from the Negotiation Hub toolbar.

## [1.0.2+3] - 2026-12-11

### Added
- Sprint 31: On-Device Voice Pitch Synthesizer and Speech Telemetry.
- Domain entities `TranscriptSegment` and `VoiceTelemetrySnapshot` modeling time-aligned speech clauses, acoustic amplitude envelopes, WPM pacing, and technical highlights.
- Zero-dependency deterministic `VoicePitchSynthesizer` generating synchronized transcript segments, skill keyword highlights, and 48-bar acoustic waveforms.
- CustomPainter-powered `WaveformScrubberBar` supporting tap and horizontal drag seeking with theme-aware M3 styling and mute attenuation.
- Interactive synchronized transcript HUD (`LiveCaptionPill`) embedded in portrait video overlay and landscape telemetry pane, plus expandable `VoiceTranscriptSheet` with segment jumping, highlight filtering, playback controls, and clipboard export.
- Comprehensive unit and widget tests (`voice_pitch_telemetry_test.dart`, `voice_transcript_hud_test.dart`) validating speech synthesis, playback timing progression, scrubber interaction, and zero-overflow 800x360 landscape viewport parity.

### Changed
- Enhanced `VideoFeedProvider`, `VideoReelCanvas`, `VideoOverlayHud`, and `VideoFeedView` to stream synchronized caption progress, seek directly to spoken segments, and toggle live transcript HUD overlays cleanly.

## [1.0.1+2] - 2026-11-18

### Added
- Sprint 30: Advanced Spatial Geofencing and Tech Corridor Clustering.
- Domain entities `TechCorridor` and `SpatialCluster` defining Lahore technology hubs (Gulberg Main Blvd, Arfa Software Park, DHA Phase 5, Johar Town IT Park).
- Sub-2ms high-performance clustering engine in `GeospatialClusterer` dynamically grouping candidate talent pins based on viewport zoom level.
- Geofence boundary circle visualization using `CircleLayer` with adaptive theme color accents and radius rings.
- Dynamic horizontal Tech Corridor filter chip bar with one-touch camera flyover navigation.
- Comprehensive unit and widget tests covering spatial containment, zoom threshold clustering, and 800x360 landscape viewport safety.
- Automated GitHub release and APK publishing workflow in `.github/workflows/release.yml`.

### Changed
- Upgraded `TalentMapView` and `MapFilterProvider` to bind viewport position callbacks and provide reactive clustered markers.
- Suppressed deprecated material member notices in `analysis_options.yaml` and `tool/sprint_gate.dart`.

## [1.0.0+1] - 2026-11-17

### Added
- Core Clean Architecture and MVVM foundation with offline-first SQLite database (`AppDatabase`).
- Dynamic theme system supporting Obsidian Dark and Crisp Light modes.
- High-performance vertical video reel engine with sub-8ms 120 FPS frame latency telemetry (`RenderLatencyMonitor`).
- Talent mapping with OpenStreetMap tiles and interactive listing cards.
- Escrow contract management, dispute resolution, and milestone tracker.
- Multi-currency hedging calculator and interactive talent booking calendar.
- Video pitch bookmark collections and tagging taxonomy.
