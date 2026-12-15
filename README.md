<div align="center">
  <img src="assets/icon_foreground.png" alt="UntisPlus icon" width="120" />

  <h1>UntisPlus</h1>

  <p>
    <strong>A modern, private-by-default WebUntis client for Android and iOS.</strong><br />
    Timetables, substitutions, exams, homework, widgets, and optional on-device AI — built with Flutter and Material 3 Expressive.
  </p>

  <p>
    <a href="https://github.com/ninocss/UntisPlus/releases/latest"><img src="https://img.shields.io/github/v/release/ninocss/UntisPlus?style=flat-square&logo=github&color=BA3D00" alt="Latest release"></a>
    <a href="https://github.com/ninocss/UntisPlus/releases"><img src="https://img.shields.io/github/downloads/ninocss/UntisPlus/total?style=flat-square&color=6750A4" alt="Total downloads"></a>
    <a href="https://github.com/ninocss/UntisPlus/stargazers"><img src="https://img.shields.io/github/stars/ninocss/UntisPlus?style=flat-square&logo=github" alt="GitHub stars"></a>
    <a href="https://github.com/ninocss/UntisPlus/network/members"><img src="https://img.shields.io/github/forks/ninocss/UntisPlus?style=flat-square&logo=github" alt="GitHub forks"></a>
    <a href="https://github.com/ninocss/UntisPlus/issues"><img src="https://img.shields.io/github/issues/ninocss/UntisPlus?style=flat-square&logo=github" alt="Open issues"></a>
    <a href="LICENSE"><img src="https://img.shields.io/github/license/ninocss/UntisPlus?style=flat-square" alt="MIT license"></a>
  </p>

  <p>
    <a href="#install"><strong>Install</strong></a>
    &nbsp;&bull;&nbsp;
    <a href="#screenshots">Screenshots</a>
    &nbsp;&bull;&nbsp;
    <a href="#features">Features</a>
    &nbsp;&bull;&nbsp;
    <a href="#build-from-source">Build</a>
    &nbsp;&bull;&nbsp;
    <a href="https://github.com/ninocss/UntisPlus/discussions">Discussions</a>
    &nbsp;&bull;&nbsp;
    <a href="https://github.com/ninocss/UntisPlus/issues/new/choose">Report a bug</a>
  </p>
</div>

---

## Screenshots

<div align="center">
  <table>
    <tr>
      <td align="center"><img src="assets/github/timetable-day.png" width="220" alt="Daily timetable"></td>
      <td align="center"><img src="assets/github/timetable-week.png" width="220" alt="Weekly timetable"></td>
      <td align="center"><img src="assets/github/lesson-details.png" width="220" alt="Lesson details"></td>
    </tr>
    <tr>
      <td align="center"><sub>Daily timetable</sub></td>
      <td align="center"><sub>Weekly timetable</sub></td>
      <td align="center"><sub>Lesson details</sub></td>
    </tr>
    <tr>
      <td align="center"><img src="assets/github/ai-assistant.png" width="220" alt="AI assistant"></td>
      <td align="center"><img src="assets/github/school-info.png" width="220" alt="School announcements"></td>
      <td align="center"><img src="assets/github/settings.png" width="220" alt="Settings"></td>
    </tr>
    <tr>
      <td align="center"><sub>AI assistant</sub></td>
      <td align="center"><sub>School info</sub></td>
      <td align="center"><sub>Settings</sub></td>
    </tr>
  </table>
</div>

## Features

### Everyday school workflow
- **Expressive timetables** — clean daily and weekly views with lesson details, live progress indicators, and gesture navigation.
- **Instant schedule updates** — substitutions, cancellations, room and teacher changes, and absences unified in one view.
- **Schoolwork & announcements** — track homework, exams, grades, notes, and official school messages without switching apps.
- **Free room & teacher finder** — check availability by room, teacher, or period.
- **Multi-account isolation** — keep student and teacher profiles cleanly separated with account-scoped data and settings.

### AI & Privacy
- **AI on your terms** — run supported local GGUF models directly on-device, or connect your own provider (OpenAI-compatible endpoints, Gemini, Claude, Ollama, or DeepSeek).

> [!IMPORTANT]
> **Private by default:** Credentials, timetables, and offline caches stay on your device. Local AI models process everything on-device; remote AI providers only receive data if you explicitly configure and invoke them.

### Design & Platform integration
- **Deep personalization** — Material You dynamic colors, dark and AMOLED themes, custom backgrounds, and multiple visual styles.
- **Always in sync** — notifications, alarms, background refresh, Live Activities, and customizable Android & iOS home widgets.

