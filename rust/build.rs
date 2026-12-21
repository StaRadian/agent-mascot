use std::{env, path::PathBuf, process::Command};
fn main() {
    println!("cargo:rerun-if-changed=ui/bridge.cpp");
    let out = PathBuf::from(env::var_os("OUT_DIR").unwrap());
    let libexec = Command::new("qmake6")
        .args(["-query", "QT_INSTALL_LIBEXECS"])
        .output()
        .unwrap();
    let moc = PathBuf::from(String::from_utf8(libexec.stdout).unwrap().trim()).join("moc");
    assert!(
        Command::new(moc)
            .args(["ui/bridge.cpp", "-o"])
            .arg(out.join("bridge.moc"))
            .status()
            .unwrap()
            .success()
    );
    let mut build = cc::Build::new();
    build.cpp(true).std("c++20").include(&out);
    if env::var("CARGO_CFG_TARGET_OS").unwrap() == "windows" {
        println!("cargo:rerun-if-env-changed=QT_WIN");
        println!("cargo:rerun-if-changed=windows/app.rc");
        println!("cargo:rerun-if-changed=ui/Branding/App.ico");
        let icon = out.join("app.o");
        assert!(
            Command::new("x86_64-w64-mingw32-windres")
                .args(["-i", "windows/app.rc", "-O", "coff", "-o"])
                .arg(&icon)
                .status()
                .unwrap()
                .success()
        );
        println!("cargo:rustc-link-arg={}", icon.display());
        let qt = PathBuf::from(env::var_os("QT_WIN").expect("set QT_WIN to MSYS2 UCRT64 prefix"));
        let include = qt.join("include/qt6");
        build.include(&include);
        let modules = [
            "Quick",
            "Multimedia",
            "Widgets",
            "Qml",
            "Network",
            "Gui",
            "Core",
        ];
        for m in modules {
            build.include(include.join(format!("Qt{m}")));
        }
        build.file("ui/bridge.cpp").compile("desktop");
        println!(
            "cargo:rustc-link-search=native={}",
            qt.join("lib").display()
        );
        for m in modules {
            println!("cargo:rustc-link-lib=Qt6{m}");
        }
        return;
    }
    build.pic(true);
    for name in ["Qt6Quick", "Qt6Widgets", "Qt6Network", "Qt6Multimedia"] {
        build.includes(pkg_config::probe_library(name).unwrap().include_paths);
    }
    build.file("ui/bridge.cpp").compile("desktop");
    println!("cargo:rustc-link-lib=LayerShellQtInterface");
}
