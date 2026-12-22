# يوغي يو — releases

هذا المستودع للإصدارات فقط: ملف الـAPK في صفحة Releases، و`version.json` الذي يقرأه فحص التحديث داخل اللعبة.

This repository holds releases only: the apk lives on the Releases page, and `version.json` is what the game update check reads.

## Before publishing a build

The release gate (`release-gate.yml`) checks every published release against the
one before it, and puts the release back to draft if Android would refuse the
upgrade: the package name, the signing certificate, a versionCode that must go
up, and a minSdk that must not. Run the same check on the file itself before it
goes out, so the release never has to be pulled:

```
ANDROID_SDK_ROOT=/path/to/sdk scripts/prepublish-check.sh build/yugioh-0.4.0.apk
```

It exits 1 and prints the reason when the build would not install over the
published one.
