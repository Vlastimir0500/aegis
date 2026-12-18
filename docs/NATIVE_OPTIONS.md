# Native verification options

Checked 14 December 2026. The public [AEGIS repository](https://github.com/Vlastimir0500/aegis) can use GitHub’s standard Apple hardware without a per-minute charge. **Try one full `xcode-27` run for a locally passing commit.** If the [bounded retries](VERIFICATION.md#hosted-runner-shortages) end without a runner, stop and use an independent Apple silicon host. The manual Codemagic workflow is the strongest free hosted alternative found.

Provider inventories describe what a machine should contain. The allocated machine's own versions, commit, SDK, available destinations, logs, executed tests, audit results and screenshots determine what actually ran. No provider guarantees immediate capacity, a working desktop UI session or success on this app.

## What the original CI history establishes

At commit `1188bf853a3c49197a85fd6fb762f7c986d51743`, [run 49341688314](https://github.com/Vlastimir0500/aegis/actions/runs/49341688314) ended in cancellation with no recorded job steps. That alone cannot identify the cause. [Job 151847990561](https://github.com/Vlastimir0500/aegis/actions/runs/49344353806/job/151847990561) reached checkout and verification on Intel macOS 26.7.3, Xcode 26.6, Swift 6.3.3. It was cancelled, and artifact upload was skipped. Neither result verifies a release. The second job demonstrates access to a different runner pool.

## Choosing a GitHub image

GitHub lists the [supported labels and hardware](https://docs.github.com/en/actions/how-tos/write-workflows/choose-where-workflows-run/choose-the-runner-for-a-job) and publishes [image inventories](https://github.com/actions/runner-images). Xcode 27 is [generally available](https://github.com/actions/runner-images/issues/15397). A `macos-27` alias is absent from the published list.

| Runner | Published toolchain | Use for AEGIS |
|---|---|---|
| [`xcode-27`](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md) | Apple silicon, macOS 27, Xcode 27.0, 27.1 default, 27.2 | Full verification. The manifest pairs iPhone 17 and iPad Air 11-inch on iOS 27.0 and 27.2. The 27.1 list only shows iPhone Duo. Check live destinations. |
| [`macos-26` and currently `macos-latest`](https://github.com/actions/runner-images/blob/main/images/macos/macos-26-arm64-Readme.md) | Apple silicon, Xcode 26.6 default, other 26.x versions | Earlier SDK feedback. Moving between these aliases offers no dependable independent capacity. |
| [`macos-26-intel`](https://github.com/actions/runner-images/blob/main/images/macos/macos-26-Readme.md) | Intel, Xcode 26.6 default | Useful independent diagnostic pool for compatible sources. Xcode 27 cannot run on Intel. |
| `macos-15`, `macos-15-intel` | Host OS below the Xcode 27 minimum | Ineligible for final verification. |
| `xcode-27-xlarge` | Larger Apple silicon runner | Billable even for public projects. Excluded. |

[GitHub billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions) covers standard public runner compute. For private repositories the current monthly compute allowance is US$12 on Free and US$18 on Pro, shared with other eligible compute. [Published prices](https://docs.github.com/en/billing/reference/actions-runner-pricing) put standard macOS at US$0.062 per minute and macOS XL at US$0.102. Storage has separate limits. Check actual account usage before private builds. Avoid parallel duplicate jobs, large raw `.xcresult` uploads and paid machines.

The [Student Developer Pack](https://education.github.com/pack) advertises GitHub Pro and private Travis CI builds for eligible students. It offers no documented priority in the macOS queue. The [Travis image list](https://docs.travis-ci.com/user/osx-ci-environment/) did not confirm a suitable Xcode 27 image.

## Independent route with Codemagic

[Personal pricing](https://docs.codemagic.io/billing/pricing/) includes 500 Mac mini M2 minutes monthly. Teams lack that allowance. With billing enabled, extra M2 usage costs US$0.095 per minute. The [Xcode 27.2 image](https://docs.codemagic.io/specs-macos/xcode-27-2/) lists the M2, iPhone 17 and iPad Air 11-inch simulators. The workflow needs no signing distribution key or App Store integration.

1. Check for an active GitHub run or successful evidence for this SHA first. Use only an authorized personal Codemagic account with billing disabled and at least 110 minutes remaining. Approving a new provider’s repository access is an account-owner decision.
2. If connected, select the repository, **Start new build**, the intended branch and workflow **AEGIS native verification**. Paste the full output of `git rev-parse HEAD` into `revision`. No push trigger is configured.
3. [`codemagic.yaml`](../codemagic.yaml) compares this value to the checkout and [provider commit](https://docs.codemagic.io/yaml-basic-configuration/environment-variables/), checks Xcode 27.2, then runs the same unfiltered verification script. A branch change must fail the comparison. See [build inputs](https://docs.codemagic.io/knowledge-codemagic/build-inputs/).
4. Retain the build URL and download the `out/` evidence. Inspect all gates, coverage and screenshots for the requested commit. If a UI permission, missing runtime or install failure interrupts testing, preserve the logs and leave those gates open. Never copy or rename another provider’s success record to simulate verification.

The configuration passed a local YAML parse and [schema](https://codemagic.io/codemagic-schema.json) check. Those checks cannot confirm live entitlements or host behavior. No Codemagic account was linked or build started in this review.

## Authorized lab or personal Mac

Apple’s [system requirements](https://developer.apple.com/xcode/system-requirements/) and [Xcode 27 release notes](https://developer.apple.com/documentation/xcode-release-notes/xcode-27-release-notes) require Apple silicon and macOS 26.6 or newer for Xcode 27.2. The app’s iOS 18 and macOS 15 deployment targets are within the supported ranges. Use legitimate Apple hardware and follow the [Xcode and Apple SDKs agreement](https://www.apple.com/legal/sla/docs/xcode.pdf). Keep macOS and Apple SDKs off Windows and WSL.

Install Xcode from the [Mac App Store or Apple Developer downloads](https://developer.apple.com/xcode/resources/). An Apple Account is enough to download older versions. Complete initial setup on the Mac, then add the iOS simulator from [Xcode Components](https://developer.apple.com/documentation/xcode/downloading-and-installing-additional-xcode-components). On a previously configured Mac, select the actual installed bundle with [`DEVELOPER_DIR`](https://developer.apple.com/documentation/xcode/configuring-command-line-tools-settings). This changes selection for the shell. It cannot install a missing Xcode. The standard GitHub host's published 14 GB storage budget makes a fresh Xcode, additional runtime and build products a poor repeatable fallback.

From a fresh checkout of the requested commit, in an interactive desktop session suitable for UI automation, run the following. Adjust the bundle path for that machine.

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
git rev-parse HEAD
git status --short
xcodebuild -version
xcrun simctl list devices available
xcodebuild -project AEGIS.xcodeproj -scheme AEGIS -showdestinations
bash tools/verify.sh "engine mac iphone ipad"
```

Use a clean checkout. Confirm a supported Xcode, phone, tablet and Mac before the full suite. Grant normal Xcode UI testing permissions through macOS if required. Keep the original evidence and identify the host and commit. Direct execution avoids installing a persistent agent on a borrowed machine.

For repeated private builds on a dedicated Mac, GitHub offers [self-hosted runners](https://docs.github.com/en/actions/how-tos/manage-runners/self-hosted-runners/use-in-a-workflow) without hosted compute charges. The owner supplies hardware, administration and updates. GitHub [recommends private repositories](https://docs.github.com/en/actions/how-tos/manage-runners/self-hosted-runners/manage-access). No personal or campus runner is attached to this public repository. Some universities provide remote Macs for specified courses, for example [Hofstra’s programming lab](https://www.hofstra.edu/computer-science/lab-resources.html). No institution or student entitlement is established for AEGIS. Check permitted uses, fees, GUI access, Apple silicon, Xcode version, runtime availability and session length with the actual lab.

## Other provider limits

| Option | Evidence and tradeoff |
|---|---|
| CircleCI | [Xcode images](https://circleci.com/developer/machine/image/xcode) include 27.x. The [free plan](https://circleci.com/pricing/) has 30,000 monthly credits. At [200 credits per minute](https://circleci.com/pricing/price-list/) for M4 Pro Medium this is at most 150 minutes before other usage. Requires separate account access and pipeline setup. |
| Azure Pipelines | GitHub’s [image announcement](https://github.com/actions/runner-images/issues/15397) covers Azure DevOps too. [Microsoft’s free grant](https://learn.microsoft.com/en-us/azure/devops/pipelines/get-started/) requires billing linked to an Azure subscription, with 1,800 monthly minutes and a 60-minute private job cap. A full accessibility run could exceed that cap. |
| Xcode Cloud and TestFlight | [Apple includes 25 compute hours per month](https://developer.apple.com/xcode-cloud/get-started/) with Developer Program membership. Setup requires Xcode and appropriate account access. [Enrollment](https://developer.apple.com/help/account/membership/program-enrollment/) normally costs US$99 annually. Eligible institutions can [apply for a waiver](https://developer.apple.com/help/account/membership/fee-waivers/). A free student registration alone supplies no Cloud quota. [TestFlight](https://developer.apple.com/testflight/) distributes builds for human testing. It cannot run the automated suite. |
| MacStadium | The [open source sponsorship](https://macstadium.com/company/opensource) has a waitlist, approval criteria and a minimum three-month development history with regular releases. A public repository alone does not qualify. |
| Amazon EC2 Mac | [Dedicated Hosts](https://aws.amazon.com/ec2/instance-types/mac/) are paid with a 24-hour minimum allocation. Prices vary by host and region. Excluded from a no-cost run. |

Recheck labels, rates and terms when scheduling. The [competition requirements](SUBMISSION_GUIDE.md) include a separate authorship assessment that no CI provider can resolve.
