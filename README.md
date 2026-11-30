# 橘猫陪读 iOS

**English** | [简体中文](README.zh-CN.md)

橘猫陪读 (Júmāo Péidú) is a native iPhone AI reading companion for Kindle + KOReader. The iPhone hosts a small local HTTP server, receives the current page from a KOReader plugin, listens with Apple Speech, streams answers from OpenCode Go, and reads them aloud with Edge TTS (falling back to Apple's system voice).

> This repository contains the **iPhone app only**.
> The Kindle/KOReader side lives at [successcw/koreader-ai-reading](https://github.com/successcw/koreader-ai-reading).

## Features

- **Push-to-talk**: tap the mic to start, tap again to send. No always-on VAD cutting off the first or last syllable.
- **Stop answering**: while the cat is thinking or speaking, tap the stop button to cancel the LLM stream and TTS.
- **Tencent Cloud one-sentence ASR**: optional, better Chinese accuracy; falls back to Apple Speech when no keys are configured.
- **Local HTTP bridge**: receives book, chapter, page, progress, and page text from KOReader.
- **LAN discovery**: answers the Kindle plugin's UDP discovery on port `8791`; after returning to the foreground and once its server is ready, sends a wake packet on UDP `8792` so the Kindle sends the current page at once.
- **OpenCode Go streaming**: `https://opencode.ai/zen/go/v1`, default model `deepseek-v4.1-flash`.
- **Edge TTS**: sentence-by-sentence synthesis, so the first sentence starts before the full answer is written.
- **AirPods output**: keeps the iPhone microphone for ASR and routes playback to AirPods when connected.
- **Smooth text reveal**: buffered text updates, no per-token jitter.
- **Cat UI**: custom app icon and background.

## Demo

<a href="docs/media/promo-zh.mp4"><img src="docs/media/promo-zh.gif" width="640" alt="Reading Companion demo"></a>

[Watch the 45-second promo (MP4)](docs/media/promo-zh.mp4)


## Tested

| Item | Value |
|---|---|
| iPhone | **iPhone 13 Pro Max** |
| iOS | 27.2 |
| Xcode | 27.0 |
| KOReader | 2026.07.1 (optional Kindle side) |

Requires iOS 17+. The simulator builds without signing; a real device needs an Apple ID/team.

## Build and run

```bash
cd reading-companion-ios
xcodegen generate        # optional; project is also committed
open ReadingCompanion.xcodeproj
```

In Xcode:

1. Select your Team under Signing & Capabilities.
2. Pick your iPhone.
3. Run.

Simulator build:

```bash
xcodebuild -project ReadingCompanion.xcodeproj \
  -scheme ReadingCompanion \
  -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  CODE_SIGNING_ALLOWED=NO build
```

Free Apple ID signing expires after 7 days. TestFlight/App Store requires the paid Apple Developer Program.

## What you need to apply for

| Credential | Required? | Where to get it |
|---|---|---|
| **OpenCode Go API key** | Yes, for AI replies | https://opencode.ai/ |
| **Tencent Cloud SecretId + SecretKey** | Optional, recommended for better Chinese ASR | Enable **一句话识别** at https://console.cloud.tencent.com/asr, then create keys at https://console.cloud.tencent.com/cam/capi |
| Apple Developer team | Real-device signing only; a free Apple ID works | Xcode → Signing & Capabilities |

- Tencent Cloud 一句话识别 has **5,000 free calls/month**; pricing: https://cloud.tencent.com/document/product/1093/35686/
- Use the Tencent Cloud ASR `SecretId` / `SecretKey`, **not** the TRTC `SDKAppID`.
- The `Token` in App Settings is only a local shared secret between the app and the Kindle plugin. It is not a cloud key. Default `change-me`; change it in both places if you want.
- Apple Speech and Edge TTS need no key.

## App settings

- **API Key**: OpenCode Go key, stored in the iOS Keychain.
- **Model**: default `deepseek-v4.1-flash`.
- **Port**: default `8790`.
- **Token**: default `change-me`; must match the Kindle plugin config.
- **TTS**: Edge voice selector (Xiaoxiao, Yunxi, Xiaoyi, Yunjian, Xiaobei) plus system fallback.
- **Tencent ASR**: SecretId / SecretKey / region, stored in the Keychain. Leave blank to use Apple Speech. Enable **一句话识别** in the Tencent Cloud console (5,000 free calls/month).

Base URL is fixed to:

```text
https://opencode.ai/zen/go/v1
```

The app uses `/chat/completions` and sends the required `x-opencode-session` header.

## Kindle connection

1. iPhone opens Personal Hotspot.
2. Kindle joins that hotspot.
3. The Kindle plugin broadcasts `READING_COMPANION_DISCOVER_V1` on UDP `8791`; the app replies with the current subnet address.
4. If router broadcast isolation blocks discovery, copy the address shown in the app into the plugin's `config.lua`.

## Privacy

- The app receives the current page text from your Kindle and sends it to OpenCode Go for inference.
- When Tencent ASR is configured, the recorded utterance is sent to Tencent Cloud for transcription; otherwise Apple Speech handles it.
- Edge TTS sends the answer text to Microsoft's Edge TTS service.
- API keys live in the Keychain; no key is committed to this repository.
- No books, personal images, or account credentials are included in the repo.

## Known limitations

- iOS may suspend the local server when the app is backgrounded; keep the app in the foreground.
- iPhone Personal Hotspot does not broadcast continuously; Kindle must connect while it is discoverable.
- Edge TTS is an unofficial endpoint and can change; the app falls back to Apple's system TTS.
- Apple Speech accuracy depends on language pack, microphone distance, and noise.
- Tencent one-sentence ASR accepts up to 60 seconds / 3 MB per request; longer speech must be split.
- This is a prototype, not an App Store-ready product.

## License

MIT for the app code (see `LICENSE`).
`Vendor/SwiftEdgeTTS` is MIT; see its own license and `THIRD_PARTY.md`.
