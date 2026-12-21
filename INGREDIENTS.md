# Build ingredients

Everything baked into what Binary Backports for Mavericks ships, and how a change to it reaches a release.

This product is **its own upstream**: nothing external releases it.

## Runtime requires

The pkg requires these; the standalone archive bundles them under `deps/`.

- recaulk

| Ingredient | Pinned in | Renovate | On a bump |
|---|---|---|---|
| clang22 (compiles and links the Sparkle updater, x86_64 at 10.9) | `components/clang22/version` | ✅ `github-releases` on `Mavergreen/clang-22`, `-mavericks.N` versioning | a bump repackages |
| drydock-macho-rewrite, which applies each recipe's script on the user's Mac, thinned to x86_64 and carried in `libexec/binary-backports` | `components/drydock/version`, the release's universal archive, verified and thinned to x86_64 by shipyard's `fetch_product_tar.sh` | ✅ `github-releases` on `Mavergreen/drydock`, its tag without the v | a bump repackages |
| Recaulk, whose `libRecaulkObjC.dylib` fixed copies link | `components/recaulk/version`, a release tag `YYYYMMDD.N`; `share/binary-backports/requires` holds the pkg's minimum | ✅ `github-releases` on `Mavergreen/recaulk` | a bump re-bundles the standalone archive; raise the requires minimum by hand when a recipe needs the newer one |
| packaging and signing scripts, the updater's sources and Sparkle | `Mavergreen/shipyard@v1` | ✅ github-actions manager tracks the tag | `@v1` moves without the pin changing, so nothing repackages by itself |


The catalog itself, recipes in `tree/share/binary-backports/recipes` pinning their tested binaries by SHA-256, is this repo's own source: a new recipe or hash is a release.

## Versioning

- self-upstream-date

## Declared state

- upstream: UPSTREAM_VERSION
- clang22: components/clang22/version
- drydock: components/drydock/version
- recaulk: components/recaulk/version

## Trust

- trust: none: binary patching with drydock and Recaulk injection, on the user's Mac, of upstream binaries the recipes match; no TLS, no network

## Upstream release notes

No upstream release notes: this repo is its own upstream.

## Conformance deviations

- unpinned:scripts/fetch-javafx-smoke.sh: on-mavericks-javafx runs the JavaFX recipes under jdk-25's latest release, because that is the JDK users run them under and a pin would make each jdk-25 release rebuild this product; CI only, nothing it fetches ships; exit: the family's package dependency handling at flag day, which installs a dependent product for a 10.9 test job; then this line and the script go
- cxxabi:binary-backports-*/deps/recaulk/lib/librecaulk-cxxabi-exports.a: the archive carries Recaulk's own standalone archive unchanged, and with it this static archive, which deliberately defines the two C++ ABI vtables the system exports for libcxx22's libc++abi.1.dylib; nothing in this archive links it. Retire with the corresponding recaulk conformance declaration.
