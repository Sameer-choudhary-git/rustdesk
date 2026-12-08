# Local build & fast testing (Windows)

Goal: stop waiting 1.5 h for GitHub. Build the native library **once**, then
hot‑reload UI changes in **seconds** with `flutter run`.

Your changes so far are **Dart/Flutter only**, so you can skip the two hardest
CI steps: the custom Flutter engine and the Rust bridge codegen. You only need
those if you change Rust code (`src/`, `libs/`) or FFI signatures.

Versions below are exactly what your CI uses — don't substitute newer ones.

---

## 1. Install the tools (one time, ~1–2 h)

| Tool | Version | How |
|---|---|---|
| Visual Studio 2022 | any | Install the **"Desktop development with C++"** workload |
| Rust | **1.75** | Install rustup from https://rustup.rs then: `rustup toolchain install 1.75-x86_64-pc-windows-msvc` and `rustup default 1.75` |
| Flutter | **3.24.5** | Download the 3.24.5 Windows zip from https://docs.flutter.dev/release/archive , unzip to e.g. `C:\flutter`, add `C:\flutter\bin` to PATH |
| LLVM | **15.0.6** | Download `LLVM-15.0.6-win64.exe` from https://github.com/llvm/llvm-project/releases/tag/llvmorg-15.0.6 , install to `C:\Program Files\LLVM` |
| Python | **3.12** | https://www.python.org/downloads/ (tick "Add to PATH") |
| Git | any | https://git-scm.com |

### Environment variables (set once, then reopen the terminal)
Run in **PowerShell as Administrator**:

```powershell
setx LIBCLANG_PATH "C:\Program Files\LLVM\bin" /M
setx VCPKG_ROOT "C:\vcpkg" /M
```

---

## 2. vcpkg + native libraries (one time, ~30–60 min)

```powershell
cd C:\
git clone https://github.com/microsoft/vcpkg
cd C:\vcpkg
git checkout 9e593bb18ea69cc5095e012465dcd675a822ed0d
.\bootstrap-vcpkg.bat
.\vcpkg install libvpx:x64-windows-static libyuv:x64-windows-static opus:x64-windows-static aom:x64-windows-static
```

(The `git checkout` pins vcpkg to the same commit your CI uses — important, newer
vcpkg can fail to build these libs.)

---

## 3. Generate the Flutter↔Rust bridge (one time, required)

This repo does NOT commit the generated bridge files (`src/bridge_generated.rs`
and `flutter/lib/generated_bridge.dart`). On Windows you must generate them once
with RustDesk's pinned codegen fork. Only redo this if you change Rust FFI
(`src/flutter_ffi.rs`).

```powershell
dart pub global activate ffigen 5.0.1
```
```powershell
cd C:\
git clone https://github.com/SoLongAndThanksForAllThePizza/flutter_rust_bridge --depth=1
cd C:\flutter_rust_bridge\frb_codegen
cargo install --path . --locked
```
```powershell
cd "C:\Users\Sameer\Desktop\mydesk"
flutter_rust_bridge_codegen --rust-input ./src/flutter_ffi.rs --dart-output ./flutter/lib/generated_bridge.dart
```
Then apply the Windows-only patch to the generated Dart:
```powershell
$f = "C:\Users\Sameer\Desktop\mydesk\flutter\lib\generated_bridge.dart"; (Get-Content $f -Raw) -replace 'ffi\.NativeFunction<ffi\.Bool Function\(DartPort', 'ffi.NativeFunction<ffi.Uint8 Function(DartPort' | Set-Content $f
```

## 4. First full build (validates everything)

From the repo root (`C:\Users\Sameer\Desktop\mydesk`). **Reopen your terminal
first** so the env vars above are loaded.

```powershell
cd "C:\Users\Sameer\Desktop\mydesk\flutter"
flutter config --enable-windows-desktop
flutter pub get
```

```powershell
cd "C:\Users\Sameer\Desktop\mydesk"
python build.py --portable --flutter --skip-portable-pack
```

Note: **no `--hwcodec`** here. Hardware codec needs ffmpeg libraries that aren't
in the vcpkg set above, and you don't need it for testing — software codec (VP9)
works fine. The GitHub build still produces the hardware-codec release.

The first run is slow (it compiles the Rust core). When it finishes you'll have a
working build and the native `librustdesk.dll`. **Later builds are much faster**
because Rust and vcpkg are cached.

---

## 4. The fast loop (seconds per change)

Once step 3 has succeeded once, iterate on UI like this:

```powershell
cd "C:\Users\Sameer\Desktop\mydesk\flutter"
flutter run -d windows
```

The app opens. Now edit any `.dart` file and, in that terminal:
- press **`r`** → hot reload (instant)
- press **`R`** → hot restart
- press **`q`** → quit

No GitHub, no 1.5 h. This is the whole win — most of your remaining work
(lock page, settings, colors, text) is Dart, so you'll feel it immediately.

---

## 5. What you can skip (and when you can't)
- **Custom Flutter engine**: not needed for local testing.
- **flutter_rust_bridge codegen** (section 3): required once — the generated files
  are NOT in the repo. After that, only redo it if you change `src/flutter_ffi.rs`.
- If you change Rust (`src/`, `libs/`), re‑run the `build.py` command;
  hot reload only covers Dart.

---

## 6. Troubleshooting
- **`hwcodec` fails: `Cannot open include file: 'libavcodec/avcodec.h'`** → you
  passed `--hwcodec`. Drop it (see step 3). ffmpeg isn't installed and isn't
  needed for testing.
- **`flutter run`: "Unable to find suitable Visual Studio toolchain"** → open
  **Visual Studio Installer → Modify → Individual components** and add: **C++ CMake
  tools for Windows**, **Windows 11 SDK** (or Windows 10 SDK), and the latest
  **MSVC v143 x64/x86 build tools**. Then reopen the terminal.
- **Wrong Flutter version** → this project targets **3.24.5**; `flutter doctor`
  may show a newer one (e.g. 3.50.x). Testing often still works, but if you get
  Dart compile errors, install 3.24.5 and put its `bin` first on PATH.
- **`flutter run` can't find `librustdesk.dll`** → copy it next to the debug exe:
  `copy target\release\librustdesk.dll flutter\build\windows\x64\runner\Debug\`
  (or just run the step‑3 `build.py` command once more).
- **`libclang` / bindgen errors** → `LIBCLANG_PATH` is wrong; confirm
  `C:\Program Files\LLVM\bin\libclang.dll` exists, reopen the terminal.
- **vcpkg lib errors** → you're not on the pinned commit; redo the `git checkout`
  in step 2.
- **`flutter pub get` fails** → run it inside the `flutter` folder, not the repo root.
- **Rust version errors** → `rustup default 1.75`, then `rustc --version` should say 1.75.

---

## 7. For a shareable .exe (when you're done testing)
The debug `flutter run` build is for testing only. For an installer to give your
friend, either:
- run `python build.py --portable --flutter --skip-portable-pack --hwcodec` and
  use the produced portable exe, or
- keep using the GitHub **Flutter Nightly Build** for the final release build.
