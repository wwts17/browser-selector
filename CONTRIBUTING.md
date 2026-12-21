# Contributing

Start with a small reproducible example. Use `example.com` and the sample files in `Examples/`. Please keep private hosts, browser profiles, passwords and personal bookmark exports out of issues and patches.

## Local checks

Use macOS 14 or later, Swift 6 and Python 3.9 or later. Run the following from the repository root after staging your changes.

```sh
swift test
swift test -c release
python3 -m unittest discover -s Tests/Automation
python3 Scripts/check_privacy.py
./Scripts/build.sh
```

The privacy check reads the Git index by default. The optional `--local` flag compares it against Git identity settings and this Mac's Browser Selector data in memory. Use it only on trusted code. Inspect the staged diff and every image yourself. Automated checks cannot recognize every private value.

## CI

CI runs privacy checks, Apple Silicon tests and Intel tests in parallel. Both Macs run the core tests in Debug and Release. Apple Silicon also runs the AppKit tests and verifies the signed universal app after extraction. Hosted Intel runners can spend several minutes waiting on AppKit. To exercise the full suite on Intel, select **Actions → CI → Run workflow** and enable the Intel AppKit tests.

## Pull requests

- Use English for code, commits, examples and discussion. Prefer Conventional Commits such as `fix: preserve the selected browser when switching themes`.
- Add regression tests for behavior changes. Keep the two string catalogs, keyboard reference and both READMEs in sync.
- Include only synthetic or public sample data in screenshots. Strip metadata before committing.
- Check author and committer addresses with `git log -1 --format='%an <%ae> %cn <%ce>'`. To hide your email, configure the [GitHub noreply address](https://docs.github.com/en/account-and-profile/reference/email-addresses-reference) for this repository before committing.

## Releases

Update the marketing version and build number in `Resources/Info.plist`. Add a matching `## [X.Y.Z]` entry to the changelog and verify the archive with `./Scripts/package.sh`. Quit the running app before replacing it.

After CI passes on `main`, push the matching `vX.Y.Z` tag or select **Actions → Release → Run workflow** on `main` and enter the tag. Enable **Verify the CI package** to check the package and release notes without publishing anything.

Release uses the ZIP from the successful `main` push for that exact commit. It checks the version, changelog, SHA-256 and archive contents before publishing. If the artifact has expired after 14 days, rerun all jobs of the original push CI. A manual release creates the tag only if the tested commit is still the tip of `main`. Existing tags and releases are never overwritten.
