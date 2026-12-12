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



### ios internal_testers

```sh
[bundle exec] fastlane ios internal_testers
```

Create the internal TestFlight group (every build) and add the team's account holder to it, no one else

### ios overlap_beta_info

```sh
[bundle exec] fastlane ios overlap_beta_info
```

Read-only: OverLap's TestFlight test information (beta review contact, feedback email), to reuse here

### ios public_beta

```sh
[bundle exec] fastlane ios public_beta
```

Public TestFlight link: a 'Public' group with a join link, the test information (contact and feedback email copied from OverLap's), the latest build added and sent to Beta App Review. Prints the link.

### ios beta_status

```sh
[bundle exec] fastlane ios beta_status
```

Read-only: the latest build's beta review state and the groups' testers

### ios internal_invite

```sh
[bundle exec] fastlane ios internal_invite
```

Read-only: the Internal group's tester invitation state; `resend:true` sends the invitation again

### ios metadata

```sh
[bundle exec] fastlane ios metadata
```

Upload the listing texts (store/metadata) and screenshots (store/screenshots) to the editable version

----

This README.md is auto-generated and will be re-generated every time [_fastlane_](https://fastlane.tools) is run.

More information about _fastlane_ can be found on [fastlane.tools](https://fastlane.tools).

The documentation of _fastlane_ can be found on [docs.fastlane.tools](https://docs.fastlane.tools).