| Platforms | Languages | Latest release | License |
|---|---|---|---|
| Android & iOS | English, German, Spanish, French | [Latest release](https://github.com/ninocss/UntisPlus/releases/latest) | [MIT](LICENSE) |

## Install

### Android

Download the latest APK from [GitHub Releases](https://github.com/ninocss/UntisPlus/releases/latest) and open it on your device.

### iOS (AltStore)

1. Install [AltStore Classic](https://faq.altstore.io/altstore-classic) via AltServer, or use [AltStore PAL](https://faq.altstore.io/altstore-pal) in the EU.
2. Add the UntisPlus source URL:

   ```text
   [https://raw.githubusercontent.com/ninocss/untisplus/main/altstore/source.json](https://raw.githubusercontent.com/ninocss/untisplus/main/altstore/source.json)
   ```

3. Install UntisPlus and sign it with your Apple ID.

<div align="center">
  <a href="https://altstore.io/source/raw.githubusercontent.com/ninocss/untisplus/main/altstore/source.json?app=com.ninocss.untisplus">
    <img src="assets/altstore-download-light.png" alt="Add UntisPlus to AltStore" width="245">
  </a>
</div>

> [!WARNING]
> **Legacy TrollStore IPA:** An older TrollStore build is still available under [Releases](https://github.com/ninocss/UntisPlus/releases), but it is no longer maintained for modern iOS versions and depends on device-specific CoreTrust compatibility.

## Automated releases

In GitHub Actions, run **Release** manually and enter a version tag such as `v5.8.0`, or push a `vX.Y.Z` tag. The workflow publishes a signed universal Android APK, signed ABI-specific APKs, and a TrollStore-compatible IPA. Gemini 4 Hydrogen generates the release notes from commit titles.

The workflow requires the repository secrets `ANDROID_KEYSTORE_BASE64`, `KEY_ALIAS`, `KEY_PASSWORD`, `KEY_STORE_PASSWORD`, `WISHKIT_API_KEY`, and `GEMINI_API_KEY`. The IPA uses the repository's TrollStore packaging script and is not signed for the App Store or AltStore.

## Build from source

**Requirements:** Flutter SDK `3.11+`, a configured Android Studio or Xcode toolchain, and a WebUntis account/school server.

```bash
git clone [https://github.com/ninocss/UntisPlus.git](https://github.com/ninocss/UntisPlus.git)
cd UntisPlus
flutter pub get
flutter run
```

Run tests without compiling the optional local AI runtime:

```powershell
pwsh -File tool/test_without_local_ai.ps1
```

<details>
<summary><strong>Project layout & current engineering focus</strong></summary>

<br>

- `lib/features` — feature-sliced application modules
- `lib/core` — shared utilities, models, and core infrastructure
- `lib/screens` — platform-specific screens
- `lib/services` — background sync, local storage, and native integrations

**In progress:** Broader Riverpod migration (🚧). Track planned work in the [issue tracker](https://github.com/ninocss/UntisPlus/issues) or follow changes on the [releases page](https://github.com/ninocss/UntisPlus/releases).

</details>

## Contributing & Community

Contributions, translations, bug reports, and feature ideas are always welcome.

1. Fork the repository and create a feature branch.
2. Implement your changes and run the relevant test suite.
3. Open a pull request against `main` with a clear summary.

Use the [issue templates](https://github.com/ninocss/UntisPlus/issues/new/choose) for bug reports and feature requests. For security issues, please read [SECURITY.md](SECURITY.md).

## Support & Credits

Built by [ninocss](https://github.com/ninocss) (Founder & developer) and [OseMine](https://github.com/OseMine) (Developer).

If UntisPlus makes your school day easier, starring the repo helps others discover it — or you can support development directly:

<p>
  <a href="https://github.com/sponsors/ninocss"><img src="https://img.shields.io/badge/Sponsor-GitHub-EA4AAA?style=for-the-badge&logo=githubsponsors&logoColor=white" alt="Sponsor on GitHub"></a>
  <a href="https://ko-fi.com/nino161er"><img src="https://img.shields.io/badge/Support-Ko--fi-FF5E5B?style=for-the-badge&logo=ko-fi&logoColor=white" alt="Support on Ko-fi"></a>
</p>

<details>
<summary><strong>Star history</strong></summary>

<br>

<div align="center">
  <a href="https://star-history.com/#ninocss/UntisPlus&Date">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=ninocss/UntisPlus&type=Date&theme=dark" />
      <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/svg?repos=ninocss/UntisPlus&type=Date" />
      <img src="https://api.star-history.com/svg?repos=ninocss/UntisPlus&type=Date" alt="Star History chart for UntisPlus" width="700" />
    </picture>
  </a>
</div>

</details>

---

<sub><strong>Disclaimer:</strong> UntisPlus is an independent open-source project. It is not affiliated with, authorized by, endorsed by, or officially connected to WebUntis or any of its subsidiaries or affiliates.</sub>
