# Binary Backports for Mavericks

Modern Mac binaries, when they're available for x86_64 at all, don't usually run unmodified on Mac OS X 10.9.
Recipes to make them run on Mavericks are collected here, relying on [Drydock](https://github.com/Mavergreen/drydock) and [Recaulk](https://github.com/Mavergreen/recaulk).

## How to use

This repo isn't user-facing, but its results are.

For example: with [jdk-25](https://github.com/Mavergreen/jdk-25) you'll be able to install JavaFX from Maven Central as usual.
