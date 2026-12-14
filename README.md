# Binary Backports for Mavericks

This README has not been read or edited by a human.

Binary Backports lets upstream Mac binaries that need a newer macOS run unmodified on Mac OS X 10.9
Mavericks. It is named after Debian Backports. "Binary" because it rewrites the bytes upstream shipped,
not its source.

Its catalog holds recipes. A recipe covers exact upstream binaries, by SHA-256, and holds the
drydock scripts that make a 10.9 copy of each one. The fixed copies link against Recaulk for what
10.9 lacks. JavaFX's Mac natives are the first recipe.

## How a program uses it

jdk-25 on 10.9 asks `/usr/local/mavergreen/bin/binary-backports-resolve v1 PATH` before it loads a
native library from outside its own home. The resolver either prints the path of a fixed copy or exits
3 ("not mine"), and then the JVM loads the original. Once JavaFX's recipe ships, `mvn javafx:run`, a fat
jar and Gluon's plugins will work as they do on a newer Mac, with nothing to configure.

Today the catalog is empty, so every library loads as shipped.

## Install

Download the `.pkg` from the latest release and open it. It needs Mac OS X 10.9.5. A Sparkle updater
keeps the catalog current.

This is an unofficial community build, not affiliated with any upstream whose binaries it fixes.
