fastlane documentation
----

# Installation

Make sure you have the latest version of the Xcode command line tools installed:

```sh
xcode-select --install
```

For _fastlane_ installation instructions, see [Installing _fastlane_](https://docs.fastlane.tools/#installing-fastlane)

# Available Actions

## iOS

### ios auth

```sh
[bundle exec] fastlane ios auth
```

Read-only: are the bundle id and the app record there?

### ios register

```sh
[bundle exec] fastlane ios register
```

Register the bundle id (an API key can do that; it can't create the app record)

### ios archive

```sh
[bundle exec] fastlane ios archive
```

Archive and sign the App Store build (build/release/FPVLatency.ipa); build number: UTC date and time

### ios upload

```sh
[bundle exec] fastlane ios upload
```

Upload build/release/FPVLatency.ipa to TestFlight (no review); `fastlane beta` archives first

### ios beta

```sh
[bundle exec] fastlane ios beta
```



### ios metadata

```sh
[bundle exec] fastlane ios metadata
```

Upload the listing texts (store/metadata) and screenshots (store/screenshots) to the editable version

----

This README.md is auto-generated and will be re-generated every time [_fastlane_](https://fastlane.tools) is run.

More information about _fastlane_ can be found on [fastlane.tools](https://fastlane.tools).

The documentation of _fastlane_ can be found on [docs.fastlane.tools](https://docs.fastlane.tools).
