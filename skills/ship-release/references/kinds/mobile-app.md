# Kind: mobile app

An Android or iOS app from a store, or an APK that people install themselves. Points of no return:
the submission, then each wider stage of the rollout. Steps are those of `ship-release`.

## Facts and state

- The way out: Google Play, the App Store, an APK on a release page; the tracks and groups that exist.
- **The signing key, and where it is.** An update installs only when its certificate matches the
  installed app's. With Play App Signing a lost upload key can be reset; without it, a lost key ends
  the updates (https://developer.android.com/studio/publish/app-signing).
- The highest `versionCode` or build number ever uploaded, on any track. Google Play takes none twice
  (https://developer.android.com/studio/publish/versioning).
- Dates the store sets: since 2026-08-31 new apps and updates on Google Play must target Android 16,
  API level 36 (https://developer.android.com/google/play/requirements/target-sdk; read it again, it
  moves every year). A new personal account needs a closed test with 12 testers for 14 days before
  production (https://support.google.com/googleplay/android-developer/answer/14151465).
- Oldest system version, screen sizes, languages; the permissions, and the answers given in the
  store's data-safety or privacy form.
- A real phone: connected (`adb devices`), and whose data is on it.

## Decisions

| Decision | Usual answer |
|---|---|
| The first stage | the internal track or TestFlight, then a small share of users |
| Each wider stage | asked, with the crash numbers of the stage before |
| Installing on the user's own phone | ask; never uninstall their app or clear its data |

## The package

The signed release build (AAB, APK or IPA), not the debug build: shrinking and signing break what
debug hides. Version name and number are right inside the file, and the list of permissions is the
previous one or its change is wanted.

## Proof

1. The project's checks, then the release build on an emulator of the oldest and of the newest system,
   and on a real phone.
2. First start: each permission refused, then given later in the settings; no network; a slow network;
   aeroplane mode in the middle.
3. The app sent to the background and back, ended by the system and restored, the screen turned, a
   call or a notification in between.
4. The smallest screen, a tablet or a foldable, the largest text size, dark mode, right-to-left where
   a language needs it, the on-screen keyboard over a form: `qingyi:finish-check`.
5. Battery and data after an hour in the background, when the app works there.
6. The crash log (`adb logcat`, the device's report) is clean after all of it.

**For a pull request**: 1 for the change on one emulator and the phone, the pictures of 4 it touches,
a short recording when it moves.

## Update from the previous version

Install the version that is in the store, use it, then install the new one over it with the same
signature: the data, the login and the notifications survive. Also from the oldest version that many
people still have.

## Publish and check

1. Submit to the first stage. Install from there, on a phone, as a tester does; that is the first look
   at what the store delivers.
2. The review can take days: the result is "submitted" until it is out.
3. Then stage by stage: the crash and error numbers against the previous version, the reviews. The
   share does not rise by itself on Google Play
   (https://support.google.com/googleplay/android-developer/answer/6346149). Apple's phased release
   runs over 7 days and can be paused for up to 30 days in total
   (https://developer.apple.com/help/app-store-connect/update-your-app/release-a-version-update-in-phases).
4. An APK on a page: download it on a phone, install it over the old one, compare the checksum.

## Go back

- Google Play: halt the rollout. Whoever has the update keeps it. A release at 100 percent can be
  halted too: new users then get the previous version, except on the internal track and for an app's
  first release (https://support.google.com/googleplay/android-developer/answer/16285429).
- App Store: there is no return to a previous version
  (https://developer.apple.com/help/app-store-connect/update-your-app/create-a-new-version/). Pause
  the phased release.
- Both: a fixed version with a higher number, which may be the old code.

## Cannot be undone

A used `versionCode`, an update that is on a phone, data the new version has rewritten.

## What went wrong before

Not yet run on a real release.
