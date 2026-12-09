# Building and running Kranion

## Requirements

- **JDK 9 or newer** to build (the application targets, and runs on, **Java 8**).
- An OpenGL-capable GPU/display to run (rendering uses LWJGL 2).

## Build the application

```
./gradlew build
```

This produces:
- `build/libs/Kranion.jar` — the application jar
- `dist/Kranion.jar` — a bundled (shadow) jar with dependencies, for distribution

All third-party dependencies are vendored in `lib/` (top-level `*.jar` only; the
`lib/groovy307/` subdirectory is an unused older Groovy and is intentionally not
on the classpath).

## Build the Groovy console plugin

The Groovy console plugin provides the scripting console used to run the HAS
import script. It compiles against the application, so build the app first.

```
cd KranionGroovyConsolePlugin
./gradlew jar
cd ..
mkdir -p plugins
cp KranionGroovyConsolePlugin/build/libs/KranionGroovyConsolePlugin.jar plugins/
```

Kranion discovers plugins from the `plugins/` directory next to where it is run.

## Run

```
./gradlew run
```

Kranion loads native libraries from `./lib` and plugins from `./plugins`.

## Importing HAS pressure/temperature volumes

With the Groovy console plugin present, open the Groovy console and run
`scripts/HAS_ImportTemp2MR.groovy`. It prompts for a HAS simulation `.nii`
file and loads it as a display MR volume. Load a CT first — the script copies
the CT's orientation onto the imported volume.
